import Foundation
import JavaScriptCore
#if canImport(UIKit)
import UIKit
#endif

public enum ExteraPluginRiskLevel: String, Codable, Equatable {
    case safe
    case moderate
    case reviewRequired

    public var title: String {
        switch self {
        case .safe: return "Безопасен"
        case .moderate: return "Умеренный риск"
        case .reviewRequired: return "Требует проверки"
        }
    }
}

public struct ExteraPluginSecurityReport: Equatable {
    public let analyzerVersion: String
    public let riskLevel: ExteraPluginRiskLevel
    public let capabilities: [String]
    public let warnings: [String]
    public var requiresConfirmation: Bool { !warnings.isEmpty }
}

public struct ExteraPluginSettingItem: Identifiable, Equatable {
    public var id: String { key }
    public let key: String
    public let kind: String // header | toggle | input | selector
    public let title: String
    public let subtitle: String?
    public let defaultValue: String
    public let options: [String]

    public init(
        key: String,
        kind: String,
        title: String,
        subtitle: String? = nil,
        defaultValue: String = "",
        options: [String] = []
    ) {
        self.key = key
        self.kind = kind
        self.title = title
        self.subtitle = subtitle
        self.defaultValue = defaultValue
        self.options = options
    }
}

public struct ExteraPluginMenuAction: Identifiable, Equatable {
    public var id: String { "\(pluginId).\(actionId)" }
    public let pluginId: String
    public let pluginName: String
    public let actionId: String
    public let title: String
    public let icon: String
    public let resultText: String?
}

public struct ExteraJSPlugin: Identifiable, Codable, Equatable {
    public var id: String
    public var name: String
    public var description: String
    public var author: String
    public var version: String
    public var icon: String
    public var viewsCount: Int
    public var sourceCode: String
    public var isBuiltIn: Bool
    public var isInstalled: Bool
    public var isEnabled: Bool

    public init(
        id: String,
        name: String,
        description: String,
        author: String,
        version: String,
        icon: String = "🧩",
        viewsCount: Int = 0,
        sourceCode: String,
        isBuiltIn: Bool,
        isInstalled: Bool,
        isEnabled: Bool
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.author = author
        self.version = version
        self.icon = icon
        self.viewsCount = viewsCount
        self.sourceCode = sourceCode
        self.isBuiltIn = isBuiltIn
        self.isInstalled = isInstalled
        self.isEnabled = isEnabled
    }

    enum CodingKeys: String, CodingKey {
        case id, name, description, author, version, icon, viewsCount, sourceCode, isBuiltIn, isInstalled, isEnabled
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.name = try c.decode(String.self, forKey: .name)
        self.description = try c.decode(String.self, forKey: .description)
        self.author = try c.decode(String.self, forKey: .author)
        self.version = try c.decode(String.self, forKey: .version)
        self.icon = (try? c.decode(String.self, forKey: .icon)) ?? "🧩"
        self.viewsCount = (try? c.decode(Int.self, forKey: .viewsCount)) ?? 0
        self.sourceCode = try c.decode(String.self, forKey: .sourceCode)
        self.isBuiltIn = try c.decode(Bool.self, forKey: .isBuiltIn)
        self.isInstalled = try c.decode(Bool.self, forKey: .isInstalled)
        self.isEnabled = try c.decode(Bool.self, forKey: .isEnabled)
    }
}

public struct ExteraPluginLog: Identifiable, Equatable {
    public let id = UUID()
    public let pluginId: String
    public let message: String
    public let isError: Bool
    public let date = Date()
}

public struct ExteraPluginCrashReport: Codable, Equatable {
    public let pluginId: String
    public let pluginName: String
    public let reason: String
    public let timestamp: Date
}

/// Independent Static Security Analyzer (exteraGram 13.4.6 — updated independently from JS SDK).
public enum ExteraPluginAnalyzer {
    public static let version = "1.4.6"
    public static let jsSDKVersion = "2.0.0"

    public static func analyze(sourceCode: String) -> ExteraPluginSecurityReport {
        var caps: [String] = []
        var warns: [String] = []

        if sourceCode.contains("onSendMessage") {
            caps.append("Перехват исходящих сообщений (onSendMessage)")
        }
        if sourceCode.contains("onReceiveMessage") {
            caps.append("Чтение входящих сообщений (onReceiveMessage)")
        }
        if sourceCode.contains("onMessageMenu") {
            caps.append("Действия в меню сообщения (onMessageMenu)")
        }
        if sourceCode.contains("createSettings") {
            caps.append("Собственный экран настроек (createSettings)")
        }
        if sourceCode.contains("extera.storage") || sourceCode.contains("getSetting") {
            caps.append("Локальное хранилище настроек плагина")
        }
        if sourceCode.contains("extera.copy") {
            caps.append("Запись текста в буфер обмена (extera.copy)")
        }

        let lower = sourceCode.lowercased()
        if lower.contains("extera.httpget") || lower.contains("fetch(") || lower.contains("xmlhttprequest")
            || lower.contains("http://") || lower.contains("https://") {
            warns.append("Содержит сетевые вызовы или внешние URL — проверьте источник")
        }
        if lower.contains("eval(") || lower.contains("new function") || (lower.contains("atob(") && lower.contains("fromcharcode")) {
            warns.append("Динамическое выполнение кода (eval / обфускация)")
        }
        if lower.contains("sendstars") || lower.contains("gift") || lower.contains("transfer") || lower.contains("payment") {
            warns.append("Потенциально опасные финансовые / подарочные операции")
        }

        if caps.isEmpty {
            caps.append("Вспомогательный JS-скрипт без перехватчиков")
        }

        let risk: ExteraPluginRiskLevel
        if warns.count >= 2 || warns.contains(where: { $0.contains("опасные") || $0.contains("eval") }) {
            risk = .reviewRequired
        } else if !warns.isEmpty {
            risk = .moderate
        } else {
            risk = .safe
        }

        return ExteraPluginSecurityReport(
            analyzerVersion: version,
            riskLevel: risk,
            capabilities: caps,
            warnings: warns
        )
    }
}

/// Native iOS JavaScriptCore Plugin Engine (exteraGram 13.4.6 JS Edition):
/// - Watchdog & Safe Mode with exact culprit detection (plugin list stays accessible in Safe Mode!)
/// - Full `extera` JS SDK v2.0 (storage, settings, selector menus, message menu hooks, httpGet, copy)
/// - Independent Static Security Analyzer v1.4.6
/// - Custom emoji `__icon__`, catalog view counts, and repo channel integration
public final class ExteraJSPluginEngine: ObservableObject {
    public static let shared = ExteraJSPluginEngine()
    public static let repoChannelURL = "https://t.me/exteraPlugins"

    private let defaults: UserDefaults
    private let customStorageKey = "exteragram.native.jsplugins.v2"
    private let legacyStorageKey = "exteragram.native.jsplugins.v1"
    private let settingPrefix = "exteragram.native.plugin.opt."
    private let kvPrefix = "exteragram.native.plugin.kv."
    private let watchdogActiveIdKey = "exteragram.native.plugin.watchdog.activeId"
    private let watchdogActiveNameKey = "exteragram.native.plugin.watchdog.activeName"
    private let crashReportKey = "exteragram.native.plugin.lastCrash.v1"

    private var errorStreaks: [String: Int] = [:]

    @Published public private(set) var plugins: [ExteraJSPlugin] = []
    @Published public private(set) var logs: [ExteraPluginLog] = []
    @Published public private(set) var lastCrashReport: ExteraPluginCrashReport?

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        checkPreviousCrashWatchdog()
        reload()
    }

    private func checkPreviousCrashWatchdog() {
        if let data = defaults.data(forKey: crashReportKey),
           let decoded = try? JSONDecoder().decode(ExteraPluginCrashReport.self, from: data) {
            self.lastCrashReport = decoded
        }
        if let stuckId = defaults.string(forKey: watchdogActiveIdKey), !stuckId.isEmpty {
            let stuckName = defaults.string(forKey: watchdogActiveNameKey) ?? stuckId
            let report = ExteraPluginCrashReport(
                pluginId: stuckId,
                pluginName: stuckName,
                reason: "Аварийное завершение во время выполнения плагина",
                timestamp: Date()
            )
            recordCrash(report, engageSafeMode: true)
            defaults.removeObject(forKey: watchdogActiveIdKey)
            defaults.removeObject(forKey: watchdogActiveNameKey)
        }
    }

    private func recordCrash(_ report: ExteraPluginCrashReport, engageSafeMode: Bool) {
        self.lastCrashReport = report
        if let data = try? JSONEncoder().encode(report) {
            defaults.set(data, forKey: crashReportKey)
        }
        if engageSafeMode {
            ExteraConfigStore.shared.preferences.pluginsSafeMode = true
        }
        appendLog(pluginId: report.pluginId, message: "Безопасный режим: виновник «\(report.pluginName)» — \(report.reason)", isError: true)
    }

    public func disableCulpritAndExitSafeMode() {
        if let culprit = lastCrashReport {
            setEnabled(id: culprit.pluginId, enabled: false)
            appendLog(pluginId: culprit.pluginId, message: "Плагин «\(culprit.pluginName)» отключён; выход из безопасного режима")
        }
        lastCrashReport = nil
        defaults.removeObject(forKey: crashReportKey)
        ExteraConfigStore.shared.preferences.pluginsSafeMode = false
        errorStreaks.removeAll()
    }

    public func clearCrashBanner() {
        lastCrashReport = nil
        defaults.removeObject(forKey: crashReportKey)
    }

    public func reload() {
        var list = Self.builtInPlugins
        let enabledSet = Set(ExteraConfigStore.shared.preferences.enabledPluginIds)
        let rawData = defaults.data(forKey: customStorageKey) ?? defaults.data(forKey: legacyStorageKey)
        if let data = rawData,
           let custom = try? JSONDecoder().decode([ExteraJSPlugin].self, from: data) {
            for item in custom {
                if let idx = list.firstIndex(where: { $0.id == item.id }) {
                    list[idx] = item
                } else {
                    list.append(item)
                }
            }
        }
        for idx in list.indices where list[idx].isBuiltIn {
            list[idx].isEnabled = list[idx].isInstalled && enabledSet.contains(list[idx].id)
        }
        self.plugins = list
    }

    public func analyzeSecurity(sourceCode: String) -> ExteraPluginSecurityReport {
        return ExteraPluginAnalyzer.analyze(sourceCode: sourceCode)
    }

    public func installCustom(sourceCode: String) -> Result<ExteraJSPlugin, Error> {
        let meta = parseMeta(sourceCode)
        let id = meta["__id__"] ?? "custom.\(UUID().uuidString.prefix(8).lowercased())"
        let name = meta["__name__"] ?? "Свой JS-плагин"
        let desc = meta["__description__"] ?? "Пользовательский плагин exteraGram"
        let author = meta["__author__"] ?? "@user"
        let version = meta["__version__"] ?? "1.0"
        let icon = meta["__icon__"] ?? "🧩"

        guard let ctx = makeContext(pluginId: id, pluginName: name, allowNetwork: false) else {
            return .failure(NSError(domain: "ExteraPlugins", code: 1, userInfo: [NSLocalizedDescriptionKey: "JSContext недоступен"]))
        }
        var syntaxErr: String?
        ctx.exceptionHandler = { _, exc in syntaxErr = exc?.toString() }
        ctx.evaluateScript(sourceCode)
        if let syntaxErr {
            appendLog(pluginId: id, message: "Ошибка синтаксиса: \(syntaxErr)", isError: true)
            return .failure(NSError(domain: "ExteraPlugins", code: 2, userInfo: [NSLocalizedDescriptionKey: syntaxErr]))
        }

        let plugin = ExteraJSPlugin(
            id: id,
            name: name,
            description: desc,
            author: author,
            version: version,
            icon: icon,
            viewsCount: 1,
            sourceCode: sourceCode,
            isBuiltIn: false,
            isInstalled: true,
            isEnabled: true
        )
        if let idx = plugins.firstIndex(where: { $0.id == id }) {
            plugins[idx] = plugin
        } else {
            plugins.append(plugin)
        }
        persistCustom()
        syncEnabledIds()
        appendLog(pluginId: id, message: "Установлен \(icon) «\(name)» v\(version)")
        return .success(plugin)
    }

    public func removeCustom(id: String) {
        guard let idx = plugins.firstIndex(where: { $0.id == id && !$0.isBuiltIn }) else { return }
        let removed = plugins.remove(at: idx)
        persistCustom()
        syncEnabledIds()
        appendLog(pluginId: id, message: "Удалён «\(removed.name)»")
    }

    public func setEnabled(id: String, enabled: Bool) {
        guard let idx = plugins.firstIndex(where: { $0.id == id }) else { return }
        plugins[idx].isEnabled = enabled
        if !plugins[idx].isBuiltIn { persistCustom() }
        syncEnabledIds()
    }

    public func installBuiltIn(id: String) {
        guard let idx = plugins.firstIndex(where: { $0.id == id }) else { return }
        plugins[idx].isInstalled = true
        plugins[idx].isEnabled = true
        syncEnabledIds()
        appendLog(pluginId: id, message: "Активирован \(plugins[idx].icon) «\(plugins[idx].name)»")
    }

    public func settingValue(pluginId: String, key: String, fallback: String) -> String {
        defaults.string(forKey: "\(settingPrefix)\(pluginId).\(key)") ?? fallback
    }

    public func setSettingValue(pluginId: String, key: String, value: String) {
        defaults.set(value, forKey: "\(settingPrefix)\(pluginId).\(key)")
        objectWillChange.send()
    }

    public func settingsSchema(for plugin: ExteraJSPlugin) -> [ExteraPluginSettingItem] {
        guard let ctx = makeContext(pluginId: plugin.id, pluginName: plugin.name, allowNetwork: false) else { return [] }
        ctx.evaluateScript(plugin.sourceCode)
        guard let fn = ctx.objectForKeyedSubscript("createSettings"), !fn.isUndefined,
              let arr = fn.call(withArguments: [])?.toArray() as? [[String: Any]] else {
            return []
        }
        return arr.compactMap { d in
            guard let key = d["key"] as? String,
                  let kind = d["kind"] as? String,
                  let title = d["title"] as? String else { return nil }
            let opts = (d["options"] as? [String]) ?? []
            return ExteraPluginSettingItem(
                key: key,
                kind: kind,
                title: title,
                subtitle: d["subtitle"] as? String,
                defaultValue: d["default"] as? String ?? (opts.first ?? ""),
                options: opts
            )
        }
    }

    /// Executes `onSendMessage(text)` across all enabled JS plugins with watchdog protection.
    public func transformOutgoingText(_ text: String) -> String {
        let prefs = ExteraConfigStore.shared.preferences
        var current = prefs.filterZalgoEnabled ? ExteraTextTools.stripZalgo(text) : text
        guard prefs.pluginsEnabled && !prefs.pluginsSafeMode else { return current }

        for plugin in plugins where plugin.isInstalled && plugin.isEnabled {
            beginWatchdog(plugin)
            defer { endWatchdog() }

            guard let ctx = makeContext(pluginId: plugin.id, pluginName: plugin.name, allowNetwork: true) else { continue }
            var hadError: String?
            let prevHandler = ctx.exceptionHandler
            ctx.exceptionHandler = { c, exc in
                hadError = exc?.toString() ?? "JS error"
                prevHandler?(c, exc)
            }
            ctx.evaluateScript(plugin.sourceCode)
            if let err = hadError {
                handlePluginRuntimeError(plugin: plugin, message: err)
                continue
            }
            guard let hook = ctx.objectForKeyedSubscript("onSendMessage"), !hook.isUndefined,
                  let out = hook.call(withArguments: [current]) else {
                continue
            }
            if let err = hadError {
                handlePluginRuntimeError(plugin: plugin, message: err)
                continue
            }
            if out.isString, let updated = out.toString(), updated != current {
                appendLog(pluginId: plugin.id, message: "Преобразован текст")
                current = updated
            }
        }
        return current
    }

    /// Collects custom context-menu actions contributed by JS plugins implementing `onMessageMenu(text)`.
    public func messageMenuActions(for text: String) -> [ExteraPluginMenuAction] {
        let prefs = ExteraConfigStore.shared.preferences
        guard prefs.pluginsEnabled && !prefs.pluginsSafeMode, !text.isEmpty else { return [] }
        var actions: [ExteraPluginMenuAction] = []

        for plugin in plugins where plugin.isInstalled && plugin.isEnabled {
            beginWatchdog(plugin)
            defer { endWatchdog() }
            guard let ctx = makeContext(pluginId: plugin.id, pluginName: plugin.name, allowNetwork: false) else { continue }
            ctx.evaluateScript(plugin.sourceCode)
            guard let hook = ctx.objectForKeyedSubscript("onMessageMenu"), !hook.isUndefined,
                  let arr = hook.call(withArguments: [text])?.toArray() as? [[String: Any]] else {
                continue
            }
            for item in arr {
                guard let actionId = item["id"] as? String,
                      let title = item["title"] as? String else { continue }
                actions.append(
                    ExteraPluginMenuAction(
                        pluginId: plugin.id,
                        pluginName: plugin.name,
                        actionId: actionId,
                        title: title,
                        icon: (item["icon"] as? String) ?? "sparkles",
                        resultText: item["result"] as? String
                    )
                )
            }
        }
        return actions
    }

    private func beginWatchdog(_ plugin: ExteraJSPlugin) {
        defaults.set(plugin.id, forKey: watchdogActiveIdKey)
        defaults.set(plugin.name, forKey: watchdogActiveNameKey)
    }

    private func endWatchdog() {
        defaults.removeObject(forKey: watchdogActiveIdKey)
        defaults.removeObject(forKey: watchdogActiveNameKey)
    }

    private func handlePluginRuntimeError(plugin: ExteraJSPlugin, message: String) {
        let streak = (errorStreaks[plugin.id] ?? 0) + 1
        errorStreaks[plugin.id] = streak
        if streak >= 3 {
            let report = ExteraPluginCrashReport(
                pluginId: plugin.id,
                pluginName: plugin.name,
                reason: "3 ошибки подряд: \(message)",
                timestamp: Date()
            )
            recordCrash(report, engageSafeMode: true)
        }
    }

    private func makeContext(pluginId: String, pluginName: String, allowNetwork: Bool) -> JSContext? {
        guard let ctx = JSContext() else { return nil }
        ctx.exceptionHandler = { [weak self] _, exc in
            self?.appendLog(pluginId: pluginId, message: "\(pluginName): \(exc?.toString() ?? "JS error")", isError: true)
        }

        let getSetting: @convention(block) (String, String) -> String = { [weak self] k, fb in
            self?.settingValue(pluginId: pluginId, key: k, fallback: fb) ?? fb
        }
        ctx.setObject(getSetting, forKeyedSubscript: "getSetting" as NSString)

        let storageGet: @convention(block) (String, String) -> String = { [weak self] k, fb in
            self?.defaults.string(forKey: "\(self?.kvPrefix ?? "")\(pluginId).\(k)") ?? fb
        }
        let storageSet: @convention(block) (String, String) -> Void = { [weak self] k, v in
            guard let self else { return }
            self.defaults.set(v, forKey: "\(self.kvPrefix)\(pluginId).\(k)")
        }
        let logFn: @convention(block) (String) -> Void = { [weak self] msg in
            self?.appendLog(pluginId: pluginId, message: msg)
        }
        let copyFn: @convention(block) (String) -> Void = { text in
#if canImport(UIKit)
            DispatchQueue.main.async {
                UIPasteboard.general.string = text
            }
#else
            _ = text
#endif
        }
        let httpGetFn: @convention(block) (String) -> String = { rawURL in
            guard allowNetwork,
                  let url = URL(string: rawURL),
                  let scheme = url.scheme?.lowercased(),
                  scheme == "https" else {
                return ""
            }
            var req = URLRequest(url: url)
            req.timeoutInterval = 5
            let sem = DispatchSemaphore(value: 0)
            var result = ""
            URLSession.shared.dataTask(with: req) { data, _, _ in
                if let data, let s = String(data: data, encoding: .utf8) {
                    result = s
                }
                sem.signal()
            }.resume()
            _ = sem.wait(timeout: .now() + 5.5)
            return result
        }

        let storageObj: [String: Any] = [
            "get": storageGet,
            "set": storageSet
        ]
        let exteraObj: [String: Any] = [
            "sdkVersion": ExteraPluginAnalyzer.jsSDKVersion,
            "analyzerVersion": ExteraPluginAnalyzer.version,
            "appVersion": "13.4.6-ios",
            "getSetting": getSetting,
            "storage": storageObj,
            "log": logFn,
            "copy": copyFn,
            "httpGet": httpGetFn
        ]
        ctx.setObject(exteraObj, forKeyedSubscript: "extera" as NSString)
        return ctx
    }

    private func parseMeta(_ src: String) -> [String: String] {
        var out: [String: String] = [:]
        guard let rx = try? NSRegularExpression(pattern: #"(__[a-z_]+__)\s*=\s*["']([^"']+)["']"#) else { return out }
        for m in rx.matches(in: src, range: NSRange(src.startIndex..<src.endIndex, in: src)) {
            if let kr = Range(m.range(at: 1), in: src), let vr = Range(m.range(at: 2), in: src) {
                out[String(src[kr])] = String(src[vr])
            }
        }
        return out
    }

    private func persistCustom() {
        let custom = plugins.filter { !$0.isBuiltIn }
        if let data = try? JSONEncoder().encode(custom) {
            defaults.set(data, forKey: customStorageKey)
        }
    }

    private func syncEnabledIds() {
        ExteraConfigStore.shared.preferences.enabledPluginIds = plugins.filter(\.isEnabled).map(\.id)
    }

    private func appendLog(pluginId: String, message: String, isError: Bool = false) {
        logs.insert(ExteraPluginLog(pluginId: pluginId, message: message, isError: isError), at: 0)
        if logs.count > 80 { logs.removeLast(logs.count - 80) }
    }

    public static let builtInPlugins: [ExteraJSPlugin] = [
        ExteraJSPlugin(
            id: "extera.text_tools",
            name: "Текст-мастер",
            description: "Команды /shrug, /tableflip, /mock, /upper и /code прямо в поле ввода Telegram.",
            author: "@exteraIOS",
            version: "2.0.0",
            icon: "✍️",
            viewsCount: 48200,
            sourceCode: """
            const __id__ = "extera.text_tools";
            const __name__ = "Текст-мастер";
            const __icon__ = "✍️";
            function createSettings() {
              return [
                { key: "enable_shrug", kind: "toggle", title: "Команда /shrug", subtitle: "Вставляет ¯\\\\_(ツ)_/¯", default: "true" },
                { key: "enable_mock", kind: "toggle", title: "Команда /mock", subtitle: "Чередует регистр букв", default: "true" }
              ];
            }
            function onSendMessage(text) {
              var t = text.trim();
              if (t === "/shrug" && getSetting("enable_shrug", "true") === "true") return "¯\\\\_(ツ)_/¯";
              if (t === "/tableflip") return "(╯°□°)╯︵ ┻━┻";
              if (text.startsWith("/mock ") && getSetting("enable_mock", "true") === "true") {
                var b = text.slice(6), out = "";
                for (var i = 0; i < b.length; i++) out += (i % 2 === 0) ? b[i].toLowerCase() : b[i].toUpperCase();
                return out;
              }
              if (text.startsWith("/upper ")) return text.slice(7).toUpperCase();
              if (text.startsWith("/code ")) return "```\\n" + text.slice(6) + "\\n```";
              return text;
            }
            """,
            isBuiltIn: true,
            isInstalled: true,
            isEnabled: true
        ),
        ExteraJSPlugin(
            id: "extera.typograph",
            name: "Автотипографика",
            description: "Заменяет -- на длинное тире и <<кавычки>> на аккуратные «ёлочки».",
            author: "@exteraIOS",
            version: "1.5.0",
            icon: "📝",
            viewsCount: 31400,
            sourceCode: """
            const __id__ = "extera.typograph";
            const __name__ = "Автотипографика";
            const __icon__ = "📝";
            function createSettings() {
              return [
                { key: "dash", kind: "toggle", title: "Заменять -- на —", default: "true" },
                { key: "quotes", kind: "toggle", title: "Заменять <<>> на «ёлочки»", default: "true" },
                { key: "style", kind: "selector", title: "Стиль кавычек", options: ["«ёлочки»", "„лапки“", "“прямые”"], default: "«ёлочки»" }
              ];
            }
            function onSendMessage(text) {
              var out = text;
              if (getSetting("dash", "true") === "true") out = out.replace(/\\s--\\s/g, " — ");
              if (getSetting("quotes", "true") === "true") {
                var st = getSetting("style", "«ёлочки»");
                var lq = st === "„лапки“" ? "„" : (st === "“прямые”" ? "“" : "«");
                var rq = st === "„лапки“" ? "“" : (st === "“прямые”" ? "”" : "»");
                out = out.replace(/<</g, lq).replace(/>>/g, rq);
              }
              return out;
            }
            """,
            isBuiltIn: true,
            isInstalled: true,
            isEnabled: true
        ),
        ExteraJSPlugin(
            id: "extera.quick_replies",
            name: "Быстрые шаблоны",
            description: "Настраиваемые команды /afk, /busy и /ping для мгновенного ответа.",
            author: "@exteraIOS",
            version: "1.2.0",
            icon: "⚡️",
            viewsCount: 27900,
            sourceCode: """
            const __id__ = "extera.quick_replies";
            const __name__ = "Быстрые шаблоны";
            const __icon__ = "⚡️";
            function createSettings() {
              return [
                { key: "afk", kind: "input", title: "Ответ на /afk", default: "Отошёл ненадолго, отвечу позже." },
                { key: "busy", kind: "input", title: "Ответ на /busy", default: "Сейчас занят, напишу как освобожусь." }
              ];
            }
            function onSendMessage(text) {
              var t = text.trim();
              if (t === "/afk") return getSetting("afk", "Отошёл ненадолго, отвечу позже.");
              if (t === "/busy") return getSetting("busy", "Сейчас занят, напишу как освобожусь.");
              if (t === "/ping") return "pong · exteraGram 13.4.6 iOS";
              return text;
            }
            """,
            isBuiltIn: true,
            isInstalled: true,
            isEnabled: true
        ),
        ExteraJSPlugin(
            id: "extera.layout_fix",
            name: "Исправление раскладки",
            description: "Команда /kb чинит текст вроде «ghbdtn» → «привет» и добавляет действие в меню сообщения.",
            author: "@exteraIOS",
            version: "1.4.6",
            icon: "⌨️",
            viewsCount: 54100,
            sourceCode: """
            const __id__ = "extera.layout_fix";
            const __name__ = "Исправление раскладки";
            const __icon__ = "⌨️";
            var EN = "qwertyuiop[]asdfghjkl;'zxcvbnm,.`QWERTYUIOP{}ASDFGHJKL:\\"ZXCVBNM<>~";
            var RU = "йцукенгшщзхъфывапролджэячсмитьбюёЙЦУКЕНГШЩЗХЪФЫВАПРОЛДЖЭЯЧСМИТЬБЮЁ";
            function fixLayout(s) {
              var out = "";
              for (var i = 0; i < s.length; i++) {
                var c = s[i];
                var idx = EN.indexOf(c);
                if (idx >= 0) out += RU[idx];
                else {
                  var ridx = RU.indexOf(c);
                  out += ridx >= 0 ? EN[ridx] : c;
                }
              }
              return out;
            }
            function onSendMessage(text) {
              if (text.startsWith("/kb ")) return fixLayout(text.slice(4));
              return text;
            }
            function onMessageMenu(text) {
              if (!text || text.length < 2) return [];
              return [{ id: "fix_kb", title: "Починить раскладку (JS)", icon: "keyboard", result: fixLayout(text) }];
            }
            """,
            isBuiltIn: true,
            isInstalled: true,
            isEnabled: true
        ),
        ExteraJSPlugin(
            id: "extera.clean_links",
            name: "Очистка трекинг-ссылок",
            description: "Удаляет utm_*, fbclid, yclid и si= из ссылок перед отправкой.",
            author: "@exteraIOS",
            version: "1.3.2",
            icon: "🧹",
            viewsCount: 39600,
            sourceCode: """
            const __id__ = "extera.clean_links";
            const __name__ = "Очистка трекинг-ссылок";
            const __icon__ = "🧹";
            function onSendMessage(text) {
              return text.replace(/([?&])(utm_[a-z]+|fbclid|yclid|si)=[^&\\s]+/gi, "").replace(/\\?(?=\\s|$)/g, "");
            }
            """,
            isBuiltIn: true,
            isInstalled: false,
            isEnabled: false
        ),
        ExteraJSPlugin(
            id: "extera.spoiler_cmd",
            name: "Спойлер-обёртка",
            description: "Команда /sp <текст> мгновенно прячет фразу под ||спойлер||.",
            author: "@exteraIOS",
            version: "1.1.0",
            icon: "🙈",
            viewsCount: 19300,
            sourceCode: """
            const __id__ = "extera.spoiler_cmd";
            const __name__ = "Спойлер-обёртка";
            const __icon__ = "🙈";
            function onSendMessage(text) {
              if (text.startsWith("/sp ")) return "||" + text.slice(4) + "||";
              return text;
            }
            """,
            isBuiltIn: true,
            isInstalled: false,
            isEnabled: false
        ),
        ExteraJSPlugin(
            id: "extera.word_stats",
            name: "Счётчик слов и символов",
            description: "Команда /wc <текст> и пункт в меню сообщения считают слова, знаки и время чтения.",
            author: "@exteraIOS",
            version: "1.0.4",
            icon: "📊",
            viewsCount: 14800,
            sourceCode: """
            const __id__ = "extera.word_stats";
            const __name__ = "Счётчик слов и символов";
            const __icon__ = "📊";
            function stats(s) {
              var words = s.trim() ? s.trim().split(/\\s+/).length : 0;
              var sec = Math.max(1, Math.round(words / 3.2));
              return "Слов: " + words + " · Символов: " + s.length + " · Чтение: ~" + sec + " сек";
            }
            function onSendMessage(text) {
              if (text.startsWith("/wc ")) return stats(text.slice(4));
              return text;
            }
            function onMessageMenu(text) {
              if (!text || text.length < 5) return [];
              return [{ id: "wc", title: "Статистика текста (JS)", icon: "chart.bar", result: stats(text) }];
            }
            """,
            isBuiltIn: true,
            isInstalled: false,
            isEnabled: false
        ),
        ExteraJSPlugin(
            id: "extera.quote_formatter",
            name: "Цитаты и анти-капс",
            description: "Команды /q <цитата> и /lower <ТЕКСТ> для красивого оформления постов.",
            author: "@exteraIOS",
            version: "1.0.1",
            icon: "💬",
            viewsCount: 11200,
            sourceCode: """
            const __id__ = "extera.quote_formatter";
            const __name__ = "Цитаты и анти-капс";
            const __icon__ = "💬";
            function onSendMessage(text) {
              if (text.startsWith("/q ")) return "«" + text.slice(3).trim() + "»";
              if (text.startsWith("/lower ")) {
                var s = text.slice(7).toLowerCase();
                return s.length > 0 ? s[0].toUpperCase() + s.slice(1) : s;
              }
              return text;
            }
            """,
            isBuiltIn: true,
            isInstalled: false,
            isEnabled: false
        )
    ]
}
