import Foundation

// MARK: - Pure exteraGram 13.2.2 Settings (ZERO AyuGram, ZERO Telemetry)

public enum ExteraAIProvider: String, Codable, CaseIterable, Identifiable {
    case gemini
    case openai
    case perplexity
    case custom

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .gemini: return "Google Gemini"
        case .openai: return "OpenAI / Responses API"
        case .perplexity: return "Perplexity"
        case .custom: return "Свой API (OpenAI-совм.)"
        }
    }
    public var defaultBaseURL: String {
        switch self {
        case .gemini: return "https://generativelanguage.googleapis.com/v1beta"
        case .openai: return "https://api.openai.com/v1"
        case .perplexity: return "https://api.perplexity.ai"
        case .custom: return "https://api.openai.com/v1"
        }
    }
    public var defaultModel: String {
        switch self {
        case .gemini: return "gemini-2.5-flash"
        case .openai: return "gpt-4o-mini"
        case .perplexity: return "sonar"
        case .custom: return "gpt-4o-mini"
        }
    }
}

public struct ExteraAIRole: Identifiable, Codable, Equatable {
    public var id: String
    public var name: String
    public var systemPrompt: String
    public var temperature: Double
    public var reasoningEnabled: Bool

    public init(id: String = UUID().uuidString, name: String, systemPrompt: String, temperature: Double = 0.7, reasoningEnabled: Bool = false) {
        self.id = id
        self.name = name
        self.systemPrompt = systemPrompt
        self.temperature = temperature
        self.reasoningEnabled = reasoningEnabled
    }
}

public struct ExteraCustomPill: Identifiable, Codable, Equatable {
    public var id: String
    public var title: String
    public var symbolName: String
    public var accentHex: String
    public var apiURL: String
    public var jsonPath: String
    public var prefix: String
    public var suffix: String
    public var tapURL: String
    public var isEnabled: Bool

    public init(
        id: String = UUID().uuidString,
        title: String,
        symbolName: String = "sparkles",
        accentHex: String = "#3B82F6",
        apiURL: String,
        jsonPath: String,
        prefix: String = "",
        suffix: String = "",
        tapURL: String = "",
        isEnabled: Bool = true
    ) {
        self.id = id
        self.title = title
        self.symbolName = symbolName
        self.accentHex = accentHex
        self.apiURL = apiURL
        self.jsonPath = jsonPath
        self.prefix = prefix
        self.suffix = suffix
        self.tapURL = tapURL
        self.isEnabled = isEnabled
    }
}

public struct ExteraPreferences: Codable, Equatable {
    // Inline Results (exteraGram 13.2.2)
    public var inlineMathEnabled: Bool = true
    public var inlineCurrencyEnabled: Bool = true
    public var inlineUnitsEnabled: Bool = true
    public var inlineTimeZonesEnabled: Bool = true

    // Chats & Utilities (exteraGram 13.2.2)
    public var hexColorPreviewEnabled: Bool = true
    public var filterZalgoEnabled: Bool = true
    public var disableNumberRounding: Bool = true
    public var botReferralGuardEnabled: Bool = true
    public var ipInspectorEnabled: Bool = true
    public var platformFingerprintEnabled: Bool = true
    public var showRepeatAction: Bool = true
    public var showMessageShotAction: Bool = true
    public var showAIAction: Bool = true
    public var messageShotHideAuthor: Bool = false
    public var messageShotShowTime: Bool = true
    public var messageShotWatermark: Bool = false

    // Pill Stack (exteraGram 13.2.2)
    public var pillStackEnabled: Bool = true
    public var weatherCity: String = "Москва"
    public var weatherLat: Double = 55.7558
    public var weatherLon: Double = 37.6173
    public var customPills: [ExteraCustomPill] = [
        ExteraCustomPill(
            id: "pill-ton-usd",
            title: "TON",
            symbolName: "diamond.fill",
            accentHex: "#0098EA",
            apiURL: "https://api.coingecko.com/api/v3/simple/price?ids=the-open-network&vs_currencies=usd",
            jsonPath: "the-open-network.usd",
            prefix: "$",
            suffix: "",
            tapURL: "https://ton.org",
            isEnabled: true
        ),
        ExteraCustomPill(
            id: "pill-usd-rub",
            title: "USD",
            symbolName: "banknote.fill",
            accentHex: "#22C55E",
            apiURL: "https://open.er-api.com/v6/latest/USD",
            jsonPath: "rates.RUB",
            prefix: "",
            suffix: " ₽",
            tapURL: "",
            isEnabled: true
        )
    ]

    // AI Chat & Free Replacement of Telegram AI (exteraGram 13.2.2)
    public var aiProvider: ExteraAIProvider = .gemini
    public var aiApiKey: String = ""
    public var aiBaseURL: String = ExteraAIProvider.gemini.defaultBaseURL
    public var aiModel: String = ExteraAIProvider.gemini.defaultModel
    public var aiActiveRoleId: String = "assistant"
    public var aiRoles: [ExteraAIRole] = [
        ExteraAIRole(id: "assistant", name: "Помощник", systemPrompt: "Отвечай кратко, точно и по делу на русском языке.", temperature: 0.7),
        ExteraAIRole(id: "summary", name: "Пересказ постов", systemPrompt: "Сделай краткую выжимку текста в 3–5 буллетов на русском без воды.", temperature: 0.3),
        ExteraAIRole(id: "proofread", name: "Корректор черновиков", systemPrompt: "Исправь ошибки и улучши стиль текста, верни только готовый исправленный текст без пояснений.", temperature: 0.2),
        ExteraAIRole(id: "translator", name: "Переводчик", systemPrompt: "Переведи текст естественно с сохранением смысла и форматирования Markdown.", temperature: 0.2),
        ExteraAIRole(id: "coder", name: "Инженер", systemPrompt: "Помогай с кодом, архитектурой и отладкой чётко и без лишней воды.", temperature: 0.3, reasoningEnabled: true)
    ]

    // JS Plugins (JavaScriptCore + Static Security Analyzer)
    public var pluginsEnabled: Bool = true
    public var pluginsSafeMode: Bool = false
    public var pluginsStaticAnalysis: Bool = true
    public var enabledPluginIds: [String] = [
        "extera.text_tools",
        "extera.typograph",
        "extera.quick_replies"
    ]

    // Self-Hosted Linux SSH Push Relay (NO official Telegram app needed)
    public var relayServerHost: String = "root@your-linux-vps"
    public var barkServerURL: String = "https://api.day.app"
    public var barkDeviceKey: String = ""
    public var barkAESKeyHex: String = ""

    public init() {}
}

public final class ExteraConfigStore: ObservableObject {
    public static let shared = ExteraConfigStore()
    private let defaults: UserDefaults
    private let key = "exteragram.native.preferences.v1"

    @Published public var preferences: ExteraPreferences {
        didSet { save() }
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: key),
           let decoded = try? JSONDecoder().decode(ExteraPreferences.self, from: data) {
            self.preferences = decoded
        } else {
            self.preferences = ExteraPreferences()
        }
    }

    public func save() {
        if let data = try? JSONEncoder().encode(preferences) {
            defaults.set(data, forKey: key)
        }
    }

    public func exportJSON() -> String? {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? enc.encode(preferences) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    public func importJSON(_ json: String) -> Bool {
        guard let data = json.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(ExteraPreferences.self, from: data) else {
            return false
        }
        preferences = decoded
        return true
    }
}
