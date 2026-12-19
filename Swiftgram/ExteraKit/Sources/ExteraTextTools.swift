import Foundation
#if canImport(UIKit)
import UIKit
#endif

public struct ExteraHexSwatch: Identifiable, Equatable {
    public var id: String { hex }
    public let hex: String
    public let r: Double
    public let g: Double
    public let b: Double
    public let a: Double

#if canImport(UIKit)
    public var uiColor: UIColor {
        UIColor(red: CGFloat(r), green: CGFloat(g), blue: CGFloat(b), alpha: CGFloat(a))
    }
#endif

    public var rgbString: String {
        "rgb(\(Int(round(r * 255))), \(Int(round(g * 255))), \(Int(round(b * 255))))"
    }
}

public struct ExteraBotReferralInfo: Equatable {
    public let originalURL: String
    public let botUsername: String
    public let referralPayload: String
    public let cleanURL: String
}

public struct ExteraIPInfo: Codable, Equatable {
    public let query: String
    public let status: String
    public let country: String?
    public let regionName: String?
    public let city: String?
    public let isp: String?
    public let org: String?
    public let `as`: String?
    public let timezone: String?
}

/// Pure exteraGram 13.2.2 text & media tools:
/// HEX color previews, IPv4 inspector, Bot Referral preview/stripper, Zalgo shield,
/// exact number formatting, and "Sent from ..." platform fingerprinting.
public enum ExteraTextTools {
    public static func extractHexColors(from text: String) -> [ExteraHexSwatch] {
        let pattern = #"#(?:[0-9A-Fa-f]{8}|[0-9A-Fa-f]{6}|[0-9A-Fa-f]{3})\b"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        var seen = Set<String>()
        var out: [ExteraHexSwatch] = []
        for match in regex.matches(in: text, range: range) {
            guard let r = Range(match.range, in: text) else { continue }
            let raw = String(text[r]).uppercased()
            if seen.contains(raw) { continue }
            seen.insert(raw)
            if let swatch = parseHex(raw) {
                out.append(swatch)
            }
        }
        return out
    }

    public static func parseHex(_ hexString: String) -> ExteraHexSwatch? {
        let clean = hexString.trimmingCharacters(in: CharacterSet(charactersIn: "# ")).uppercased()
        var value: UInt64 = 0
        guard Scanner(string: clean).scanHexInt64(&value) else { return nil }
        switch clean.count {
        case 3:
            let r = Double((value & 0xF00) >> 8) / 15.0
            let g = Double((value & 0x0F0) >> 4) / 15.0
            let b = Double(value & 0x00F) / 15.0
            return ExteraHexSwatch(hex: "#\(clean)", r: r, g: g, b: b, a: 1.0)
        case 6:
            let r = Double((value & 0xFF0000) >> 16) / 255.0
            let g = Double((value & 0x00FF00) >> 8) / 255.0
            let b = Double(value & 0x0000FF) / 255.0
            return ExteraHexSwatch(hex: "#\(clean)", r: r, g: g, b: b, a: 1.0)
        case 8:
            let a = Double((value & 0xFF000000) >> 24) / 255.0
            let r = Double((value & 0x00FF0000) >> 16) / 255.0
            let g = Double((value & 0x0000FF00) >> 8) / 255.0
            let b = Double(value & 0x000000FF) / 255.0
            return ExteraHexSwatch(hex: "#\(clean)", r: r, g: g, b: b, a: a)
        default:
            return nil
        }
    }

    public static func extractIPv4Addresses(from text: String) -> [String] {
        let pattern = #"\b(?:(?:25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)\.){3}(?:25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)\b"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        var seen = Set<String>()
        var out: [String] = []
        for m in regex.matches(in: text, range: range) {
            if let r = Range(m.range, in: text) {
                let ip = String(text[r])
                if seen.insert(ip).inserted {
                    out.append(ip)
                }
            }
        }
        return out
    }

    public static func lookupIP(_ ip: String) async throws -> ExteraIPInfo {
        guard let url = URL(string: "http://ip-api.com/json/\(ip)?lang=ru&fields=status,country,regionName,city,isp,org,as,timezone,query") else {
            throw URLError(.badURL)
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        let (data, _) = try await URLSession.shared.data(for: req)
        return try JSONDecoder().decode(ExteraIPInfo.self, from: data)
    }

    /// Detects `t.me/<bot>?start=<payload>` / `?startapp=<payload>` and produces a clean ref-free link.
    public static func extractBotReferral(from text: String) -> ExteraBotReferralInfo? {
        let pattern = #"https?://(?:t\.me|telegram\.me)/([A-Za-z0-9_]+)\?(?:[^ \n]*&)?(start|startapp)=([^&\s]+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)),
              let fullRange = Range(match.range, in: text),
              let botRange = Range(match.range(at: 1), in: text),
              let payloadRange = Range(match.range(at: 3), in: text) else {
            return nil
        }
        let original = String(text[fullRange])
        let bot = String(text[botRange])
        let payload = String(text[payloadRange])
        let clean = "https://t.me/\(bot)"
        return ExteraBotReferralInfo(originalURL: original, botUsername: bot, referralPayload: payload, cleanURL: clean)
    }

    public static func stripZalgo(_ input: String) -> String {
        var result = ""
        result.reserveCapacity(input.count)
        var streak = 0
        for scalar in input.unicodeScalars {
            let v = scalar.value
            let isCombining = (0x0300...0x036F).contains(v)
                || (0x1AB0...0x1AFF).contains(v)
                || (0x1DC0...0x1DFF).contains(v)
                || (0x20D0...0x20FF).contains(v)
                || (0xFE20...0xFE2F).contains(v)
            if isCombining {
                streak += 1
                if streak <= 1 { result.unicodeScalars.append(scalar) }
            } else {
                streak = 0
                result.unicodeScalars.append(scalar)
            }
        }
        return result
    }

    public static func formatCount(_ count: Int, disableRounding: Bool) -> String {
        if disableRounding || count < 1000 {
            let nf = NumberFormatter()
            nf.numberStyle = .decimal
            nf.groupingSeparator = " "
            return nf.string(from: NSNumber(value: count)) ?? "\(count)"
        }
        if count >= 1_000_000 {
            return String(format: "%.1fM", Double(count) / 1_000_000.0).replacingOccurrences(of: ".", with: ",")
        }
        return String(format: "%.1fK", Double(count) / 1000.0).replacingOccurrences(of: ".", with: ",")
    }

    /// Detects `https://t.me/exteraSettings?s=<key>` links inside messages for in-chat preview cards.
    public static func extractExteraSettingLink(from text: String) -> (key: String, title: String, url: String)? {
        let pattern = #"https?://(?:t\.me|telegram\.me)/exteraSettings\?(?:[^ \n]*&)?(s|p)=([A-Za-z0-9_.-]+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)),
              let fullR = Range(match.range, in: text),
              let paramR = Range(match.range(at: 1), in: text),
              let valR = Range(match.range(at: 2), in: text) else {
            return nil
        }
        let param = String(text[paramR]).lowercased()
        let key = String(text[valR])
        let labels: [String: String] = [
            "fonts": "Свои шрифты (Google Fonts)",
            "inlinehighlights": "Подсветка цен, единиц и времени",
            "wsproxy": "Встроенный WebSocket-прокси",
            "feedtelegramnews": "Лента и «Новости» Telegram",
            "eventtype": "Праздничные иконки и снег",
            "messagemenu": "Меню сообщения exteraGram",
            "inlinemathresult": "Инлайн-вычисления",
            "inlinetimezones": "Часовые пояса",
            "plugins": "Плагины JS и анализатор",
            "avatarcorners": "Закругление аватарок"
        ]
        let title = param == "p" ? "Плагин: \(key)" : (labels[key.lowercased()] ?? "Настройка exteraGram: \(key)")
        return (param == "p" ? "plugin:\(key)" : key, title, String(text[fullR]))
    }

    /// Lightweight "Sent from ..." platform detector from media filename / mime / dimensions
    public static func detectPlatform(fileName: String?, mimeType: String?) -> String? {
        let name = (fileName ?? "").lowercased()
        let mime = (mimeType ?? "").lowercased()
        if name.hasPrefix("img_") && (name.hasSuffix(".heic") || name.hasSuffix(".mov") || name.hasSuffix(".jpg")) {
            return "iOS (iPhone)"
        }
        if name.hasPrefix("pxl_") { return "Android (Google Pixel)" }
        if name.hasPrefix("mvimg_") || name.hasPrefix("20") && name.contains("_") { return "Android" }
        if name.hasPrefix("photo_20") && name.contains("@") { return "Telegram Desktop" }
        if mime == "audio/ogg" && name.hasPrefix("audio_") { return "Telegram Mobile / Desktop" }
        if mime == "video/mp4" && name.hasPrefix("document_") { return "Telegram Desktop / Web" }
        return nil
    }
}
