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

/// Local input results, with an offline (not live) currency table:
/// - Math with trailing `=` and superscript powers (`2³`, `5²`, `10⁶`)
/// - Currencies including TON & GRAM (`100 usd to rub`, `10 ton`)
/// - Units (`25 c to f`, `10 km to mi`, `512 mb to gb`)
/// - World Time Zones by city OR country name (`time tokyo`, `время япония`, `time usa`)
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
        "USDT": 92.5,
        "TON": 485.0,
        "GRAM": 0.45,
        "BTC": 8_600_000.0
    ]

    private let ratesToRUB: [String: Double]

    public init(ratesToRUB: [String: Double] = ExteraInlineEngine.defaultRatesToRUB) {
        self.ratesToRUB = ratesToRUB
    }

    public func evaluate(_ rawInput: String, prefs: ExteraPreferences = ExteraConfigStore.shared.preferences) -> ExteraInlineResult? {
        let trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.utf16.count <= 512, trimmed.count >= 2 else { return nil }

        if prefs.inlineTimeZonesEnabled, let tz = evaluateTimeZone(trimmed.hasSuffix("=") ? String(trimmed.dropLast()) : trimmed) {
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

    /// Handle a typed space at the end of a complete expression. Return only
    /// the inserted suffix so UIKit can retain earlier lines and their entities.
    public static func spaceCompletion(in string: NSString, range: NSRange, replacement: String, prefs: ExteraPreferences? = nil) -> String? {
        guard replacement == " ", range.length == 0, range.location > 0,
              range.location == string.length, string.character(at: range.location - 1) == 61 else { return nil }
        let line = string.lineRange(for: NSRange(location: range.location - 1, length: 1))
        guard line.length <= 256 else { return nil }
        let query = string.substring(with: line)
        let settings = prefs ?? ExteraConfigStore.shared.preferences
        guard let result = Self().evaluate(query, prefs: settings) else { return nil }
        return " " + result.insertText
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
        let amountText = String(clean[amtRange]).replacingOccurrences(of: ",", with: ".")
        guard let amount = Double(amountText), amount.isFinite,
              amount > 0 || !amountText.contains(where: { $0 != "0" && $0 != "." }) else { return nil }
        let src = normalizeCurrency(String(clean[srcRange]))
        let dst: String
        if let dstRange = Range(match.range(at: 3), in: clean) {
            dst = normalizeCurrency(String(clean[dstRange]))
        } else {
            dst = (src == "RUB") ? "USD" : "RUB"
        }
        guard let srcRate = ratesToRUB[src], srcRate.isFinite, srcRate > 0,
              let dstRate = ratesToRUB[dst], dstRate.isFinite, dstRate > 0 else { return nil }
        let converted = src == dst ? amount : (amount * srcRate) / dstRate
        guard converted.isFinite, amount == 0 || converted > 0 else { return nil }
        let formatted = "\(formatCurrencyAmount(converted, code: dst)) \(dst)"
        // The chat and caption toolbars insert only insertText, never the subtitle.
        let result = src == dst ? formatted : "≈ \(formatted) (офлайн-курс)"
        return ExteraInlineResult(
            kind: .currency,
            displayTitle: result,
            subtitle: "\(formatCurrencyAmount(amount, code: src)) \(src) → \(dst)",
            insertText: result,
            symbolName: "banknote"
        )
    }

    private func formatCurrencyAmount(_ value: Double, code: String) -> String {
        // A nonzero value smaller than the last displayed digit must not become "0".
        if value > 0 && value < 1e-8 {
            return String(format: "%.6g", locale: Locale(identifier: "en_US_POSIX"), value)
                .replacingOccurrences(of: ".", with: ",")
        }
        let useExtraPrecision = value < 0.01 || ["BTC", "TON", "GRAM", "USDT"].contains(code)
        return formatNumber(value, maximumFractionDigits: useExtraPrecision ? 8 : 2)
    }

    private func normalizeCurrency(_ raw: String) -> String {
        switch raw.uppercased() {
        case "$": return "USD"
        case "€": return "EUR"
        case "₽": return "RUB"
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
        guard val.isFinite, let converted = convertUnit(val, from: src, to: dst), converted.isFinite else { return nil }
        let formatted = formatNumber(converted, maximumFractionDigits: 6)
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
        guard cleaned.utf16.count <= 256 else { return nil }
        cleaned = normalizeSuperscripts(cleaned)
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: ",", with: ".")
            .replacingOccurrences(of: "×", with: "*")
            .replacingOccurrences(of: "÷", with: "/")
            .replacingOccurrences(of: "−", with: "-")
            .replacingOccurrences(of: "π", with: "pi")

        let hasOp = cleaned.contains(where: { "+-*/^%".contains($0) }) || cleaned.lowercased().contains("sqrt(")
        guard hasOp else { return nil }

        var parser = ExteraMathParser(source: cleaned)
        guard let result = parser.parseExpression(), parser.isAtEnd, result.isFinite else { return nil }
        let formatted = formatNumber(result, maximumFractionDigits: 10)
        return ExteraInlineResult(
            kind: .math,
            displayTitle: "= \(formatted)",
            subtitle: "Инлайн-вычисление",
            insertText: formatted,
            symbolName: "function"
        )
    }

    private func formatNumber(_ value: Double, maximumFractionDigits: Int = 2) -> String {
        if value != 0 && (abs(value) < pow(10.0, -Double(maximumFractionDigits)) || abs(value) >= 1e15) {
            return String(format: "%.10g", locale: Locale(identifier: "en_US_POSIX"), value)
                .replacingOccurrences(of: ".", with: ",")
        }
        if value == value.rounded() && abs(value) < 1e15 {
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
        nf.maximumFractionDigits = maximumFractionDigits
        return nf.string(from: NSNumber(value: value)) ?? String(format: "%.\(maximumFractionDigits)f", value)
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
        guard var left = parseUnary() else { return nil }
        while let ch = cur, ch == "*" || ch == "/" || ch == "%" {
            idx += 1
            guard let right = parseUnary() else { return nil }
            if ch == "*" { left *= right }
            else if ch == "/" {
                guard right != 0 else { return nil }
                left /= right
            } else {
                guard right != 0 else { return nil }
                left = left.truncatingRemainder(dividingBy: right)
            }
        }
        return left
    }

    private mutating func parsePower() -> Double? {
        guard let base = parsePrimary() else { return nil }
        if cur == "^" {
            idx += 1
            guard let exp = parseUnary() else { return nil }
            return pow(base, exp)
        }
        return base
    }

    private mutating func parseUnary() -> Double? {
        if cur == "-" { idx += 1; guard let v = parseUnary() else { return nil }; return -v }
        if cur == "+" { idx += 1; return parseUnary() }
        return parsePower()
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
