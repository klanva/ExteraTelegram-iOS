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

        print("ALL ExteraKit TESTS PASSED (100%)")
    }
}
