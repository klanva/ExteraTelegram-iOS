import Foundation
import CryptoKit

// MARK: - exteraGram 13.2.2 Data Export (Telegram Desktop JSON & Standalone HTML)

public struct ExteraExportMessage: Codable, Equatable {
    public let id: Int64
    public let author: String
    public let dateISO: String
    public let text: String

    public init(id: Int64, author: String, date: Date, text: String) {
        self.id = id
        self.author = author
        let iso = ISO8601DateFormatter()
        self.dateISO = iso.string(from: date)
        self.text = text
    }
}

public enum ExteraDataExport {
    public static func renderDesktopJSON(chatTitle: String, chatId: Int64, messages: [ExteraExportMessage]) -> String {
        let payload: [String: Any] = [
            "name": chatTitle,
            "type": "exteragram_export",
            "id": chatId,
            "messages": messages.map { m in
                [
                    "id": m.id,
                    "type": "message",
                    "date": m.dateISO,
                    "from": m.author,
                    "text": m.text
                ] as [String: Any]
            }
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys]),
              let str = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return str
    }

    public static func renderStandaloneHTML(chatTitle: String, messages: [ExteraExportMessage]) -> String {
        func esc(_ s: String) -> String {
            s.replacingOccurrences(of: "&", with: "&amp;")
                .replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;")
                .replacingOccurrences(of: "\n", with: "<br>")
        }
        var rows = ""
        for m in messages {
            rows += """
            <div class="msg"><div class="meta"><b>\(esc(m.author))</b> <span>\(esc(m.dateISO))</span></div><div class="body">\(esc(m.text))</div></div>\n
            """
        }
        return """
        <!doctype html>
        <html lang="ru"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
        <title>\(esc(chatTitle)) — exteraGram Export</title>
        <style>body{font-family:-apple-system,system-ui,sans-serif;background:#111;color:#f5f5f7;max-width:720px;margin:24px auto;padding:0 16px}.msg{background:#1c1c1e;border-radius:14px;padding:12px 14px;margin:10px 0}.meta{font-size:12px;color:#8e8e93;margin-bottom:4px}.body{font-size:15px;line-height:1.45}</style>
        </head><body><h2>\(esc(chatTitle))</h2>\(rows)</body></html>
        """
    }
}

// MARK: - Self-Hosted Linux SSH Push Relay Deep Link & AES-256 Helper

public enum ExteraDeepLinkRoute: Equatable {
    case openChat(peerId: Int64, messageId: Int32?)
    case openUsername(username: String, messageId: Int32?)
    case openHub(section: String?)
    case openSetting(key: String)
}

public enum ExteraPushRelayBridge {
    public static func parse(url: URL) -> ExteraDeepLinkRoute? {
        let scheme = url.scheme?.lowercased() ?? ""
        let host = url.host?.lowercased() ?? ""
        let comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let query = Dictionary(uniqueKeysWithValues: (comps?.queryItems ?? []).compactMap { item -> (String, String)? in
            guard let v = item.value else { return nil }
            return (item.name.lowercased(), v)
        })

        // Support `https://t.me/exteraSettings?s=fonts` / `t.me/exteraSettings?p=...` / `t.me/webproxy?...`
        if (host == "t.me" || host == "telegram.me") {
            let lowerPath = url.path.lowercased()
            if lowerPath.contains("exterasettings") {
                if let p = query["p"], !p.isEmpty {
                    return .openSetting(key: "plugin:\(p)")
                }
                return .openSetting(key: query["s"] ?? "")
            }
            if lowerPath.contains("webproxy") {
                return .openSetting(key: "wsProxy")
            }
        }

        guard scheme == "exteragram" else { return nil }
        switch host {
        case "chat", "open":
            let msgId = (query["msg"] ?? query["message_id"]).flatMap { Int32($0) }
            if let username = query["username"], !username.isEmpty {
                return .openUsername(username: username, messageId: msgId)
            }
            if let rawId = query["id"] ?? query["peer_id"], let pid = Int64(rawId) {
                return .openChat(peerId: pid, messageId: msgId)
            }
            return nil
        case "settings":
            if let s = query["s"], !s.isEmpty {
                return .openSetting(key: s)
            }
            return .openHub(section: "settings")
        case "hub", "ai", "plugins", "pills", "relay":
            return .openHub(section: host)
        default:
            return .openHub(section: nil)
        }
    }

    public static func generateAES256KeyHex() -> String {
        let key = SymmetricKey(size: .bits256)
        return key.withUnsafeBytes { bytes in
            bytes.map { String(format: "%02x", $0) }.joined()
        }
    }

    public static func linuxSSHInstallCommand(host: String) -> String {
        let target = host.trimmingCharacters(in: .whitespacesAndNewlines)
        let sshHost = target.isEmpty ? "root@YOUR_SERVER_IP" : target
        return "ssh \(sshHost) 'git clone https://github.com/klanva/ExteraTelegram-iOS.git ~/exteragram && cd ~/exteragram/server/exteragram-push-relay && chmod +x install.sh && ./install.sh'"
    }

    public static func sendTestBarkPush(serverURL: String, deviceKey: String) async -> String {
        let base = serverURL.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        let key = deviceKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !base.isEmpty, !key.isEmpty, let url = URL(string: "\(base)/push") else {
            return "Укажите адрес Bark и Device Key"
        }
        let body: [String: Any] = [
            "device_key": key,
            "title": "exteraGram · Тест Linux Relay",
            "body": "Нажмите, чтобы вернуться прямо в exteraGram",
            "group": "exteraGram",
            "url": "exteragram://relay"
        ]
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        req.timeoutInterval = 10
        do {
            let (_, resp) = try await URLSession.shared.data(for: req)
            if let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) {
                return "Тест-пуш доставлен (HTTP \(http.statusCode))"
            }
            return "Сервер Bark вернул ошибку — проверьте Device Key"
        } catch {
            return "Ошибка сети: \(error.localizedDescription)"
        }
    }
}
