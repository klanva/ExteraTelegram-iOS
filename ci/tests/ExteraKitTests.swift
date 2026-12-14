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
    @MainActor static func main() async {
        runPortableTests()
        // 1. Inline Calculator + Superscript Powers + Currencies + Units + TimeZones
        let inline = ExteraInlineEngine()
        let prefs = ExteraPreferences()
        assertEq(inline.evaluate("(1450 * 2 + 100) / 4=", prefs: prefs)?.insertText, "750", "math trailing =")
        assertEq(inline.evaluate("2³ + 5²", prefs: prefs)?.insertText, "33", "superscript powers")
        assertEq(inline.evaluate("25 c to f", prefs: prefs)?.insertText, "77 f", "units temp")
        assertTrue(inline.evaluate("100 usd to rub", prefs: prefs)?.insertText.contains("RUB") == true, "currency usd->rub")
        assertTrue(inline.evaluate("10 ton", prefs: prefs)?.insertText.contains("RUB") == true, "currency ton")
        let rates = ExteraInlineEngine(ratesToRUB: ["RUB": 1, "USD": 4, "BTC": 10_000_000])
        let quote = rates.evaluate("2,5 $ в ₽=", prefs: prefs)
        assertEq(quote?.insertText, "≈ 10 RUB (офлайн-курс)", "currency marks offline rate in chat")
        assertEq(quote?.displayTitle, quote?.insertText, "currency preview matches chat")
        assertEq(rates.evaluate("1 rub to btc", prefs: prefs)?.insertText, "≈ 0,0000001 BTC (офлайн-курс)", "fractional BTC")
        let tiny = rates.evaluate("0.00001 rub to btc", prefs: prefs)?.insertText
        let tinyAmount = tiny?.split(separator: " ").dropFirst().first.flatMap { Double($0) }
        assertEq(tinyAmount, 1e-12, "sub-satoshi amount never silently becomes zero")
        assertEq(rates.evaluate("0 rub to usd", prefs: prefs)?.insertText, "≈ 0 USD (офлайн-курс)", "zero currency input")
        assertEq(rates.evaluate("2 usd to usd", prefs: prefs)?.insertText, "2 USD", "identity needs no rate label")
        var noCurrency = prefs
        noCurrency.inlineCurrencyEnabled = false
        assertTrue(rates.evaluate("5 usd", prefs: noCurrency) == nil, "currency preference off")
        assertTrue(rates.evaluate("1 eur", prefs: prefs) == nil, "missing currency rate")
        for invalidRate in [0.0, -1.0, Double.nan, Double.infinity] {
            let invalid = ExteraInlineEngine(ratesToRUB: ["RUB": 1, "USD": invalidRate])
            assertTrue(invalid.evaluate("1 usd", prefs: prefs) == nil, "reject invalid source rate")
            assertTrue(invalid.evaluate("1 rub", prefs: prefs) == nil, "reject invalid destination rate")
        }
        let huge = String(repeating: "9", count: 400)
        let zeros = String(repeating: "0", count: 400)
        assertTrue(rates.evaluate("\(huge) usd", prefs: prefs) == nil, "currency input overflow")
        assertTrue(rates.evaluate("0.\(zeros)1 rub", prefs: prefs) == nil, "currency input underflow")
        let extreme = ExteraInlineEngine(ratesToRUB: ["RUB": 1, "USD": Double.greatestFiniteMagnitude])
        assertTrue(extreme.evaluate("2 usd", prefs: prefs) == nil, "currency arithmetic overflow")
        assertTrue(extreme.evaluate("0.00000000000000000001 rub", prefs: prefs) == nil, "currency arithmetic underflow")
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
        assertEq(await plugins.transformOutgoingText("/shrug"), #"¯\_(ツ)_/¯"#, "js shrug")
        assertEq(await plugins.transformOutgoingText("Привет -- <<exteraGram>>"), "Привет — «exteraGram»", "js typograph")
        let dangerReport = plugins.analyzeSecurity(sourceCode: "fetch('https://evil.test'); sendStars(100);")
        assertTrue(dangerReport.requiresConfirmation, "static analyzer detects network + payment")

        let schema = await plugins.settingsSchema(for: plugins.plugins[0])
        assertEq(schema.count, 2, "text tools settings")
        plugins.setSettingValue(pluginId: "extera.quick_replies", key: "busy", value: "Проверка")
        assertEq(await plugins.transformOutgoingText("/busy"), "Проверка", "custom quick reply")
        plugins.installBuiltIn(id: "extera.clean_links")
        assertEq(await plugins.transformOutgoingText("https://example.org/?utm_host=test&q=ok#here"), "https://example.org/?q=ok#here", "preserve non-tracking parameters")
        plugins.installBuiltIn(id: "extera.spoiler_cmd")
        plugins.reload()
        assertEq(await plugins.transformOutgoingText("/sp text"), "||text||", "installed catalog plugin survives reload")
        let custom = #"const __id__ = "custom.demo"; function onSendMessage(x) { return x; }"#
        if case .success = await plugins.installCustom(sourceCode: custom) { fatalError("confirmation missing") }
        guard case let .success(installed) = await plugins.installCustom(sourceCode: custom, confirmed: true) else { fatalError("valid source") }
        assertTrue(!installed.isEnabled, "custom disabled until user opts in")
        if case .success = await plugins.installCustom(sourceCode: custom, confirmed: true) { fatalError("duplicate plugin") }
        if case .success = await plugins.installCustom(sourceCode: custom + " {", confirmed: true) { fatalError("malformed source") }
        if case .success = await plugins.installCustom(sourceCode: custom.replacingOccurrences(of: "custom.demo", with: "extera.text_tools"), confirmed: true) { fatalError("reserved name") }
        plugins.uninstall(id: installed.id)
        plugins.reload()
        assertTrue(!plugins.plugins.contains { $0.id == installed.id }, "uninstall persisted")
        for _ in 0..<70 { plugins.setEnabled(id: "extera.text_tools", enabled: true) }
        assertEq(plugins.logs.count, 60, "bounded log storage")
        assertTrue(!plugins.logs.contains { $0.message.contains("Проверка") }, "no message contents in log")
        plugins.clearLogs()
        assertTrue(plugins.logs.isEmpty, "clear logs")

        weak var released: ExteraJSPluginEngine?
        do {
            let temporary = ExteraJSPluginEngine(defaults: suite)
            released = temporary
            _ = await temporary.transformOutgoingText("/busy")
        }
        assertTrue(released == nil, "no retained plugin engine after evaluation")
        let safeDefaults = UserDefaults(suiteName: "extera.safe.\(UUID().uuidString)")!
        let safeStore = ExteraConfigStore(defaults: safeDefaults)
        safeStore.preferences.pluginsSafeMode = true
        let paused = ExteraJSPluginEngine(defaults: safeDefaults)
        assertEq(await paused.transformOutgoingText("/shrug"), "/shrug", "safe mode leaves drafts untouched")
        assertTrue(paused.logs.isEmpty, "no script evaluated in safe mode")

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
