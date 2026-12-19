import Foundation
#if canImport(Network)
import Network
#endif

public enum ExteraWSProxyMode: String, Codable, CaseIterable, Identifiable {
    case off
    case auto
    case custom

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .off: return "Отключён"
        case .auto: return "Автоматически"
        case .custom: return "Свой ретранслятор"
        }
    }
}

public struct ExteraWSProxyConfig: Equatable {
    public let mode: ExteraWSProxyMode
    public let relayURL: String
    public let secret: String
    public let localPort: UInt16

    public var tgSocksDeepLink: String {
        "tg://socks?server=127.0.0.1&port=\(localPort)"
    }
}

/// Built-in WebSocket Proxy Engine (exteraGram 13.4.6):
/// Bridges a local 127.0.0.1 SOCKS5 listener (`Network.framework`) over `URLSessionWebSocketTask`
/// to a custom `wss://` relay, allowing Telegram MTProto to tunnel through standard HTTPS/WSS.
public final class ExteraWSProxyEngine: ObservableObject {
    public static let shared = ExteraWSProxyEngine()

    @Published public private(set) var isRunning = false
    @Published public private(set) var localPort: UInt16 = 10847
    @Published public private(set) var statusText: String = "Остановлен"
    @Published public private(set) var lastLatencyMs: Int?

#if canImport(Network)
    private var listener: NWListener?
    private let queue = DispatchQueue(label: "exteragram.wsproxy.queue", qos: .userInitiated)
#endif

    public init() {}

    public var currentConfig: ExteraWSProxyConfig {
        let p = ExteraConfigStore.shared.preferences
        return ExteraWSProxyConfig(
            mode: p.wsProxyMode,
            relayURL: p.wsProxyCustomURL,
            secret: p.wsProxySecret,
            localPort: localPort
        )
    }

    public func startIfEnabled() {
        let prefs = ExteraConfigStore.shared.preferences
        guard prefs.wsProxyMode != .off else {
            stop()
            return
        }
        start(relayURLString: effectiveRelayURL(prefs: prefs), secret: prefs.wsProxySecret)
    }

    public func effectiveRelayURL(prefs: ExteraPreferences) -> String {
        let custom = prefs.wsProxyCustomURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if !custom.isEmpty { return custom }
        return "wss://kws2.web.telegram.org/apiws"
    }

    public func start(relayURLString: String, secret: String = "") {
        stop()
        guard let relayURL = URL(string: relayURLString),
              let scheme = relayURL.scheme?.lowercased(),
              scheme == "wss" || scheme == "ws" else {
            DispatchQueue.main.async {
                self.statusText = "Укажите корректный wss:// адрес ретранслятора"
            }
            return
        }
#if canImport(Network)
        do {
            let params = NWParameters.tcp
            params.allowLocalEndpointReuse = true
            let port = NWEndpoint.Port(rawValue: localPort) ?? NWEndpoint.Port(integerLiteral: 10847)
            let newListener = try NWListener(using: params, on: port)
            newListener.stateUpdateHandler = { [weak self] state in
                DispatchQueue.main.async {
                    guard let self else { return }
                    switch state {
                    case .ready:
                        self.isRunning = true
                        self.statusText = "Активен · 127.0.0.1:\(self.localPort) → \(relayURL.host ?? "wss")"
                    case .failed(let err):
                        self.isRunning = false
                        self.statusText = "Ошибка: \(err.localizedDescription)"
                    case .cancelled:
                        self.isRunning = false
                        self.statusText = "Остановлен"
                    default:
                        break
                    }
                }
            }
            newListener.newConnectionHandler = { [weak self] conn in
                self?.handleLocalSocksConnection(conn, relayURL: relayURL, secret: secret)
            }
            newListener.start(queue: queue)
            self.listener = newListener
        } catch {
            DispatchQueue.main.async {
                self.statusText = "Не удалось открыть порт \(self.localPort): \(error.localizedDescription)"
            }
        }
#else
        statusText = "Network.framework недоступен"
#endif
    }

    public func stop() {
#if canImport(Network)
        listener?.cancel()
        listener = nil
#endif
        DispatchQueue.main.async {
            self.isRunning = false
            self.statusText = "Остановлен"
        }
    }

    public func pingRelay(_ rawURL: String) async -> Int? {
        guard let url = URL(string: rawURL.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = url.scheme?.lowercased(), scheme == "wss" || scheme == "ws" else {
            return nil
        }
        let start = Date()
        let task = URLSession.shared.webSocketTask(with: url)
        task.resume()
        let ms: Int? = await withCheckedContinuation { cont in
            task.sendPing { error in
                task.cancel(with: .goingAway, reason: nil)
                if error == nil {
                    cont.resume(returning: Int(Date().timeIntervalSince(start) * 1000))
                } else {
                    cont.resume(returning: nil)
                }
            }
        }
        await MainActor.run {
            self.lastLatencyMs = ms
        }
        return ms
    }

#if canImport(Network)
    private func handleLocalSocksConnection(_ conn: NWConnection, relayURL: URL, secret: String) {
        conn.start(queue: queue)
        // SOCKS5 Greeting: [0x05, nmethods, methods...]
        conn.receive(minimumIncompleteLength: 2, maximumLength: 258) { [weak self] data, _, _, err in
            guard let self, err == nil, let data, data.count >= 2, data[0] == 0x05 else {
                conn.cancel()
                return
            }
            // Reply: no auth required [0x05, 0x00]
            conn.send(content: Data([0x05, 0x00]), completion: .contentProcessed { sendErr in
                guard sendErr == nil else { conn.cancel(); return }
                // SOCKS5 CONNECT Request
                conn.receive(minimumIncompleteLength: 7, maximumLength: 512) { reqData, _, _, reqErr in
                    guard reqErr == nil, let reqData, reqData.count >= 7, reqData[0] == 0x05, reqData[1] == 0x01 else {
                        conn.cancel()
                        return
                    }
                    // Reply: succeeded [0x05, 0x00, 0x00, 0x01, 0,0,0,0, 0,0]
                    let okReply = Data([0x05, 0x00, 0x00, 0x01, 0, 0, 0, 0, 0, 0])
                    conn.send(content: okReply, completion: .contentProcessed { rErr in
                        guard rErr == nil else { conn.cancel(); return }
                        var request = URLRequest(url: relayURL)
                        request.setValue("binary", forHTTPHeaderField: "Sec-WebSocket-Protocol")
                        if !secret.isEmpty {
                            request.setValue(secret, forHTTPHeaderField: "X-Relay-Secret")
                        }
                        let wsTask = URLSession.shared.webSocketTask(with: request)
                        wsTask.resume()
                        self.pumpTCPToWS(conn: conn, ws: wsTask)
                        self.pumpWSToTCP(ws: wsTask, conn: conn)
                    })
                }
            })
        }
    }

    private func pumpTCPToWS(conn: NWConnection, ws: URLSessionWebSocketTask) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, err in
            if let data, !data.isEmpty {
                ws.send(.data(data)) { sendErr in
                    if sendErr != nil {
                        conn.cancel()
                        ws.cancel(with: .abnormalClosure, reason: nil)
                    } else if !isComplete && err == nil {
                        self?.pumpTCPToWS(conn: conn, ws: ws)
                    }
                }
            } else {
                ws.cancel(with: .normalClosure, reason: nil)
                conn.cancel()
            }
        }
    }

    private func pumpWSToTCP(ws: URLSessionWebSocketTask, conn: NWConnection) {
        ws.receive { [weak self] result in
            switch result {
            case .success(let message):
                let payload: Data
                switch message {
                case .data(let d): payload = d
                case .string(let s): payload = Data(s.utf8)
                @unknown default: payload = Data()
                }
                conn.send(content: payload, completion: .contentProcessed { sendErr in
                    if sendErr != nil {
                        conn.cancel()
                        ws.cancel(with: .abnormalClosure, reason: nil)
                    } else {
                        self?.pumpWSToTCP(ws: ws, conn: conn)
                    }
                })
            case .failure:
                conn.cancel()
                ws.cancel(with: .abnormalClosure, reason: nil)
            }
        }
    }
#endif
}
