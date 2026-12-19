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
/// to Telegram Web's DC-matched `wss://kws{dc}.web.telegram.org/apiws` or a custom `wss://` relay.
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

    /// Maps Telegram MTProto IPv4 addresses to official Datacenter IDs (1..5).
    public static func resolveDC(forHost host: String) -> Int {
        let parts = host.split(separator: ".").compactMap { Int($0) }
        guard parts.count == 4 else { return 2 }
        let (a, b, c, d) = (parts[0], parts[1], parts[2], parts[3])
        if a == 149 && b == 154 {
            switch c {
            case 175:
                return d >= 100 ? 3 : 1
            case 174:
                return 3
            case 164, 165, 166:
                return 4
            case 167:
                return (d == 91 || d == 92) ? 4 : 2
            default:
                return 2
            }
        }
        if a == 91 && b == 108 {
            if c == 56 || c == 4 || c == 5 || c == 6 || c == 7 { return 5 }
            if c == 8 || c == 12 { return 4 }
            return 5
        }
        return 2
    }

    /// Resolves the target WSS URL for a given Telegram DC (supports `{dc}` placeholder in custom relays).
    public static func resolveWebSocketURL(mode: ExteraWSProxyMode, customURL: String, dc: Int) -> URL? {
        let clampedDC = min(5, max(1, dc))
        let trimmed = customURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if mode == .custom, !trimmed.isEmpty {
            let expanded = trimmed.replacingOccurrences(of: "{dc}", with: "\(clampedDC)")
            if let url = URL(string: expanded),
               let scheme = url.scheme?.lowercased(),
               scheme == "wss" || scheme == "ws" {
                return url
            }
            return nil
        }
        return URL(string: "wss://kws\(clampedDC).web.telegram.org/apiws")
    }

    public func effectiveRelayURL(prefs: ExteraPreferences, dc: Int = 2) -> String {
        Self.resolveWebSocketURL(mode: prefs.wsProxyMode, customURL: prefs.wsProxyCustomURL, dc: dc)?.absoluteString
            ?? "wss://kws\(dc).web.telegram.org/apiws"
    }

    public func startIfEnabled() {
        let prefs = ExteraConfigStore.shared.preferences
        guard prefs.wsProxyMode != .off else {
            stop()
            return
        }
        start(mode: prefs.wsProxyMode, customURL: prefs.wsProxyCustomURL, secret: prefs.wsProxySecret)
    }

    public func start(mode: ExteraWSProxyMode, customURL: String, secret: String = "") {
        stop()
        guard let sampleURL = Self.resolveWebSocketURL(mode: mode, customURL: customURL, dc: 2) else {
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
                        let label = mode == .custom ? (sampleURL.host ?? "custom wss") : "kws1–5.web.telegram.org"
                        self.statusText = "Активен · 127.0.0.1:\(self.localPort) → \(label)"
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
                self?.handleLocalSocksConnection(conn, mode: mode, customURL: customURL, secret: secret)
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
        var req = URLRequest(url: url)
        req.setValue("binary", forHTTPHeaderField: "Sec-WebSocket-Protocol")
        let task = URLSession.shared.webSocketTask(with: req)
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
    private static func parseSocksTarget(from reqData: Data) -> (host: String, port: UInt16)? {
        guard reqData.count >= 7, reqData[0] == 0x05, reqData[1] == 0x01 else { return nil }
        let atyp = reqData[3]
        if atyp == 0x01, reqData.count >= 10 {
            let host = "\(reqData[4]).\(reqData[5]).\(reqData[6]).\(reqData[7])"
            let port = (UInt16(reqData[8]) << 8) | UInt16(reqData[9])
            return (host, port)
        } else if atyp == 0x03, reqData.count >= 7 {
            let len = Int(reqData[4])
            guard reqData.count >= 5 + len + 2 else { return nil }
            let hostData = reqData.subdata(in: 5..<(5 + len))
            let host = String(data: hostData, encoding: .utf8) ?? ""
            let pIdx = 5 + len
            let port = (UInt16(reqData[pIdx]) << 8) | UInt16(reqData[pIdx + 1])
            return (host, port)
        }
        return ("149.154.167.51", 443)
    }

    private func handleLocalSocksConnection(_ conn: NWConnection, mode: ExteraWSProxyMode, customURL: String, secret: String) {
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
                    guard reqErr == nil, let reqData,
                          let target = Self.parseSocksTarget(from: reqData) else {
                        conn.cancel()
                        return
                    }
                    let dc = Self.resolveDC(forHost: target.host)
                    guard let relayURL = Self.resolveWebSocketURL(mode: mode, customURL: customURL, dc: dc) else {
                        conn.cancel()
                        return
                    }
                    // Reply: succeeded [0x05, 0x00, 0x00, 0x01, 0,0,0,0, 0,0]
                    let okReply = Data([0x05, 0x00, 0x00, 0x01, 0, 0, 0, 0, 0, 0])
                    conn.send(content: okReply, completion: .contentProcessed { rErr in
                        guard rErr == nil else { conn.cancel(); return }
                        var request = URLRequest(url: relayURL)
                        request.setValue("binary", forHTTPHeaderField: "Sec-WebSocket-Protocol")
                        request.setValue("https://web.telegram.org", forHTTPHeaderField: "Origin")
                        request.setValue("\(target.host):\(target.port)", forHTTPHeaderField: "X-Target-Host")
                        request.setValue("\(dc)", forHTTPHeaderField: "X-Target-DC")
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
