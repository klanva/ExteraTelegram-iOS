import Foundation

public enum ExteraInlineResultKind: String {
    case math
    case currency
    case unit
    case timeZone
}

public struct ExteraInlineResult: Equatable {
    public let kind: ExteraInlineResultKind
    public let displayTitle: String
    public let subtitle: String
    public let insertText: String
    public let symbolName: String

    public init(kind: ExteraInlineResultKind, displayTitle: String, subtitle: String, insertText: String, symbolName: String) {
        self.kind = kind
        self.displayTitle = displayTitle
        self.subtitle = subtitle
        self.insertText = insertText
        self.symbolName = symbolName
    }
}

public struct ExteraInlineHighlight: Identifiable, Equatable {
    public let id: String
    public let kind: ExteraInlineResultKind
    public let matchedText: String
    public let primaryConversion: String
    public let alternatives: [String]
    public let symbolName: String

    public init(id: String, kind: ExteraInlineResultKind, matchedText: String, primaryConversion: String, alternatives: [String], symbolName: String) {
        self.id = id
        self.kind = kind
        self.matchedText = matchedText
        self.primaryConversion = primaryConversion
        self.alternatives = alternatives
        self.symbolName = symbolName
    }
}

/// Live exchange rates cache backed by Coinbase API (`api.coinbase.com/v2/exchange-rates?currency=USD`, exact exteraGram 13.4.6 source).
public final class ExteraRatesCache {
    public static let shared = ExteraRatesCache()
    private let lock = NSLock()
    private var cachedRatesToRUB: [String: Double] = ExteraInlineEngine.defaultRatesToRUB
    private var lastFetchAt: Date = .distantPast

    public var currentRatesToRUB: [String: Double] {
        lock.withLock { cachedRatesToRUB }
    }

    private func shouldFetchRates() -> Bool {
        lock.withLock { Date().timeIntervalSince(lastFetchAt) > 1800 }
    }

    private func storeRates(_ updated: [String: Double]) {
        lock.withLock {
            cachedRatesToRUB = updated
            lastFetchAt = Date()
        }
    }

    public func refreshIfNeeded() async {
        guard shouldFetchRates(), let url = URL(string: "https://api.coinbase.com/v2/exchange-rates?currency=USD") else { return }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                  let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let dataObj = root["data"] as? [String: Any],
                  let rawRates = dataObj["rates"] as? [String: String],
                  let rubPerUsd = Double(rawRates["RUB"] ?? ""), rubPerUsd > 0 else {
                return
            }
            var updated = ExteraInlineEngine.defaultRatesToRUB
            updated["RUB"] = 1.0
            updated["USD"] = rubPerUsd
            updated["USDT"] = rubPerUsd
            for code in ["EUR", "GBP", "CNY", "KZT", "BYN", "UAH", "TRY", "JPY", "TON", "BTC", "ETH"] {
                if let perUsd = Double(rawRates[code] ?? ""), perUsd > 0 {
                    updated[code] = rubPerUsd / perUsd
                }
            }
            storeRates(updated)
        } catch {
            // Keep cached fallback rates silently
        }
    }
}

/// Faithful port of exteraGram 13.4.6 live input results & message inline highlights:
/// - Math with trailing `=` and superscript powers (`2³`, `5²`, `10⁶`)
/// - Currencies including TON, BTC, ETH & GRAM via live Coinbase rates
/// - Units (`25 c to f`, `10 km to mi`, `512 mb to gb`)
/// - World Time Zones & in-message price/unit/time highlight extraction
public struct ExteraInlineEngine {
    public static let defaultRatesToRUB: [String: Double] = [
        "RUB": 1.0,
        "USD": 92.5,
        "EUR": 100.4,
        "GBP": 117.2,
        "CNY": 12.8,
        "KZT": 0.19,
        "BYN": 28.4,
        "UAH": 2.25,
        "TRY": 2.70,
        "JPY": 0.61,
        "USDT": 92.5,
        "TON": 485.0,
        "GRAM": 0.45,
        "ETH": 310_000.0,
        "BTC": 8_600_000.0
    ]

    private let ratesToRUB: [String: Double]

    public init(ratesToRUB: [String: Double] = ExteraRatesCache.shared.currentRatesToRUB) {
        self.ratesToRUB = ratesToRUB
    }

    /// Scans any message text for prices/currencies, physical units, and timezone-tagged times (exteraGram 13.4.6 inlineHighlights).
    public func extractHighlights(from text: String, localTimeZone: TimeZone = .current) -> [ExteraInlineHighlight] {
        guard !text.isEmpty else { return [] }
        var results: [ExteraInlineHighlight] = []
        var seen = Set<String>()

        // 1. Prefix-symbol prices: $49.99, €120, £15, ¥500
        let prefixCurrencyPattern = #"(\$|€|£|¥)\s*(\d+(?:[ \u00A0]\d{3})*(?:[.,]\d{1,4})?)"#
        if let rx = try? NSRegularExpression(pattern: prefixCurrencyPattern) {
            for m in rx.matches(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)) {
                guard let fullR = Range(m.range, in: text),
                      let symR = Range(m.range(at: 1), in: text),
                      let numR = Range(m.range(at: 2), in: text) else { continue }
                let matched = String(text[fullR])
                let numStr = String(text[numR]).replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "\u{00A0}", with: "").replacingOccurrences(of: ",", with: ".")
                guard let amt = Double(numStr), amt > 0 else { continue }
                let code = normalizeCurrency(String(text[symR]))
                if let hl = buildCurrencyHighlight(matched: matched, amount: amt, code: code), seen.insert(hl.id).inserted {
                    results.append(hl)
                }
            }
        }

        // 2. Suffix-symbol/code prices: 1500 ₽, 100 USD, 12.5 TON, 5000 ₸, 200 ₴
        let suffixCurrencyPattern = #"(?<![\w.])(\d+(?:[ \u00A0]\d{3})*(?:[.,]\d{1,4})?)\s*(₽|₸|₴|€|\$|£|¥|USD|EUR|RUB|GBP|CNY|KZT|BYN|UAH|TRY|USDT|TON|BTC|ETH)\b"#
        if let rx = try? NSRegularExpression(pattern: suffixCurrencyPattern, options: [.caseInsensitive]) {
            for m in rx.matches(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)) {
                guard let fullR = Range(m.range, in: text),
                      let numR = Range(m.range(at: 1), in: text),
                      let codeR = Range(m.range(at: 2), in: text) else { continue }
                let matched = String(text[fullR])
                let numStr = String(text[numR]).replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "\u{00A0}", with: "").replacingOccurrences(of: ",", with: ".")
                guard let amt = Double(numStr), amt > 0 else { continue }
                let code = normalizeCurrency(String(text[codeR]))
                if let hl = buildCurrencyHighlight(matched: matched, amount: amt, code: code), seen.insert(hl.id).inserted {
                    results.append(hl)
                }
            }
        }

        // 3. Physical units: 15 km, 72 кг, 25 °C, 98.6 °F, 512 GB, 6 ft
        let unitPattern = #"(?<![\w.])(-?\d+(?:[.,]\d{1,2})?)\s*(km|км|mi|ft|cm|см|kg|кг|lb|°c|°f|mb|мб|gb|гб|tb|тб)\b"#
        if let rx = try? NSRegularExpression(pattern: unitPattern, options: [.caseInsensitive]) {
            for m in rx.matches(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)) {
                guard let fullR = Range(m.range, in: text),
                      let numR = Range(m.range(at: 1), in: text),
                      let unitR = Range(m.range(at: 2), in: text) else { continue }
                let matched = String(text[fullR])
                guard let val = Double(String(text[numR]).replacingOccurrences(of: ",", with: ".")) else { continue }
                let src = normalizeUnit(String(text[unitR]))
                let dst = defaultCounterpart(src)
                if let conv = convertUnit(val, from: src, to: dst) {
                    let primary = "\(formatNumber(conv)) \(dst)"
                    let hl = ExteraInlineHighlight(
                        id: "unit:\(matched.lowercased())",
                        kind: .unit,
                        matchedText: matched,
                        primaryConversion: primary,
                        alternatives: ["\(formatNumber(val)) \(src) = \(primary)"],
                        symbolName: "ruler"
                    )
                    if seen.insert(hl.id).inserted { results.append(hl) }
                }
            }
        }

        // 4. Time with timezone: 14:30 MSK, 9:00 PM EST, 18:00 UTC, 10:15 CET, 21:00 JST
        let timePattern = #"\b(\d{1,2}):(\d{2})(?:\s*(AM|PM))?\s*(MSK|МСК|UTC|GMT|EST|EDT|PST|PDT|CET|CEST|JST|KST|BST|IST)\b"#
        if let rx = try? NSRegularExpression(pattern: timePattern, options: [.caseInsensitive]) {
            let tzOffsets: [String: Int] = [
                "MSK": 3, "МСК": 3, "UTC": 0, "GMT": 0,
                "EST": -5, "EDT": -4, "PST": -8, "PDT": -7,
                "CET": 1, "CEST": 2, "JST": 9, "KST": 9, "BST": 1, "IST": 5
            ]
            for m in rx.matches(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)) {
                guard let fullR = Range(m.range, in: text),
                      let hR = Range(m.range(at: 1), in: text),
                      let minR = Range(m.range(at: 2), in: text),
                      let tzR = Range(m.range(at: 4), in: text),
                      var hour = Int(text[hR]),
                      let minute = Int(text[minR]),
                      minute < 60 else { continue }
                if let ampmR = Range(m.range(at: 3), in: text) {
                    let ampm = text[ampmR].uppercased()
                    if ampm == "PM" && hour < 12 { hour += 12 }
                    if ampm == "AM" && hour == 12 { hour = 0 }
                }
                guard hour < 24 else { continue }
                let tzCode = text[tzR].uppercased()
                guard let srcOffsetHours = tzOffsets[tzCode],
                      let srcTZ = TimeZone(secondsFromGMT: srcOffsetHours * 3600) else { continue }

                var cal = Calendar(identifier: .gregorian)
                cal.timeZone = srcTZ
                var comps = cal.dateComponents([.year, .month, .day], from: Date())
                comps.hour = hour
                comps.minute = minute
                guard let date = cal.date(from: comps) else { continue }

                let df = DateFormatter()
                df.locale = Locale(identifier: "ru_RU")
                df.timeZone = localTimeZone
                df.dateFormat = "HH:mm"
                let localStr = df.string(from: date)
                let matched = String(text[fullR])
                let localAbbr = localTimeZone.abbreviation(for: date) ?? "местн."
                let hl = ExteraInlineHighlight(
                    id: "tz:\(matched.lowercased())",
                    kind: .timeZone,
                    matchedText: matched,
                    primaryConversion: "\(localStr) (\(localAbbr))",
                    alternatives: ["Ваше время: \(localStr) (\(localTimeZone.identifier))"],
                    symbolName: "clock"
                )
                if seen.insert(hl.id).inserted { results.append(hl) }
            }
        }

        return results
    }

    private func buildCurrencyHighlight(matched: String, amount: Double, code: String) -> ExteraInlineHighlight? {
        guard let srcRate = ratesToRUB[code], srcRate > 0 else { return nil }
        let rub = amount * srcRate
        let targets: [String] = code == "RUB" ? ["USD", "EUR", "TON"] : (code == "USD" ? ["RUB", "EUR", "TON"] : ["RUB", "USD", "EUR"])
        var alts: [String] = []
        for dst in targets {
            if let r = ratesToRUB[dst], r > 0 {
                alts.append("\(formatNumber(rub / r)) \(dst)")
            }
        }
        guard let primary = alts.first else { return nil }
        return ExteraInlineHighlight(
            id: "cur:\(code):\(Int((amount * 100).rounded()))",
            kind: .currency,
            matchedText: matched,
            primaryConversion: primary,
            alternatives: alts,
            symbolName: "banknote"
        )
    }

    public func evaluate(_ rawInput: String, prefs: ExteraPreferences = ExteraConfigStore.shared.preferences) -> ExteraInlineResult? {
        let trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { return nil }

        if prefs.inlineTimeZonesEnabled, let tz = evaluateTimeZone(trimmed) {
            return tz
        }
        if prefs.inlineCurrencyEnabled, let curr = evaluateCurrency(trimmed) {
            return curr
        }
        if prefs.inlineUnitsEnabled, let unit = evaluateUnits(trimmed) {
            return unit
        }
        if prefs.inlineMathEnabled, let math = evaluateMath(trimmed) {
            return math
        }
        return nil
    }

    // MARK: - Currencies (USD/EUR/RUB/TON/GRAM/BTC...)

    private func evaluateCurrency(_ input: String) -> ExteraInlineResult? {
        let clean = input.hasSuffix("=") ? String(input.dropLast()).trimmingCharacters(in: .whitespaces) : input
        let pattern = #"^(\d+(?:[.,]\d+)?)\s*(usd|eur|rub|gbp|cny|kzt|byn|uah|try|usdt|ton|gram|btc|\$|€|₽)(?:\s*(?:to|in|в|->)\s*(usd|eur|rub|gbp|cny|kzt|byn|uah|try|usdt|ton|gram|btc|\$|€|₽))?$"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: clean, range: NSRange(clean.startIndex..<clean.endIndex, in: clean)),
              let amtRange = Range(match.range(at: 1), in: clean),
              let srcRange = Range(match.range(at: 2), in: clean) else {
            return nil
        }
        guard let amount = Double(String(clean[amtRange]).replacingOccurrences(of: ",", with: ".")) else { return nil }
        let src = normalizeCurrency(String(clean[srcRange]))
        let dst: String
        if let dstRange = Range(match.range(at: 3), in: clean) {
            dst = normalizeCurrency(String(clean[dstRange]))
        } else {
            dst = (src == "RUB") ? "USD" : "RUB"
        }
        guard let srcRate = ratesToRUB[src], let dstRate = ratesToRUB[dst], dstRate > 0 else { return nil }
        let converted = (amount * srcRate) / dstRate
        let formatted = formatNumber(converted)
        return ExteraInlineResult(
            kind: .currency,
            displayTitle: "\(formatted) \(dst)",
            subtitle: "\(formatNumber(amount)) \(src) → \(dst)",
            insertText: "\(formatted) \(dst)",
            symbolName: "banknote"
        )
    }

    private func normalizeCurrency(_ raw: String) -> String {
        switch raw.uppercased() {
        case "$": return "USD"
        case "€": return "EUR"
        case "₽": return "RUB"
        case "£": return "GBP"
        case "¥": return "JPY"
        case "₸": return "KZT"
        case "₴": return "UAH"
        default: return raw.uppercased()
        }
    }

    // MARK: - Units

    private func evaluateUnits(_ input: String) -> ExteraInlineResult? {
        let clean = input.hasSuffix("=") ? String(input.dropLast()).trimmingCharacters(in: .whitespaces) : input
        let pattern = #"^(-?\d+(?:[.,]\d+)?)\s*(km|км|mi|m|м|ft|cm|см|in|kg|кг|lb|g|г|c|°c|f|°f|mb|мб|gb|гб|tb|тб)(?:\s*(?:to|in|в|->)\s*(km|км|mi|m|м|ft|cm|см|in|kg|кг|lb|g|г|c|°c|f|°f|mb|мб|gb|гб|tb|тб))?$"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: clean, range: NSRange(clean.startIndex..<clean.endIndex, in: clean)),
              let valRange = Range(match.range(at: 1), in: clean),
              let srcRange = Range(match.range(at: 2), in: clean) else {
            return nil
        }
        guard let val = Double(String(clean[valRange]).replacingOccurrences(of: ",", with: ".")) else { return nil }
        let src = normalizeUnit(String(clean[srcRange]))
        let dst: String
        if let dstRange = Range(match.range(at: 3), in: clean) {
            dst = normalizeUnit(String(clean[dstRange]))
        } else {
            dst = defaultCounterpart(src)
        }
        guard let converted = convertUnit(val, from: src, to: dst) else { return nil }
        let formatted = formatNumber(converted)
        return ExteraInlineResult(
            kind: .unit,
            displayTitle: "\(formatted) \(dst)",
            subtitle: "\(formatNumber(val)) \(src) → \(dst)",
            insertText: "\(formatted) \(dst)",
            symbolName: "ruler"
        )
    }

    private func normalizeUnit(_ raw: String) -> String {
        switch raw.lowercased() {
        case "км": return "km"
        case "м": return "m"
        case "см": return "cm"
        case "кг": return "kg"
        case "г": return "g"
        case "°c": return "c"
        case "°f": return "f"
        case "мб": return "mb"
        case "гб": return "gb"
        case "тб": return "tb"
        default: return raw.lowercased()
        }
    }

    private func defaultCounterpart(_ unit: String) -> String {
        switch unit {
        case "km": return "mi"
        case "mi": return "km"
        case "m": return "ft"
        case "ft": return "m"
        case "cm": return "in"
        case "in": return "cm"
        case "kg": return "lb"
        case "lb": return "kg"
        case "g": return "kg"
        case "c": return "f"
        case "f": return "c"
        case "mb": return "gb"
        case "gb": return "mb"
        case "tb": return "gb"
        default: return unit
        }
    }

    private func convertUnit(_ value: Double, from: String, to: String) -> Double? {
        if from == to { return value }
        if from == "c" && to == "f" { return value * 9.0 / 5.0 + 32.0 }
        if from == "f" && to == "c" { return (value - 32.0) * 5.0 / 9.0 }
        let lengths: [String: Double] = ["m": 1.0, "km": 1000.0, "cm": 0.01, "mi": 1609.344, "ft": 0.3048, "in": 0.0254]
        if let f = lengths[from], let t = lengths[to] { return (value * f) / t }
        let mass: [String: Double] = ["g": 1.0, "kg": 1000.0, "lb": 453.59237]
        if let f = mass[from], let t = mass[to] { return (value * f) / t }
        let data: [String: Double] = ["mb": 1.0, "gb": 1024.0, "tb": 1_048_576.0]
        if let f = data[from], let t = data[to] { return (value * f) / t }
        return nil
    }

    // MARK: - World Time Zones by City OR Country Name (v13.2.2)

    private func evaluateTimeZone(_ input: String) -> ExteraInlineResult? {
        let lower = input.lowercased()
        let query: String?
        if lower.hasPrefix("time ") {
            query = String(lower.dropFirst(5)).trimmingCharacters(in: .whitespaces)
        } else if lower.hasPrefix("время ") {
            query = String(lower.dropFirst(6)).trimmingCharacters(in: .whitespaces)
        } else {
            query = nil
        }
        guard let key = query, !key.isEmpty else { return nil }
        let zones: [String: (tz: String, title: String)] = [
            "moscow": ("Europe/Moscow", "Москва"), "москва": ("Europe/Moscow", "Москва"), "россия": ("Europe/Moscow", "Москва"), "russia": ("Europe/Moscow", "Москва"),
            "london": ("Europe/London", "Лондон"), "лондон": ("Europe/London", "Лондон"), "uk": ("Europe/London", "Лондон"), "великобритания": ("Europe/London", "Лондон"),
            "berlin": ("Europe/Berlin", "Берлин"), "берлин": ("Europe/Berlin", "Берлин"), "germany": ("Europe/Berlin", "Берлин"), "германия": ("Europe/Berlin", "Берлин"),
            "dubai": ("Asia/Dubai", "Дубай"), "дубай": ("Asia/Dubai", "Дубай"), "uae": ("Asia/Dubai", "Дубай"), "оаэ": ("Asia/Dubai", "Дубай"),
            "tokyo": ("Asia/Tokyo", "Токио"), "токио": ("Asia/Tokyo", "Токио"), "japan": ("Asia/Tokyo", "Токио"), "япония": ("Asia/Tokyo", "Токио"),
            "ny": ("America/New_York", "Нью-Йорк"), "new york": ("America/New_York", "Нью-Йорк"), "usa": ("America/New_York", "США (EST)"), "сша": ("America/New_York", "США (EST)"),
            "la": ("America/Los_Angeles", "Лос-Анджелес"), "almaty": ("Asia/Almaty", "Алматы"), "алматы": ("Asia/Almaty", "Алматы"), "казахстан": ("Asia/Almaty", "Алматы"),
            "istanbul": ("Europe/Istanbul", "Стамбул"), "стамбул": ("Europe/Istanbul", "Стамбул"), "турция": ("Europe/Istanbul", "Стамбул"), "turkey": ("Europe/Istanbul", "Стамбул"),
            "seoul": ("Asia/Seoul", "Сеул"), "сеул": ("Asia/Seoul", "Сеул"), "корея": ("Asia/Seoul", "Сеул"), "korea": ("Asia/Seoul", "Сеул")
        ]
        guard let hit = zones[key], let tz = TimeZone(identifier: hit.tz) else { return nil }
        let df = DateFormatter()
        df.locale = Locale(identifier: "ru_RU")
        df.timeZone = tz
        df.dateFormat = "HH:mm"
        let formatted = df.string(from: Date())
        return ExteraInlineResult(
            kind: .timeZone,
            displayTitle: "\(hit.title): \(formatted)",
            subtitle: "Часовой пояс",
            insertText: "\(hit.title) — \(formatted)",
            symbolName: "clock"
        )
    }

    // MARK: - Math Evaluator with Superscript Powers (`2³`, `5²`, `10⁶`) & Trailing `=`

    private func normalizeSuperscripts(_ source: String) -> String {
        let map: [Character: Character] = [
            "⁰": "0", "¹": "1", "²": "2", "³": "3", "⁴": "4",
            "⁵": "5", "⁶": "6", "⁷": "7", "⁸": "8", "⁹": "9", "⁻": "-"
        ]
        var out = ""
        var inSuperscript = false
        var supBuf = ""
        for ch in source {
            if let mapped = map[ch] {
                inSuperscript = true
                supBuf.append(mapped)
            } else {
                if inSuperscript {
                    out.append("^(\(supBuf))")
                    supBuf = ""
                    inSuperscript = false
                }
                out.append(ch)
            }
        }
        if inSuperscript {
            out.append("^(\(supBuf))")
        }
        return out
    }

    private func evaluateMath(_ input: String) -> ExteraInlineResult? {
        var cleaned = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasSuffix("=") {
            cleaned = String(cleaned.dropLast())
        }
        cleaned = normalizeSuperscripts(cleaned)
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: ",", with: ".")
            .replacingOccurrences(of: "×", with: "*")
            .replacingOccurrences(of: "÷", with: "/")
            .replacingOccurrences(of: "π", with: String(Double.pi))

        let hasOp = cleaned.contains(where: { "+-*/^%".contains($0) }) || cleaned.lowercased().contains("sqrt(")
        guard hasOp else { return nil }

        var parser = ExteraMathParser(source: cleaned)
        guard let result = parser.parseExpression(), parser.isAtEnd, result.isFinite else { return nil }
        let formatted = formatNumber(result)
        return ExteraInlineResult(
            kind: .math,
            displayTitle: "= \(formatted)",
            subtitle: "Инлайн-вычисление",
            insertText: formatted,
            symbolName: "function"
        )
    }

    private func formatNumber(_ value: Double) -> String {
        if abs(value.rounded() - value) < 1e-9 && abs(value) < 1e15 {
            let nf = NumberFormatter()
            nf.numberStyle = .decimal
            nf.groupingSeparator = " "
            nf.maximumFractionDigits = 0
            return nf.string(from: NSNumber(value: value.rounded())) ?? "\(Int64(value.rounded()))"
        }
        let nf = NumberFormatter()
        nf.numberStyle = .decimal
        nf.groupingSeparator = " "
        nf.decimalSeparator = ","
        nf.maximumFractionDigits = 2
        return nf.string(from: NSNumber(value: value)) ?? String(format: "%.2f", value)
    }
}

private struct ExteraMathParser {
    let chars: [Character]
    var idx: Int = 0
    init(source: String) { self.chars = Array(source) }
    var isAtEnd: Bool { idx >= chars.count }
    private var cur: Character? { idx < chars.count ? chars[idx] : nil }

    mutating func parseExpression() -> Double? {
        guard var left = parseTerm() else { return nil }
        while let ch = cur, ch == "+" || ch == "-" {
            idx += 1
            guard let right = parseTerm() else { return nil }
            left = (ch == "+") ? (left + right) : (left - right)
        }
        return left
    }

    private mutating func parseTerm() -> Double? {
        guard var left = parsePower() else { return nil }
        while let ch = cur, ch == "*" || ch == "/" || ch == "%" {
            idx += 1
            guard let right = parsePower() else { return nil }
            if ch == "*" { left *= right }
            else if ch == "/" {
                guard abs(right) > 1e-12 else { return nil }
                left /= right
            } else {
                guard abs(right) > 1e-12 else { return nil }
                left = left.truncatingRemainder(dividingBy: right)
            }
        }
        return left
    }

    private mutating func parsePower() -> Double? {
        guard let base = parseUnary() else { return nil }
        if cur == "^" {
            idx += 1
            guard let exp = parsePower() else { return nil }
            return pow(base, exp)
        }
        return base
    }

    private mutating func parseUnary() -> Double? {
        if cur == "-" { idx += 1; guard let v = parseUnary() else { return nil }; return -v }
        if cur == "+" { idx += 1; return parseUnary() }
        return parsePrimary()
    }

    private mutating func parsePrimary() -> Double? {
        if cur == "(" {
            idx += 1
            guard let v = parseExpression(), cur == ")" else { return nil }
            idx += 1
            return v
        }
        if match("sqrt(") {
            guard let v = parseExpression(), cur == ")", v >= 0 else { return nil }
            idx += 1
            return sqrt(v)
        }
        if match("pi") { return Double.pi }
        let start = idx
        var hasDot = false
        while let ch = cur, ch.isNumber || (ch == "." && !hasDot) {
            if ch == "." { hasDot = true }
            idx += 1
        }
        guard idx > start else { return nil }
        return Double(String(chars[start..<idx]))
    }

    private mutating func match(_ word: String) -> Bool {
        let target = Array(word)
        guard idx + target.count <= chars.count else { return false }
        for offset in 0..<target.count {
            if chars[idx + offset].lowercased() != String(target[offset]) { return false }
        }
        idx += target.count
        return true
    }
}
