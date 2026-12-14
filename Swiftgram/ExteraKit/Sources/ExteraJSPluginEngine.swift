import Foundation
import JavaScriptCore
import Combine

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

public struct ExteraJSPlugin: Identifiable, Codable, Equatable, Sendable {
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
    public var milliseconds: Int? = nil
}

/// Native iOS JavaScriptCore Plugin Engine with exteraGram 13.2.2 Static Security Analyzer.
public final class ExteraJSPluginEngine: ObservableObject {
    public static let shared = ExteraJSPluginEngine()
    private let defaults: UserDefaults
    private let customStorageKey = "exteragram.native.jsplugins.v1"
    private let settingPrefix = "exteragram.native.plugin.options.v2."
    private let installedKey = "exteragram.native.plugin.installed.v2"
    private let config: ExteraConfigStore
    private var revision = 0
    @Published public private(set) var isRunning = false
    private static let queue = DispatchQueue(label: "extera.plugins.builtins", qos: .userInitiated)


    @Published public private(set) var plugins: [ExteraJSPlugin] = []
    @Published public private(set) var logs: [ExteraPluginLog] = []

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.config = defaults === UserDefaults.standard ? .shared : ExteraConfigStore(defaults: defaults)
        reload()
    }

    public func reload() {
        var list = Self.builtInPlugins
        let enabled = Set(config.preferences.enabledPluginIds)
        let installed = Set(defaults.stringArray(forKey: installedKey) ?? Array(enabled))
        for index in list.indices {
            list[index].isInstalled = defaults.object(forKey: installedKey) == nil ? (list[index].isInstalled || installed.contains(list[index].id)) : installed.contains(list[index].id)
            list[index].isEnabled = list[index].isInstalled && enabled.contains(list[index].id)
        }
        if let data = defaults.data(forKey: customStorageKey),
           let custom = try? JSONDecoder().decode([ExteraJSPlugin].self, from: data) {
            for item in custom where !item.isBuiltIn && Self.validId(item.id) && item.sourceCode.utf8.count <= 65536 {
                guard !list.contains(where: { $0.id == item.id }) else { continue }
                list.append(item)
            }
        }
        revision &+= 1
        self.plugins = list
    }

    /// Static Security Analyzer (exteraGram 13.2.2): inspects source code BEFORE installation.
    public func analyzeSecurity(sourceCode: String) -> ExteraPluginSecurityReport {
        var caps: [String] = []
        var warns: [String] = []
        if sourceCode.contains("onSendMessage") {
            caps.append("Обработка черновика по кнопке ⚡️")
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

    private static func validId(_ id: String) -> Bool {
        id.range(of: #"^[a-zA-Z0-9][a-zA-Z0-9._-]{0,63}$"#, options: .regularExpression) != nil
            && !id.lowercased().hasPrefix("extera.")
    }

    /// Parse only. Installation never executes plugin code or enables a custom plugin.
    @MainActor
    public func installCustom(sourceCode: String, confirmed: Bool = false) async -> Result<ExteraJSPlugin, Error> {
        func failure(_ text: String) -> Result<ExteraJSPlugin, Error> {
            appendLog(pluginId: "import", message: text, isError: true)
            return .failure(NSError(domain: "ExteraPlugins", code: 1, userInfo: [NSLocalizedDescriptionKey: text]))
        }
        guard confirmed else { return failure("Подтвердите установку") }
        guard sourceCode.utf8.count <= 65536 else { return failure("Максимальный размер — 64 КБ") }
        let meta = parseMeta(sourceCode)
        guard let id = meta["__id__"], Self.validId(id) else { return failure("Укажите уникальный __id__ без префикса extera.") }
        guard plugins.filter({ !$0.isBuiltIn }).count < 32 else { return failure("Уже установлено 32 пользовательских плагина") }
        guard sourceCode.contains("onSendMessage") else { return failure("Нет функции onSendMessage") }
        // Function compiles the body without invoking it. No user source is evaluated here.
        let valid: Bool = await withCheckedContinuation { continuation in
            Self.queue.async {
                let result = autoreleasepool { () -> Bool in
                    guard let ctx = JSContext(), let fn = ctx.objectForKeyedSubscript("Function") else { return false }
                    let value = fn.construct(withArguments: [sourceCode])
                    return ctx.exception == nil && value?.isObject == true
                }
                continuation.resume(returning: result)
            }
        }
        guard valid else { return failure("Ошибка синтаксиса JavaScript") }
        guard !Task.isCancelled, !plugins.contains(where: { $0.id == id }) else {
            return failure("Установка отменена или идентификатор уже занят")
        }
        let plugin = ExteraJSPlugin(id: id, name: String((meta["__name__"] ?? id).prefix(80)),
            description: String((meta["__description__"] ?? "Пользовательский плагин").prefix(240)),
            author: String((meta["__author__"] ?? "").prefix(64)), version: String((meta["__version__"] ?? "1.0").prefix(20)),
            sourceCode: sourceCode, isBuiltIn: false, isInstalled: true, isEnabled: false)
        plugins.append(plugin)
        persistCustom()
        syncEnabledIds()
        appendLog(pluginId: id, message: "Установлен и выключен")
        return .success(plugin)
    }

    public func setEnabled(id: String, enabled: Bool) {
        guard let idx = plugins.firstIndex(where: { $0.id == id && $0.isInstalled }) else { return }
        plugins[idx].isEnabled = enabled
        if !plugins[idx].isBuiltIn { persistCustom() }
        syncEnabledIds()
        appendLog(pluginId: id, message: enabled ? "Включён" : "Выключен")
    }

    public func installBuiltIn(id: String) {
        guard let idx = plugins.firstIndex(where: { $0.id == id && $0.isBuiltIn }) else { return }
        plugins[idx].isInstalled = true
        setEnabled(id: id, enabled: true)
    }

    public func uninstall(id: String) {
        guard let idx = plugins.firstIndex(where: { $0.id == id }) else { return }
        if plugins[idx].isBuiltIn {
            plugins[idx].isInstalled = false
            plugins[idx].isEnabled = false
        } else {
            plugins.remove(at: idx)
            persistCustom()
        }
        defaults.removeObject(forKey: settingPrefix + id)
        syncEnabledIds()
        appendLog(pluginId: id, message: "Удалён")
    }

    public func clearLogs() { logs.removeAll(keepingCapacity: false) }

    private func options(_ id: String) -> [String: String] {
        defaults.dictionary(forKey: settingPrefix + id) as? [String: String] ?? [:]
    }

    public func settingValue(pluginId: String, key: String, fallback: String) -> String {
        options(pluginId)[key] ?? fallback
    }

    public func setSettingValue(pluginId: String, key: String, value: String) {
        var values = options(pluginId)
        values[key] = String(value.prefix(2048))
        defaults.set(values, forKey: settingPrefix + pluginId)
        revision &+= 1
        objectWillChange.send()
    }

    /// Only bundled sources enter JavaScriptCore. Each context and its JSValues
    /// live inside one autorelease pool on the serial queue.
    private static func bundled(_ plugin: ExteraJSPlugin, text: String?, options: [String: String]) async -> String? {
        guard plugin.isBuiltIn else { return nil }
        let source = plugin.sourceCode
        return await withCheckedContinuation { continuation in
            queue.async {
                let result: String? = autoreleasepool {
                    guard let ctx = JSContext() else { return nil }
                    let read: @convention(block) (String, String) -> String = { key, fallback in options[key] ?? fallback }
                    ctx.setObject(read, forKeyedSubscript: "getSetting" as NSString)
                    ctx.evaluateScript(source)
                    guard ctx.exception == nil else { return nil }
                    if let text {
                        guard let hook = ctx.objectForKeyedSubscript("onSendMessage"),
                              let result = hook.call(withArguments: [text]), result.isString, ctx.exception == nil else { return nil }
                        return result.toString()
                    }
                    return ctx.evaluateScript("JSON.stringify(typeof createSettings === 'function' ? createSettings() : [])")?.toString()
                }
                continuation.resume(returning: result)
            }
        }
    }

    @MainActor
    private func run(_ plugin: ExteraJSPlugin, text: String?) async -> String? {
        let values = options(plugin.id)
        if plugin.isBuiltIn { return await Self.bundled(plugin, text: text, options: values) }
        #if os(iOS)
        let worker = ExteraPluginWorker()
        return await worker.run(source: plugin.sourceCode, text: text, options: values)
        #else
        return nil
        #endif
    }

    @MainActor
    public func settingsSchema(for plugin: ExteraJSPlugin) async -> [ExteraPluginSettingItem] {
        guard plugin.isInstalled, plugin.isEnabled, config.preferences.pluginsEnabled, !config.preferences.pluginsSafeMode,
              plugins.contains(plugin), plugin.sourceCode.contains("createSettings"),
              let raw = await run(plugin, text: nil), let data = raw.data(using: .utf8),
              let items = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
        var keys = Set<String>()
        return items.prefix(32).compactMap { item in
            guard let key = item["key"] as? String, !key.isEmpty, key.count <= 64,
                  let kind = item["kind"] as? String, ["toggle", "input", "header"].contains(kind),
                  let title = item["title"] as? String, keys.insert(key).inserted else { return nil }
            let fallback = item["default"] as? String ?? ((item["default"] as? Bool) == true ? "true" : "")
            return ExteraPluginSettingItem(key: key, kind: kind, title: String(title.prefix(96)),
                subtitle: item["subtitle"] as? String, defaultValue: fallback)
        }
    }

    /// Explicit draft transformation. A stale, failed or cancelled run never replaces the draft.
    @MainActor
    public func transformOutgoingText(_ text: String) async -> String {
        let prefs = config.preferences
        guard prefs.pluginsEnabled, !prefs.pluginsSafeMode, !isRunning, !text.isEmpty,
              text.utf16.count <= 32768 else { return text }
        isRunning = true
        defer { isRunning = false }
        let version = revision
        let deadline = ProcessInfo.processInfo.systemUptime + 5.0
        var current = text
        for plugin in plugins where plugin.isInstalled && plugin.isEnabled {
            guard !Task.isCancelled, version == revision, config.preferences.pluginsEnabled,
                  !config.preferences.pluginsSafeMode else { return text }
            let start = ProcessInfo.processInfo.systemUptime
            guard start < deadline else {
                appendLog(pluginId: "engine", message: "Обработка остановлена по времени", isError: true)
                return text
            }
            let output = await run(plugin, text: current)
            let elapsed = Int((ProcessInfo.processInfo.systemUptime - start) * 1000)
            guard !Task.isCancelled, version == revision, config.preferences.pluginsEnabled,
                  !config.preferences.pluginsSafeMode else { return text }
            guard let output, !output.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, output.utf16.count <= 32768 else {
                appendLog(pluginId: plugin.id, message: "Ошибка, тайм-аут или неверный результат", isError: true, milliseconds: elapsed)
                if !plugin.isBuiltIn { setEnabled(id: plugin.id, enabled: false) }
                return text
            }
            appendLog(pluginId: plugin.id, message: output == current ? "Без изменений" : "Текст изменён", milliseconds: elapsed)
            current = output
        }
        return current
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
        revision &+= 1
        defaults.set(plugins.filter(\.isInstalled).map(\.id), forKey: installedKey)
        config.preferences.enabledPluginIds = plugins.filter(\.isEnabled).map(\.id)
    }

    private func appendLog(pluginId: String, message: String, isError: Bool = false, milliseconds: Int? = nil) {
        logs.insert(ExteraPluginLog(pluginId: pluginId, message: message, isError: isError, milliseconds: milliseconds), at: 0)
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
              return text.replace(/https?:\\/\\/[^\\s?#]+\\?[^\\s#]*/gi, function(url) {
                var i = url.indexOf("?"), parts = url.slice(i+1).split("&");
                var keep = parts.filter(function(part) { return !/^(utm_[a-z_]+|fbclid|yclid|si)=/i.test(part); });
                return url.slice(0,i) + (keep.length ? "?" + keep.join("&") : "");
              });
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
