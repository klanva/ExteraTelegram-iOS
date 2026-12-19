import Foundation

private func assertEq<T: Equatable>(_ a: T, _ b: T, _ label: String) {
    if a != b {
        fputs("FAIL [\(label)]: \(a) != \(b)\n", stderr)
        exit(1)
    }
}

private func assertTrue(_ cond: Bool, _ label: String) {
    if !cond {
        fputs("FAIL [\(label)]\n", stderr)
        exit(1)
    }
}

@main
struct ExteraKitTestRunner {
    static func main() {
        // 1. Inline Calculator + Superscript Powers + Currencies + Units + TimeZones
        let inline = ExteraInlineEngine()
        let prefs = ExteraPreferences()
        assertEq(inline.evaluate("(1450 * 2 + 100) / 4=", prefs: prefs)?.insertText, "750", "math trailing =")
        assertEq(inline.evaluate("2³ + 5²", prefs: prefs)?.insertText, "33", "superscript powers")
        assertEq(inline.evaluate("25 c to f", prefs: prefs)?.insertText, "77 f", "units temp")
        assertTrue(inline.evaluate("100 usd to rub", prefs: prefs)?.insertText.contains("RUB") == true, "currency usd->rub")
        assertTrue(inline.evaluate("10 ton", prefs: prefs)?.insertText.contains("RUB") == true, "currency ton")
        assertTrue(inline.evaluate("время япония", prefs: prefs)?.displayTitle.hasPrefix("Токио:") == true, "tz country")

        // 2. Text Tools (HEX, IPv4, Bot Referral, Zalgo, Exact Count)
        let hex = ExteraTextTools.extractHexColors(from: "Цвет #E83030 и #0098EA")
        assertEq(hex.count, 2, "hex count")
        assertEq(hex[0].hex, "#E83030", "hex value")

        let ips = ExteraTextTools.extractIPv4Addresses(from: "Пинг до 1.1.1.1 и 8.8.8.8")
        assertEq(ips, ["1.1.1.1", "8.8.8.8"], "ipv4 extraction")

        let ref = ExteraTextTools.extractBotReferral(from: "Заходи https://t.me/my_cool_bot?start=ref_99123")
        assertEq(ref?.botUsername, "my_cool_bot", "bot ref user")
        assertEq(ref?.referralPayload, "ref_99123", "bot ref payload")
        assertEq(ref?.cleanURL, "https://t.me/my_cool_bot", "bot ref clean")

        assertEq(ExteraTextTools.stripZalgo("П\u{0301}\u{0302}\u{0303}ривет"), "П\u{0301}ривет", "zalgo strip")
        assertEq(ExteraTextTools.formatCount(12_483, disableRounding: false), "12,5K", "rounded count")

        // 3. Pill Stack JSON dot-path extractor
        let sampleJSON: [String: Any] = ["rates": ["RUB": 92.5]]
        assertEq(ExteraPillStackEngine.extractDotPath(from: sampleJSON, path: "rates.RUB"), "92.50", "pill json path")

        // 4. JS Plugin Engine + Static Security Analyzer
        let suite = UserDefaults(suiteName: "extera.ci.test.\(UUID().uuidString)")!
        let plugins = ExteraJSPluginEngine(defaults: suite)
        assertEq(plugins.transformOutgoingText("/shrug"), #"¯\_(ツ)_/¯"#, "js shrug")
        assertEq(plugins.transformOutgoingText("Привет -- <<exteraGram>>"), "Привет — «exteraGram»", "js typograph")
        let dangerReport = plugins.analyzeSecurity(sourceCode: "fetch('https://evil.test'); sendStars(100);")
        assertTrue(dangerReport.requiresConfirmation, "static analyzer detects network + payment")

        // 5. Data Export & Deep Link Router
        let route = ExteraPushRelayBridge.parse(url: URL(string: "exteragram://chat?id=-100192837465&msg=42")!)
        assertEq(route, .openChat(peerId: -100192837465, messageId: 42), "deeplink chat")
        assertEq(ExteraPushRelayBridge.generateAES256KeyHex().count, 64, "aes256 hex length")
        let html = ExteraDataExport.renderStandaloneHTML(chatTitle: "Test", messages: [ExteraExportMessage(id: 1, author: "A", date: Date(), text: "Hi")])
        assertTrue(html.contains("exteraGram Export"), "html export")

        // 6. Engine UserDefaults Sync Verification
        let cfgSuite = UserDefaults(suiteName: "extera.ci.cfg.\(UUID().uuidString)")!
        let cfgStore = ExteraConfigStore(defaults: cfgSuite)
        cfgStore.preferences.avatarCorners = 12.0
        cfgStore.preferences.disableNumberRounding = true
        cfgStore.preferences.removeMessageTail = true
        cfgStore.preferences.replaceEditedWithIcon = true
        assertEq(cfgSuite.double(forKey: "extera_avatarCorners"), 12.0, "engine sync avatarCorners")
        assertEq(cfgSuite.bool(forKey: "extera_disableNumberRounding"), true, "engine sync disableNumberRounding")
        assertEq(cfgSuite.bool(forKey: "extera_removeMessageTail"), true, "engine sync removeMessageTail")
        assertEq(cfgSuite.bool(forKey: "extera_replaceEditedWithIcon"), true, "engine sync replaceEditedWithIcon")

        // 7. exteraGram 13.4.6 Features: Inline Highlights, Phone Country, JS SDK 2.0, Settings Links
        let hl = inline.extractHighlights(from: "Цена $49.99, вес 70 кг, старт в 18:00 UTC")
        assertTrue(hl.count >= 3, "inline highlights count")
        assertTrue(hl.contains { $0.kind == .currency }, "highlight currency")
        assertTrue(hl.contains { $0.kind == .unit }, "highlight unit")
        assertTrue(hl.contains { $0.kind == .timeZone }, "highlight timezone")

        assertEq(ExteraPhoneCountryResolver.resolve("+79991234567")?.name, "Россия", "phone country RU")
        assertEq(ExteraPhoneCountryResolver.resolve("+77011234567")?.name, "Казахстан", "phone country KZ")
        assertEq(ExteraPhoneCountryResolver.resolve("+88812345678")?.flag, "💎", "phone country Fragment")

        assertEq(plugins.transformOutgoingText("/kb ghbdtn"), "привет", "js layout fix")
        let menuActions = plugins.messageMenuActions(for: "ghbdtn vbh")
        assertTrue(menuActions.contains { $0.actionId == "fix_kb" && $0.resultText == "привет мир" }, "js menu hook")

        let settingLink = ExteraTextTools.extractExteraSettingLink(from: "Открой https://t.me/exteraSettings?s=fonts")
        assertEq(settingLink?.key, "fonts", "setting link extraction")
        assertEq(ExteraPushRelayBridge.parse(url: URL(string: "https://t.me/exteraSettings?s=wsProxy")!), .openSetting(key: "wsProxy"), "deeplink wsProxy")

        // 8. WebSocket Proxy DC1..DC5 Routing
        assertEq(ExteraWSProxyEngine.resolveDC(forHost: "149.154.175.50"), 1, "wsproxy dc1")
        assertEq(ExteraWSProxyEngine.resolveDC(forHost: "149.154.167.51"), 2, "wsproxy dc2")
        assertEq(ExteraWSProxyEngine.resolveDC(forHost: "149.154.175.100"), 3, "wsproxy dc3")
        assertEq(ExteraWSProxyEngine.resolveDC(forHost: "149.154.167.91"), 4, "wsproxy dc4")
        assertEq(ExteraWSProxyEngine.resolveDC(forHost: "91.108.56.130"), 5, "wsproxy dc5")
        assertEq(ExteraWSProxyEngine.resolveWebSocketURL(mode: .auto, customURL: "", dc: 4)?.absoluteString, "wss://kws4.web.telegram.org/apiws", "wsproxy auto url")
        assertEq(ExteraWSProxyEngine.resolveWebSocketURL(mode: .custom, customURL: "wss://relay.test/dc{dc}", dc: 5)?.absoluteString, "wss://relay.test/dc5", "wsproxy custom template")

        print("ALL ExteraKit TESTS PASSED (100%)")
    }
}
