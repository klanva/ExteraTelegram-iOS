#if os(iOS)
import Foundation
import WebKit

/// One nonpersistent web view per custom invocation, with no message handlers,
/// app objects, account data or navigation. A stopped worker is never reused.
@MainActor
final class ExteraPluginWorker: NSObject, WKNavigationDelegate {
    private var view: WKWebView?
    private var continuation: CheckedContinuation<String?, Never>?
    private var timeout: DispatchWorkItem?
    private var arguments: [String: Any] = [:]

    func run(source: String, text: String?, options: [String: String]) async -> String? {
        defer { withExtendedLifetime(self) {} }
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        let web = WKWebView(frame: .zero, configuration: config)
        web.navigationDelegate = self
        self.view = web
        self.arguments = ["source": source, "input": text ?? "", "schema": text == nil, "options": options]
        return await withCheckedContinuation { completion in
            self.continuation = completion
            let timer = DispatchWorkItem { [weak self] in self?.finish(nil) }
            self.timeout = timer
            DispatchQueue.main.asyncAfter(deadline: .now() + 4, execute: timer)
            web.loadHTMLString("""
                <!doctype html><meta http-equiv="Content-Security-Policy"
                content="default-src 'none'; script-src blob:; worker-src blob:; child-src blob:; connect-src 'none'; base-uri 'none'">
                """, baseURL: nil)
        }
    }

    private func finish(_ result: String?) {
        guard let continuation else { return }
        self.continuation = nil
        timeout?.cancel()
        timeout = nil
        view?.navigationDelegate = nil
        view?.stopLoading()
        view = nil
        arguments.removeAll()
        continuation.resume(returning: result)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { finish(nil) }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { finish(nil) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { finish(nil) }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        webView.callAsyncJavaScript(Self.driver, arguments: arguments, in: nil, in: WKContentWorld.page) { [weak self] result in
            guard case let .success(value) = result, let string = value as? String, string.utf16.count <= 32768 else {
                self?.finish(nil)
                return
            }
            self?.finish(string)
        }
    }

    static let driver = #"""
    const prefix = 'const settings = JSON.parse(' + JSON.stringify(JSON.stringify(options)) + ');\n' +
      'function getSetting(k,f){return Object.prototype.hasOwnProperty.call(settings,k) ? settings[k] : f;}\n';
    const tail = '\nself.onmessage = ({data}) => {const result = data.schema ? JSON.stringify(typeof createSettings === "function" ? createSettings() : []) : onSendMessage(data.input); self.postMessage(typeof result === "string" && result.length <= 32768 ? result : null);};';
    const url = URL.createObjectURL(new Blob([prefix, source, tail], {type:'text/javascript'}));
    let worker, timer;
    try {
      worker = new Worker(url);
      return await new Promise(resolve => {
        timer = setTimeout(() => resolve(null), 600);
        worker.onmessage = event => resolve(typeof event.data === 'string' ? event.data : null);
        worker.onerror = event => { event.preventDefault(); resolve(null); };
        worker.postMessage({input, schema});
      });
    } finally {
      clearTimeout(timer);
      if (worker) worker.terminate();
      URL.revokeObjectURL(url);
    }
    """#
}
#endif
