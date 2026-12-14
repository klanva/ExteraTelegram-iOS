import Foundation

func runPortableTests() {
    let prefs = ExteraPreferences()
    func completion(_ input: String, _ replacement: String = " ", _ settings: ExteraPreferences = ExteraPreferences()) -> String? {
        return ExteraInlineEngine.spaceCompletion(in: input as NSString, range: NSRange(location: input.utf16.count, length: 0), replacement: replacement, prefs: settings)
    }
    precondition(completion("👋\n2³ + 5=") == " 13")
    precondition(completion("2^3^2=") == " 512")
    precondition(completion("-2²=") == " -4")
    precondition(completion("2^-3=") == " 0,125")
    precondition(completion("1/100000=") == " 0,00001")
    precondition(completion("1 г в кг=") == " 0,001 kg")
    precondition(completion("время япония=")?.contains("Токио") == true)
    precondition(completion("100 usd=")?.contains("офлайн-курс") == true)
    precondition(completion("1/0=") == nil)
    precondition(completion("2+2=", "\n") == nil)
    precondition(completion("2+2=", "  ") == nil)
    precondition(completion("2+2") == nil)
    precondition(completion("цена 2+2=") == nil)
    precondition(completion(String(repeating: "-", count: 300) + "5=") == nil)
    precondition(ExteraInlineEngine.spaceCompletion(in: "2+2=х", range: NSRange(location: 4, length: 0), replacement: " ", prefs: prefs) == nil)
    var disabled = prefs
    disabled.inlineMathEnabled = false
    precondition(completion("1+2=", " ", disabled) == nil)

    let key = "extera.portable.\(UUID().uuidString)"
    let suite = UserDefaults(suiteName: key)!
    defer { suite.removePersistentDomain(forName: key) }
    let store = ExteraConfigStore(defaults: suite)
    store.preferences.avatarCorners = 12
    let legacy = store.exportJSON()!
    precondition(!legacy.contains("senderAvatars"))
    store.preferences.showSenderAvatars = false
    precondition(!suite.bool(forKey: "extera_showSenderAvatars"))
    precondition(!ExteraConfigStore(defaults: suite).preferences.showSenderAvatars)
    precondition(store.importJSON(legacy))
    precondition(store.preferences.showSenderAvatars && store.preferences.avatarCorners == 12)
    store.preferences.aiApiKey = "local-test-value"
    store.preferences.barkDeviceKey = "local-test-value"
    store.preferences.barkAESKeyHex = "local-test-value"
    let backup = store.exportJSON()!
    precondition(!backup.contains("local-test-value"))
    precondition(store.importJSON(backup) && store.preferences.aiApiKey == "local-test-value")
    precondition(!store.importJSON("{}"))
    precondition(!store.importJSON(backup.replacingOccurrences(of: "\"avatarCorners\" : 12", with: "\"avatarCorners\" : 99")))
    precondition(store.preferences.avatarCorners == 12)
    let news = ExteraFeedCategory(name: "Новости", channels: [11, 12])
    ExteraFeedCategory.save([news], for: 1, defaults: suite)
    precondition(ExteraFeedCategory.load(for: 2, defaults: suite).isEmpty)
    precondition(ExteraFeedCategory.load(for: 1, defaults: suite) == [news])
    precondition(news.matches(11, unread: false, unreadOnly: false))
    precondition(!news.matches(11, unread: false, unreadOnly: true))
    precondition(!news.matches(13, unread: true, unreadOnly: true))
    let mapping = SGTranslationRanges(source: "👋 hello @friend", translated: "👋 привет @friend")
    precondition(mapping.resolve(9..<16, allowFullText: false) == 10..<17)
    precondition(mapping.resolve(0..<16, allowFullText: true) == 0..<17)
    precondition(mapping.resolve(0..<16, allowFullText: false) == nil)
    precondition(mapping.resolve(1..<3, allowFullText: true) == nil)
    precondition(mapping.resolve(0..<100, allowFullText: true) == nil)
    precondition(SGTranslationRanges(source: "x", translated: "x x").resolve(0..<1, allowFullText: false) == nil)
    precondition(SGTranslationRanges(source: "x", translated: "extra").resolve(0..<1, allowFullText: false) == nil)
    let history = (0..<215).map { ExteraAIMessage(role: "user", text: "test-\($0)", date: Date(timeIntervalSince1970: Double($0))) }
    suite.set(try! JSONEncoder().encode(history), forKey: "exteragram.ai.history.v1")
    let ai = ExteraAIEngine(defaults: suite)
    precondition(ai.history.count == 15 && ai.hasOlderHistory)
    ai.loadOlderHistory()
    precondition(ai.history.count == 115)
    ai.loadOlderHistory()
    precondition(ai.history == history && !ai.hasOlderHistory)
    ai.releaseOlderHistory()
    precondition(ai.history.count == 15 && ai.hasOlderHistory)
    let restored = ExteraAIEngine(defaults: suite)
    restored.loadOlderHistory()
    restored.loadOlderHistory()
    precondition(restored.history == history)
    restored.clearHistory()
    let cleared = ExteraAIEngine(defaults: suite)
    precondition(cleared.history.isEmpty && !cleared.hasOlderHistory)
    print("Portable exteraGram checks passed")
}

#if EXTERA_PORTABLE
@main
struct PortableTestRunner {
    static func main() { runPortableTests() }
}
#endif
