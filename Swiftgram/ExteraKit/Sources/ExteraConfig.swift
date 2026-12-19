import Foundation

// MARK: - Pure exteraGram 13.2.2 Settings (ZERO AyuGram, ZERO Telemetry)
// All engine keys are mirrored directly to UserDefaults.standard so low-level
// Telegram-iOS submodules (AvatarNode, Display, TelegramPresentationData,
// ChatListUI, BrowserUI, ChatMessage*) read them live with zero extra Bazel deps.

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
    // 1. General (Основные) — wired directly into Telegram-iOS engine
    public var disableNumberRounding: Bool = false
    public var inAppVibration: Bool = true
    public var filterZalgoEnabled: Bool = true
    public var relativeLastSeen: Bool = true
    public var hideArchiveFolder: Bool = false
    public var disableUnarchiveSwipe: Bool = true
    public var enableAdBlock: Bool = true
    public var disableGTranslateFallback: Bool = false
    public var showPhoneCountry: Bool = true
    public var openHtmlInBrowser: Bool = true

    // 2. Appearance (Внешний вид) — wired directly into AvatarNode, Display/Font & ChatListUI
    public var avatarCorners: Double = 28.0
    public var singleCornerRadius: Bool = true
    public var titleTextMode: Int = 2 // 0=Чаты, 1=exteraGram, 2=@username, 3=Имя
    public var hideFloatingButton: Bool = true
    public var tabCounterMode: Int = 2 // 0=Все, 1=Незаглушённые, 2=Откл.
    public var customFontFamily: String = ""
    public var customFontFallback: String = ""
    public var festiveEventType: Int = 0 // 0=Авто, 1=Зима, 2=Валентин, 3=Хэллоуин, 4=Выкл.

    // 3. Chats & Messages (Чаты и Сообщения) — wired directly into ChatMessage* nodes
    public var stickerShape: Int = 1 // 0=Прямоугольная, 1=Закруглённая, 2=Сообщение
    public var replyColors: Bool = true
    public var replyEmoji: Bool = true
    public var replyBackground: Bool = true
    public var hideReactionsPrivate: Bool = false
    public var hideReactionsGroups: Bool = false
    public var hideReactionsChannels: Bool = false
    public var telegramAiEnabled: Bool = false
    public var disableGreetingSticker: Bool = false
    public var hideKeyboardOnScroll: Bool = true
    public var addCommaAfterMention: Bool = true
    public var removeMessageTail: Bool = true
    public var replaceEditedWithIcon: Bool = true
    public var showForwardsCount: Bool = true
    public var hideShareButton: Bool = false
    public var doubleTapSeekSec: Double = 10.0
    public var deleteOnEmptyEdit: Bool = true

    // 4. Inline Results & Message Highlights (exteraGram 13.4.6)
    public var inlineMathEnabled: Bool = true
    public var inlineCurrencyEnabled: Bool = true
    public var inlineUnitsEnabled: Bool = true
    public var inlineTimeZonesEnabled: Bool = true
    public var inlineHighlightsEnabled: Bool = true

    // 5. Context Menu & Message Tools (Меню сообщения exteraGram 13.4.6)
    public var hexColorPreviewEnabled: Bool = true
    public var botReferralGuardEnabled: Bool = true
    public var ipInspectorEnabled: Bool = true
    public var platformFingerprintEnabled: Bool = true
    public var showCopyPhotoAction: Bool = true
    public var showRepeatAction: Bool = true
    public var showSaveNoAuthorAction: Bool = true
    public var showDeleteOwnMessagesAction: Bool = true
    public var showMessageShotAction: Bool = true
    public var showAIAction: Bool = true
    public var showDetailsAction: Bool = true
    public var showExportChatAction: Bool = true
    public var showLyricsAction: Bool = true
    public var messageShotHideAuthor: Bool = false
    public var messageShotShowTime: Bool = true
    public var messageShotWatermark: Bool = false

    // 5b. Feed 13.4.6 & WebSocket Proxy
    public var feedTelegramNews: Bool = false
    public var feedInterests: [String] = []
    public var wsProxyMode: ExteraWSProxyMode = .off
    public var wsProxyCustomURL: String = ""
    public var wsProxySecret: String = ""

    // 6. Pill Stack (exteraGram 13.2.2)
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

    // 7. AI Chat (Direct HTTPS to user's own API key, ZERO relay)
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

    // 8. JS Plugins (JavaScriptCore + Static Security Analyzer)
    public var pluginsEnabled: Bool = true
    public var pluginsSafeMode: Bool = false
    public var pluginsStaticAnalysis: Bool = true
    public var enabledPluginIds: [String] = [
        "extera.text_tools",
        "extera.typograph",
        "extera.quick_replies",
        "extera.layout_fix"
    ]

    // 9. Self-Hosted Linux SSH Push Relay (NO official Telegram app needed)
    public var relayServerHost: String = "root@your-linux-vps"
    public var barkServerURL: String = "https://api.day.app"
    public var barkDeviceKey: String = ""
    public var barkAESKeyHex: String = ""

    public init() {}
}

public final class ExteraConfigStore: ObservableObject {
    public static let shared = ExteraConfigStore()
    private let defaults: UserDefaults
    private let key = "exteragram.native.preferences.v2"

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
        syncEngineKeys()
    }

    public func save() {
        if let data = try? JSONEncoder().encode(preferences) {
            defaults.set(data, forKey: key)
        }
        syncEngineKeys()
    }

    /// Mirrors every engine-level preference to flat UserDefaults keys read synchronously
    /// by AvatarNode, Display, TelegramPresentationData, ChatListUI, BrowserUI & ChatMessage*.
    public func syncEngineKeys() {
        let p = preferences
        defaults.set(p.disableNumberRounding, forKey: "extera_disableNumberRounding")
        defaults.set(p.inAppVibration, forKey: "extera_inAppVibration")
        defaults.set(p.filterZalgoEnabled, forKey: "extera_filterZalgo")
        defaults.set(p.relativeLastSeen, forKey: "extera_relativeLastSeen")
        defaults.set(p.hideArchiveFolder, forKey: "extera_hideArchiveFolder")
        defaults.set(p.disableUnarchiveSwipe, forKey: "extera_disableUnarchiveSwipe")
        defaults.set(p.enableAdBlock, forKey: "extera_enableAdBlock")

        defaults.set(p.avatarCorners, forKey: "extera_avatarCorners")
        defaults.set(p.singleCornerRadius, forKey: "extera_singleCornerRadius")
        defaults.set(p.titleTextMode, forKey: "extera_titleTextMode")
        defaults.set(p.hideFloatingButton, forKey: "extera_hideFloatingButton")
        defaults.set(p.tabCounterMode, forKey: "extera_tabCounterMode")

        defaults.set(p.stickerShape, forKey: "extera_stickerShape")
        defaults.set(p.replyColors, forKey: "extera_replyColors")
        defaults.set(p.replyEmoji, forKey: "extera_replyEmoji")
        defaults.set(p.replyBackground, forKey: "extera_replyBackground")
        defaults.set(p.hideReactionsPrivate, forKey: "extera_hideReactionsPrivate")
        defaults.set(p.hideReactionsGroups, forKey: "extera_hideReactionsGroups")
        defaults.set(p.hideReactionsChannels, forKey: "extera_hideReactionsChannels")
        defaults.set(p.telegramAiEnabled, forKey: "extera_telegramAiEnabled")
        defaults.set(p.disableGreetingSticker, forKey: "extera_disableGreetingSticker")
        defaults.set(p.hideKeyboardOnScroll, forKey: "extera_hideKeyboardOnScroll")
        defaults.set(p.addCommaAfterMention, forKey: "extera_addCommaAfterMention")
        defaults.set(p.removeMessageTail, forKey: "extera_removeMessageTail")
        defaults.set(p.replaceEditedWithIcon, forKey: "extera_replaceEditedWithIcon")
        defaults.set(p.showForwardsCount, forKey: "extera_showForwardsCount")
        defaults.set(p.hideShareButton, forKey: "extera_hideShareButton")
        defaults.set(p.doubleTapSeekSec, forKey: "extera_doubleTapSeekSec")

        defaults.set(p.disableGTranslateFallback, forKey: "extera_disableGTranslateFallback")
        defaults.set(p.showPhoneCountry, forKey: "extera_showPhoneCountry")
        defaults.set(p.openHtmlInBrowser, forKey: "extera_openHtmlInBrowser")
        defaults.set(p.customFontFamily, forKey: "extera_customFontFamily")
        defaults.set(p.customFontFallback, forKey: "extera_customFontFallback")
        defaults.set(p.festiveEventType, forKey: "extera_eventType")
        defaults.set(p.deleteOnEmptyEdit, forKey: "extera_deleteOnEmptyEdit")
        defaults.set(p.inlineHighlightsEnabled, forKey: "extera_inlineHighlights")
        defaults.set(p.feedTelegramNews, forKey: "extera_feedTelegramNews")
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
