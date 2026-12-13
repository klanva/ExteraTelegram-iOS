import Foundation
import JavaScriptCore

public struct ExteraPluginSecurityReport: Equatable {
    public let capabilities: [String]
    public let warnings: [String]
    public var requiresConfirmation: Bool { !warnings.isEmpty }
}

public struct ExteraPluginSettingItem: Identifiable, Equatable {
    public var id: String { key }
    public let key: String
    public let kind: String // header | toggle | input
    public let title: String
    public let subtitle: String?
    public let defaultValue: String
}

public struct ExteraJSPlugin: Identifiable, Codable, Equatable {
    public var id: String
    public var name: String
    public var description: String
    public var author: String
    public var version: String
    public var sourceCode: String
    public var isBuiltIn: Bool
    public var isInstalled: Bool
    public var isEnabled: Bool
}

public struct ExteraPluginLog: Identifiable, Equatable {
    public let id = UUID()
    public let pluginId: String
    public let message: String
    public let isError: Bool
    public let date = Date()
}

/// Native iOS JavaScriptCore Plugin Engine with exteraGram 13.2.2 Static Security Analyzer.
public final class ExteraJSPluginEngine: ObservableObject {
    public static let shared = ExteraJSPluginEngine()
    private let defaults: UserDefaults
    private let customStorageKey = "exteragram.native.jsplugins.v1"
    private let settingPrefix = "exteragram.native.plugin.opt."

    @Published public private(set) var plugins: [ExteraJSPlugin] = []
    @Published public private(set) var logs: [ExteraPluginLog] = []

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        reload()
    }

    public func reload() {
        var list = Self.builtInPlugins
        let enabledSet = Set(ExteraConfigStore.shared.preferences.enabledPluginIds)
        if let data = defaults.data(forKey: customStorageKey),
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

    /// Static Security Analyzer (exteraGram 13.2.2): inspects source code BEFORE installation.
    public func analyzeSecurity(sourceCode: String) -> ExteraPluginSecurityReport {
        var caps: [String] = []
        var warns: [String] = []
        if sourceCode.contains("onSendMessage") {
            caps.append("Перехват исходящих сообщений (onSendMessage)")
        }
        if sourceCode.contains("createSettings") {
            caps.append("Собственный экран настроек (createSettings)")
        }
        if sourceCode.contains("getSetting") {
            caps.append("Чтение локальных настроек плагина")
        }
        let lower = sourceCode.lowercased()
        if lower.contains("fetch(") || lower.contains("xmlhttprequest") || lower.contains("http://") || lower.contains("https://") {
            warns.append("Содержит ссылки или сетевые вызовы — проверьте источник перед установкой")
        }
        if lower.contains("eval(") || lower.contains("function(") && lower.contains("atob(") {
            warns.append("Использует динамическое выполнение кода (eval / обфускация)")
        }
        if lower.contains("sendstars") || lower.contains("gift") || lower.contains("transfer") || lower.contains("payment") {
            warns.append("Потенциально опасные финансовые / подарочные операции — требуется ручное подтверждение")
        }
        if caps.isEmpty {
            caps.append("Вспомогательный скрипт без хуков")
        }
        return ExteraPluginSecurityReport(capabilities: caps, warnings: warns)
    }

    public func installCustom(sourceCode: String) -> Result<ExteraJSPlugin, Error> {
        let meta = parseMeta(sourceCode)
        let id = meta["__id__"] ?? "custom.\(UUID().uuidString.prefix(8).lowercased())"
        let name = meta["__name__"] ?? "Свой JS-плагин"
        let desc = meta["__description__"] ?? "Пользовательский плагин exteraGram"
        let author = meta["__author__"] ?? "@user"
        let version = meta["__version__"] ?? "1.0"

        guard let ctx = JSContext() else {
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
        appendLog(pluginId: id, message: "Установлен «\(name)» v\(version)")
        return .success(plugin)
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
        appendLog(pluginId: id, message: "Активирован «\(plugins[idx].name)»")
    }

    public func settingValue(pluginId: String, key: String, fallback: String) -> String {
        defaults.string(forKey: "\(settingPrefix)\(pluginId).\(key)") ?? fallback
    }

    public func setSettingValue(pluginId: String, key: String, value: String) {
        defaults.set(value, forKey: "\(settingPrefix)\(pluginId).\(key)")
        objectWillChange.send()
    }

    public func settingsSchema(for plugin: ExteraJSPlugin) -> [ExteraPluginSettingItem] {
        guard let ctx = makeContext(pluginId: plugin.id) else { return [] }
        ctx.evaluateScript(plugin.sourceCode)
        guard let fn = ctx.objectForKeyedSubscript("createSettings"), !fn.isUndefined,
              let arr = fn.call(withArguments: [])?.toArray() as? [[String: Any]] else {
            return []
        }
        return arr.compactMap { d in
            guard let key = d["key"] as? String,
                  let kind = d["kind"] as? String,
                  let title = d["title"] as? String else { return nil }
            return ExteraPluginSettingItem(
                key: key,
                kind: kind,
                title: title,
                subtitle: d["subtitle"] as? String,
                defaultValue: d["default"] as? String ?? ""
            )
        }
    }

    public func transformOutgoingText(_ text: String) -> String {
        let prefs = ExteraConfigStore.shared.preferences
        var current = prefs.filterZalgoEnabled ? ExteraTextTools.stripZalgo(text) : text
        guard prefs.pluginsEnabled && !prefs.pluginsSafeMode else { return current }

        for plugin in plugins where plugin.isInstalled && plugin.isEnabled {
            guard let ctx = makeContext(pluginId: plugin.id) else { continue }
            ctx.evaluateScript(plugin.sourceCode)
            guard let hook = ctx.objectForKeyedSubscript("onSendMessage"), !hook.isUndefined,
                  let out = hook.call(withArguments: [current]),
                  out.isString,
                  let updated = out.toString() else {
                continue
            }
            if updated != current {
                appendLog(pluginId: plugin.id, message: "Преобразован текст")
                current = updated
            }
        }
        return current
    }

    private func makeContext(pluginId: String) -> JSContext? {
        guard let ctx = JSContext() else { return nil }
        ctx.exceptionHandler = { [weak self] _, exc in
            self?.appendLog(pluginId: pluginId, message: exc?.toString() ?? "JS error", isError: true)
        }
        let getSetting: @convention(block) (String, String) -> String = { [weak self] k, fb in
            self?.settingValue(pluginId: pluginId, key: k, fallback: fb) ?? fb
        }
        ctx.setObject(getSetting, forKeyedSubscript: "getSetting" as NSString)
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
        if logs.count > 60 { logs.removeLast(logs.count - 60) }
    }

    public static let builtInPlugins: [ExteraJSPlugin] = [
        ExteraJSPlugin(
            id: "extera.text_tools",
            name: "Текст-мастер",
            description: "Команды /shrug, /tableflip, /mock, /upper и /code прямо в поле ввода Telegram.",
            author: "@exteraIOS",
            version: "1.4.0",
            sourceCode: """
            const __id__ = "extera.text_tools";
            const __name__ = "Текст-мастер";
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
            version: "1.2.1",
            sourceCode: """
            const __id__ = "extera.typograph";
            const __name__ = "Автотипографика";
            function createSettings() {
              return [
                { key: "dash", kind: "toggle", title: "Заменять -- на —", default: "true" },
                { key: "quotes", kind: "toggle", title: "Заменять <<>> на «ёлочки»", default: "true" }
              ];
            }
            function onSendMessage(text) {
              var out = text;
              if (getSetting("dash", "true") === "true") out = out.replace(/\\s--\\s/g, " — ");
              if (getSetting("quotes", "true") === "true") out = out.replace(/<</g, "«").replace(/>>/g, "»");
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
            version: "1.1.0",
            sourceCode: """
            const __id__ = "extera.quick_replies";
            const __name__ = "Быстрые шаблоны";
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
              if (t === "/ping") return "pong · exteraGram iOS";
              return text;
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
            version: "1.3.0",
            sourceCode: """
            const __id__ = "extera.clean_links";
            const __name__ = "Очистка трекинг-ссылок";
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
            version: "1.0.2",
            sourceCode: """
            const __id__ = "extera.spoiler_cmd";
            const __name__ = "Спойлер-обёртка";
            function onSendMessage(text) {
              if (text.startsWith("/sp ")) return "||" + text.slice(4) + "||";
              return text;
            }
            """,
            isBuiltIn: true,
            isInstalled: false,
            isEnabled: false
        )
    ]
}
