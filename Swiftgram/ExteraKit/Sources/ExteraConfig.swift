import Foundation
#if canImport(Combine)
import Combine
#endif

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

    // 2. Appearance (Внешний вид) — wired directly into AvatarNode & ChatListUI
    public var avatarCorners: Double = 28.0
    public var singleCornerRadius: Bool = true
    // Optional storage keeps v2 backups readable, including those without this key.
    private var senderAvatars: Bool?
    public var showSenderAvatars: Bool {
        get { senderAvatars ?? true }
        set { senderAvatars = newValue }
    }
    public var titleTextMode: Int = 2 // 0=Чаты, 1=exteraGram, 2=@username, 3=Имя
    public var hideFloatingButton: Bool = true
    public var tabCounterMode: Int = 2 // 0=Все, 1=Незаглушённые, 2=Откл.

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

    // 4. Inline Results (Инлайн-вычисления v13.2.2)
    public var inlineMathEnabled: Bool = true
    public var inlineCurrencyEnabled: Bool = true
    public var inlineUnitsEnabled: Bool = true
    public var inlineTimeZonesEnabled: Bool = true

    // 5. Context Menu & Message Tools (Меню сообщения exteraGram)
    public var hexColorPreviewEnabled: Bool = true
    public var botReferralGuardEnabled: Bool = true
    public var ipInspectorEnabled: Bool = true
    public var platformFingerprintEnabled: Bool = true
    public var showCopyPhotoAction: Bool = true
    public var showRepeatAction: Bool = true
    public var showMessageShotAction: Bool = true
    public var showAIAction: Bool = true
    public var showDetailsAction: Bool = true
    public var showExportChatAction: Bool = true
    public var showLyricsAction: Bool = true
    public var messageShotHideAuthor: Bool = false
    public var messageShotShowTime: Bool = true
    public var messageShotWatermark: Bool = false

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
        "extera.quick_replies"
    ]

    // 9. Self-Hosted Linux SSH Push Relay (NO official Telegram app needed)
    public var relayServerHost: String = "root@your-linux-vps"
    public var barkServerURL: String = "https://api.day.app"
    public var barkDeviceKey: String = ""
    public var barkAESKeyHex: String = ""

    public init() {}
}

public final class ExteraConfigStore {
    public static let shared = ExteraConfigStore()
    private let defaults: UserDefaults
    private let key = "exteragram.native.preferences.v2"

    #if canImport(Combine)
    @Published
    #endif
    public var preferences: ExteraPreferences {
        didSet {
            if oldValue != preferences { save(previous: oldValue) }
        }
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

    public func save(previous: ExteraPreferences? = nil) {
        if let data = try? JSONEncoder().encode(preferences) {
            defaults.set(data, forKey: key)
        }
        syncEngineKeys(previous: previous)
    }

    /// Mirrors every engine-level preference to flat UserDefaults keys read synchronously
    /// by AvatarNode, Display, TelegramPresentationData, ChatListUI, BrowserUI & ChatMessage*.
    public func syncEngineKeys(previous: ExteraPreferences? = nil) {
        let p = preferences
        if previous?.disableNumberRounding != p.disableNumberRounding { defaults.set(p.disableNumberRounding, forKey: "extera_disableNumberRounding") }
        if previous?.inAppVibration != p.inAppVibration { defaults.set(p.inAppVibration, forKey: "extera_inAppVibration") }
        if previous?.filterZalgoEnabled != p.filterZalgoEnabled { defaults.set(p.filterZalgoEnabled, forKey: "extera_filterZalgo") }
        if previous?.relativeLastSeen != p.relativeLastSeen { defaults.set(p.relativeLastSeen, forKey: "extera_relativeLastSeen") }
        if previous?.hideArchiveFolder != p.hideArchiveFolder { defaults.set(p.hideArchiveFolder, forKey: "extera_hideArchiveFolder") }
        if previous?.disableUnarchiveSwipe != p.disableUnarchiveSwipe { defaults.set(p.disableUnarchiveSwipe, forKey: "extera_disableUnarchiveSwipe") }
        if previous?.enableAdBlock != p.enableAdBlock { defaults.set(p.enableAdBlock, forKey: "extera_enableAdBlock") }

        if previous?.avatarCorners != p.avatarCorners { defaults.set(p.avatarCorners, forKey: "extera_avatarCorners") }
        if previous?.singleCornerRadius != p.singleCornerRadius { defaults.set(p.singleCornerRadius, forKey: "extera_singleCornerRadius") }
        if previous?.showSenderAvatars != p.showSenderAvatars { defaults.set(p.showSenderAvatars, forKey: "extera_showSenderAvatars") }
        if previous?.titleTextMode != p.titleTextMode { defaults.set(p.titleTextMode, forKey: "extera_titleTextMode") }
        if previous?.hideFloatingButton != p.hideFloatingButton { defaults.set(p.hideFloatingButton, forKey: "extera_hideFloatingButton") }
        if previous?.tabCounterMode != p.tabCounterMode { defaults.set(p.tabCounterMode, forKey: "extera_tabCounterMode") }

        if previous?.stickerShape != p.stickerShape { defaults.set(p.stickerShape, forKey: "extera_stickerShape") }
        if previous?.replyColors != p.replyColors { defaults.set(p.replyColors, forKey: "extera_replyColors") }
        if previous?.replyEmoji != p.replyEmoji { defaults.set(p.replyEmoji, forKey: "extera_replyEmoji") }
        if previous?.replyBackground != p.replyBackground { defaults.set(p.replyBackground, forKey: "extera_replyBackground") }
        if previous?.hideReactionsPrivate != p.hideReactionsPrivate { defaults.set(p.hideReactionsPrivate, forKey: "extera_hideReactionsPrivate") }
        if previous?.hideReactionsGroups != p.hideReactionsGroups { defaults.set(p.hideReactionsGroups, forKey: "extera_hideReactionsGroups") }
        if previous?.hideReactionsChannels != p.hideReactionsChannels { defaults.set(p.hideReactionsChannels, forKey: "extera_hideReactionsChannels") }
        if previous?.telegramAiEnabled != p.telegramAiEnabled { defaults.set(p.telegramAiEnabled, forKey: "extera_telegramAiEnabled") }
        if previous?.disableGreetingSticker != p.disableGreetingSticker { defaults.set(p.disableGreetingSticker, forKey: "extera_disableGreetingSticker") }
        if previous?.hideKeyboardOnScroll != p.hideKeyboardOnScroll { defaults.set(p.hideKeyboardOnScroll, forKey: "extera_hideKeyboardOnScroll") }
        if previous?.addCommaAfterMention != p.addCommaAfterMention { defaults.set(p.addCommaAfterMention, forKey: "extera_addCommaAfterMention") }
        if previous?.removeMessageTail != p.removeMessageTail { defaults.set(p.removeMessageTail, forKey: "extera_removeMessageTail") }
        if previous?.replaceEditedWithIcon != p.replaceEditedWithIcon { defaults.set(p.replaceEditedWithIcon, forKey: "extera_replaceEditedWithIcon") }
        if previous?.showForwardsCount != p.showForwardsCount { defaults.set(p.showForwardsCount, forKey: "extera_showForwardsCount") }
        if previous?.hideShareButton != p.hideShareButton { defaults.set(p.hideShareButton, forKey: "extera_hideShareButton") }
        if previous?.doubleTapSeekSec != p.doubleTapSeekSec { defaults.set(p.doubleTapSeekSec, forKey: "extera_doubleTapSeekSec") }
    }

    public func exportJSON() -> String? {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        var backup = preferences
        backup.aiApiKey = ""
        backup.barkDeviceKey = ""
        backup.barkAESKeyHex = ""
        guard let data = try? enc.encode(backup) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    public func importJSON(_ json: String) -> Bool {
        guard let data = json.data(using: .utf8),
              var decoded = try? JSONDecoder().decode(ExteraPreferences.self, from: data),
              (0...28).contains(decoded.avatarCorners),
              (0...3).contains(decoded.titleTextMode),
              (0...2).contains(decoded.tabCounterMode),
              (0...2).contains(decoded.stickerShape),
              [5.0, 10.0, 15.0, 30.0].contains(decoded.doubleTapSeekSec) else {
            return false
        }
        // Keep local service credentials only with the endpoints they belong to.
        decoded.aiApiKey = decoded.aiBaseURL == preferences.aiBaseURL && decoded.aiProvider == preferences.aiProvider ? preferences.aiApiKey : ""
        let sameRelay = decoded.barkServerURL == preferences.barkServerURL && decoded.relayServerHost == preferences.relayServerHost
        decoded.barkDeviceKey = sameRelay ? preferences.barkDeviceKey : ""
        decoded.barkAESKeyHex = sameRelay ? preferences.barkAESKeyHex : ""
        preferences = decoded
        return true
    }
}

#if canImport(Combine)
extension ExteraConfigStore: ObservableObject {}
#endif
