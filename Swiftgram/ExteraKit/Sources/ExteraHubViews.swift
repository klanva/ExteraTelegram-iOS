import Foundation
import SwiftUI
import UIKit
import Display
import SwiftSignalKit
import TelegramPresentationData
import SGSwiftUI

// MARK: - Public ViewController Factories (mounted natively on Telegram's NavigationController)

public func makeExteraHubController(
    presentationData: PresentationData,
    presentationDataSignal: Signal<PresentationData, NoError>,
    initialSection: String? = nil
) -> ViewController {
    return SGSwiftUIController(
        title: "exteraGram",
        presentationData: presentationData,
        presentationDataSignal: presentationDataSignal
    ) {
        ExteraHubRootView(initialSection: initialSection)
    }
}

public func makeExteraMessageShotController(
    presentationData: PresentationData,
    presentationDataSignal: Signal<PresentationData, NoError>,
    author: String,
    text: String,
    date: Date
) -> ViewController {
    return SGSwiftUIController(
        title: "Снимок сообщения",
        presentationData: presentationData,
        presentationDataSignal: presentationDataSignal
    ) {
        ExteraMessageShotView(author: author, text: text, date: date)
    }
}

public func makeExteraAIChatController(
    presentationData: PresentationData,
    presentationDataSignal: Signal<PresentationData, NoError>,
    initialPrompt: String? = nil
) -> ViewController {
    return SGSwiftUIController(
        title: "ИИ exteraGram",
        presentationData: presentationData,
        presentationDataSignal: presentationDataSignal
    ) {
        ExteraAIChatView(initialPrompt: initialPrompt)
    }
}

public func makeExteraHexPreviewController(
    presentationData: PresentationData,
    presentationDataSignal: Signal<PresentationData, NoError>,
    swatches: [ExteraHexSwatch]
) -> ViewController {
    return SGSwiftUIController(
        title: "HEX-цвета",
        presentationData: presentationData,
        presentationDataSignal: presentationDataSignal
    ) {
        ExteraHexPreviewView(swatches: swatches)
    }
}

public func makeExteraIPInspectorController(
    presentationData: PresentationData,
    presentationDataSignal: Signal<PresentationData, NoError>,
    ipAddress: String
) -> ViewController {
    return SGSwiftUIController(
        title: "IP \(ipAddress)",
        presentationData: presentationData,
        presentationDataSignal: presentationDataSignal
    ) {
        ExteraIPInspectorView(ipAddress: ipAddress)
    }
}

// MARK: - Hub Root View

struct ExteraHubRootView: View {
    let initialSection: String?
    @ObservedObject private var store = ExteraConfigStore.shared
    @ObservedObject private var pillEngine = ExteraPillStackEngine.shared
    @ObservedObject private var pluginEngine = ExteraJSPluginEngine.shared
    @Environment(\.sgNavigation) private var sgNav
    @State private var statusMessage: String?

    var body: some View {
        List {
            // 1. Live Pill Stack preview right at the top of exteraGram Hub
            if store.preferences.pillStackEnabled {
                Section(header: Text("Pill Stack")) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            if pillEngine.pills.isEmpty {
                                Text(pillEngine.isRefreshing ? "Загрузка виджетов…" : "Нажмите «Обновить»")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                    .padding(.vertical, 6)
                            } else {
                                ForEach(pillEngine.pills) { pill in
                                    HStack(spacing: 6) {
                                        Image(systemName: pill.symbolName)
                                            .font(.caption)
                                            .foregroundColor(Color(ExteraTextTools.parseHex(pill.accentHex)?.uiColor ?? .systemBlue))
                                        Text("\(pill.title) \(pill.value)")
                                            .font(.caption.weight(.semibold))
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(Color(.secondarySystemGroupedBackground))
                                    .clipShape(Capsule())
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    Button {
                        Task { await pillEngine.refreshAll(prefs: store.preferences) }
                    } label: {
                        HStack {
                            Image(systemName: "arrow.clockwise")
                            Text("Обновить пилюли и курсы")
                        }
                    }
                }
            }

            // 2. Signature exteraGram 13.2.2 Modules
            Section(header: Text("Возможности exteraGram 13.2")) {
                navRow(title: "ИИ-чат и инструменты без Premium", subtitle: "\(store.preferences.aiProvider.title) · \(store.preferences.aiModel)", icon: "sparkles", color: .purple) {
                    sgNav?.push(title: "ИИ exteraGram") { ExteraAIChatView(initialPrompt: nil) }
                }
                navRow(title: "Pill Stack и свои API-пилюли", subtitle: "Погода, USD/TON и любые JSON API", icon: "capsule.fill", color: .blue) {
                    sgNav?.push(title: "Pill Stack") { ExteraPillStackEditorView() }
                }
                navRow(title: "Плагины JS и анализатор", subtitle: "Активно: \(pluginEngine.plugins.filter { $0.isInstalled && $0.isEnabled }.count) · JavaScriptCore", icon: "puzzlepiece.extension.fill", color: .orange) {
                    sgNav?.push(title: "Плагины JS") { ExteraPluginsManagerView() }
                }
                navRow(title: "Инлайн-вычисления и инструменты", subtitle: "2³, валюты TON/GRAM, HEX, IP, рефералки", icon: "function", color: .teal) {
                    sgNav?.push(title: "Инструменты") { ExteraFeaturesTogglesView() }
                }
            }

            // 3. Self-Hosted Linux SSH Push Relay
            Section(header: Text("Уведомления на iPhone")) {
                navRow(title: "Свой Linux-сервер (SSH Push Relay)", subtitle: "Bark AES-256 · exteragram:// · без оф. Telegram", icon: "antenna.radiowaves.left.and.right", color: .green) {
                    sgNav?.push(title: "Сервер уведомлений") { ExteraPushRelaySetupView() }
                }
            }

            // 4. Config Backup / Restore
            Section(header: Text("Резервная копия настроек")) {
                Button("Экспорт настроек exteraGram в буфер (JSON)") {
                    if let json = store.exportJSON() {
                        UIPasteboard.general.string = json
                        statusMessage = "JSON-бэкап скопирован"
                    }
                }
                Button("Импорт настроек из буфера") {
                    if let text = UIPasteboard.general.string, store.importJSON(text) {
                        statusMessage = "Настройки восстановлены"
                    } else {
                        statusMessage = "В буфере нет корректного JSON"
                    }
                }
                if let statusMessage {
                    Text(statusMessage)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text("exteraGram для iOS (база Telegram 13.2.1)")
                        .font(.footnote.weight(.semibold))
                    Text("Вдохновлён exteraSquad/exteraGram (GPL-3.0). Без AyuGram, без телеметрии и без платных подписок.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
        .listStyle(.insetGrouped)
        .onAppear {
            Task { await pillEngine.refreshAll(prefs: store.preferences) }
            if let section = initialSection {
                switch section {
                case "ai": sgNav?.push(title: "ИИ exteraGram") { ExteraAIChatView(initialPrompt: nil) }
                case "plugins": sgNav?.push(title: "Плагины JS") { ExteraPluginsManagerView() }
                case "pills": sgNav?.push(title: "Pill Stack") { ExteraPillStackEditorView() }
                case "relay": sgNav?.push(title: "Сервер уведомлений") { ExteraPushRelaySetupView() }
                default: break
                }
            }
        }
    }

    private func navRow(title: String, subtitle: String, icon: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(color)
                    .frame(width: 30, height: 30)
                    .overlay(
                        Image(systemName: icon)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.white)
                    )
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.body)
                        .foregroundColor(.primary)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.secondary)
            }
            .padding(.vertical, 2)
        }
    }
}

// MARK: - Inline Features & Toggles

struct ExteraFeaturesTogglesView: View {
    @ObservedObject private var store = ExteraConfigStore.shared
    @State private var playgroundInput = "(1450 * 2 + 100) / 4="
    private let inlineEngine = ExteraInlineEngine()

    var body: some View {
        Form {
            Section(header: Text("Инлайн-вычисления (v13.2.2)")) {
                Toggle("Калькулятор и степени (2³, expr=)", isOn: $store.preferences.inlineMathEnabled)
                Toggle("Валюты (USD, EUR, RUB, TON, GRAM)", isOn: $store.preferences.inlineCurrencyEnabled)
                Toggle("Единицы измерения (км, °C, ГБ)", isOn: $store.preferences.inlineUnitsEnabled)
                Toggle("Часовые пояса (город или страна)", isOn: $store.preferences.inlineTimeZonesEnabled)
                TextField("Тест: 2³ + 10 или 50 usd to rub", text: $playgroundInput)
                if let res = inlineEngine.evaluate(playgroundInput, prefs: store.preferences) {
                    HStack {
                        Image(systemName: res.symbolName).foregroundColor(.blue)
                        Text(res.displayTitle).font(.subheadline.weight(.semibold))
                        Spacer()
                        Text(res.subtitle).font(.caption).foregroundColor(.secondary)
                    }
                }
            }

            Section(header: Text("Чаты и утилиты")) {
                Toggle("Превью HEX-цветов (#E83030)", isOn: $store.preferences.hexColorPreviewEnabled)
                Toggle("Фильтр Zalgo-символов", isOn: $store.preferences.filterZalgoEnabled)
                Toggle("Не округлять числа (12 483)", isOn: $store.preferences.disableNumberRounding)
                Toggle("Предпросмотр и снятие рефералок ботов", isOn: $store.preferences.botReferralGuardEnabled)
                Toggle("Карточка IP-адресов в чате", isOn: $store.preferences.ipInspectorEnabled)
                Toggle("Определение платформы («Отправлено с …»)", isOn: $store.preferences.platformFingerprintEnabled)
            }

            Section(header: Text("Контекстное меню exteraGram")) {
                Toggle("Кнопка «Повторить»", isOn: $store.preferences.showRepeatAction)
                Toggle("Кнопка «Снимок сообщения»", isOn: $store.preferences.showMessageShotAction)
                Toggle("Кнопка «ИИ · Пересказать / Ответить»", isOn: $store.preferences.showAIAction)
            }
        }
    }
}

// MARK: - Pill Stack Editor

struct ExteraPillStackEditorView: View {
    @ObservedObject private var store = ExteraConfigStore.shared
    @ObservedObject private var engine = ExteraPillStackEngine.shared
    @State private var title = ""
    @State private var apiURL = ""
    @State private var jsonPath = ""
    @State private var suffix = ""

    var body: some View {
        Form {
            Section(header: Text("Погода (Open-Meteo)")) {
                Toggle("Включить Pill Stack", isOn: $store.preferences.pillStackEnabled)
                TextField("Город", text: $store.preferences.weatherCity)
            }

            Section(header: Text("Кастомные API-пилюли (\(store.preferences.customPills.count))")) {
                ForEach($store.preferences.customPills) { $pill in
                    Toggle(isOn: $pill.isEnabled) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(pill.title).font(.subheadline.weight(.semibold))
                            Text("\(pill.apiURL) → \(pill.jsonPath)")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                    }
                }
                .onDelete { offsets in
                    store.preferences.customPills.remove(atOffsets: offsets)
                }
            }

            Section(header: Text("Добавить свою API-пилюлю")) {
                TextField("Заголовок (напр. BTC)", text: $title)
                TextField("JSON URL", text: $apiURL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                TextField("JSON-путь (напр. bitcoin.usd)", text: $jsonPath)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                TextField("Суффикс (напр. $ или ₽)", text: $suffix)
                Button("Добавить пилюлю") {
                    let t = title.trimmingCharacters(in: .whitespaces)
                    let u = apiURL.trimmingCharacters(in: .whitespaces)
                    let p = jsonPath.trimmingCharacters(in: .whitespaces)
                    guard !t.isEmpty, !u.isEmpty, !p.isEmpty else { return }
                    store.preferences.customPills.append(
                        ExteraCustomPill(title: t, apiURL: u, jsonPath: p, suffix: suffix)
                    )
                    title = ""; apiURL = ""; jsonPath = ""; suffix = ""
                    Task { await engine.refreshAll(prefs: store.preferences) }
                }
                .disabled(title.isEmpty || apiURL.isEmpty || jsonPath.isEmpty)
            }
        }
    }
}

// MARK: - AI Chat & Provider Config (Direct to user's own key, ZERO relay)

struct ExteraAIChatView: View {
    let initialPrompt: String?
    @ObservedObject private var store = ExteraConfigStore.shared
    @ObservedObject private var ai = ExteraAIEngine.shared
    @State private var prompt: String = ""
    @State private var showProviderConfig = false

    var body: some View {
        VStack(spacing: 0) {
            List {
                Section(header: Text("Роль и провайдер")) {
                    Picker("Роль", selection: $store.preferences.aiActiveRoleId) {
                        ForEach(store.preferences.aiRoles) { role in
                            Text(role.name).tag(role.id)
                        }
                    }
                    DisclosureGroup("Настройки API (\(store.preferences.aiProvider.title))", isExpanded: $showProviderConfig) {
                        Picker(
                            "Провайдер",
                            selection: Binding(
                                get: { store.preferences.aiProvider },
                                set: { newProv in
                                    store.preferences.aiProvider = newProv
                                    store.preferences.aiBaseURL = newProv.defaultBaseURL
                                    store.preferences.aiModel = newProv.defaultModel
                                }
                            )
                        ) {
                            ForEach(ExteraAIProvider.allCases) { p in
                                Text(p.title).tag(p)
                            }
                        }
                        SecureField("Ваш API-ключ", text: $store.preferences.aiApiKey)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled(true)
                        TextField("Модель", text: $store.preferences.aiModel)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled(true)
                        TextField("Base URL", text: $store.preferences.aiBaseURL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled(true)
                    }
                }

                if let err = ai.lastError {
                    Section {
                        Text(err).font(.caption).foregroundColor(.red)
                    }
                }

                Section(header: Text("Диалог")) {
                    if ai.history.isEmpty {
                        Text("Введите текст или вызовите ИИ из контекстного меню любого сообщения для пересказа, перевода или ответа.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    } else {
                        ForEach(ai.history) { item in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.role == "user" ? "Вы" : store.preferences.aiModel)
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(item.role == "user" ? .blue : .purple)
                                Text(item.text)
                                    .font(.body)
                                    .textSelection(.enabled)
                            }
                            .padding(.vertical, 3)
                            .contextMenu {
                                Button("Копировать") { UIPasteboard.general.string = item.text }
                            }
                        }
                        Button("Очистить историю", role: .destructive) {
                            ai.clearHistory()
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)

            HStack(spacing: 8) {
                TextField("Спросить ИИ или вставить текст…", text: $prompt)
                    .textFieldStyle(.roundedBorder)
                Button {
                    let q = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !q.isEmpty else { return }
                    prompt = ""
                    Task { _ = await ai.sendPrompt(q) }
                } label: {
                    if ai.isGenerating {
                        ProgressView()
                    } else {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.title2)
                    }
                }
                .disabled(ai.isGenerating || prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(12)
            .background(Color(.systemGroupedBackground))
        }
        .onAppear {
            if let initialPrompt, !initialPrompt.isEmpty {
                prompt = initialPrompt
            }
            if store.preferences.aiApiKey.isEmpty {
                showProviderConfig = true
            }
        }
    }
}

// MARK: - JS Plugins Manager with v13.2.2 Static Security Analyzer

struct ExteraPluginsManagerView: View {
    @ObservedObject private var store = ExteraConfigStore.shared
    @ObservedObject private var engine = ExteraJSPluginEngine.shared
    @State private var customSource = """
    const __id__ = "custom.zap";
    const __name__ = "Молнии";
    const __description__ = "Команда /zap <текст> добавляет ⚡️";
    const __version__ = "1.0";
    function onSendMessage(text) {
      if (text.startsWith("/zap ")) return "⚡️ " + text.slice(5) + " ⚡️";
      return text;
    }
    """
    @State private var analysisReport: ExteraPluginSecurityReport?
    @State private var statusMsg: String?

    var body: some View {
        Form {
            Section {
                Toggle("Движок JS-плагинов (JavaScriptCore)", isOn: $store.preferences.pluginsEnabled)
                Toggle("Безопасный режим", isOn: $store.preferences.pluginsSafeMode)
                Toggle("Статический анализ перед установкой", isOn: $store.preferences.pluginsStaticAnalysis)
            }

            Section(header: Text("Установленные")) {
                ForEach(engine.plugins.filter(\.isInstalled)) { plugin in
                    Toggle(isOn: Binding(
                        get: { plugin.isEnabled },
                        set: { engine.setEnabled(id: plugin.id, enabled: $0) }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(plugin.name) v\(plugin.version)")
                                .font(.subheadline.weight(.semibold))
                            Text(plugin.description)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }

            let catalog = engine.plugins.filter { !$0.isInstalled }
            if !catalog.isEmpty {
                Section(header: Text("Каталог плагинов")) {
                    ForEach(catalog) { plugin in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(plugin.name).font(.subheadline.weight(.semibold))
                                Text(plugin.description).font(.caption).foregroundColor(.secondary)
                            }
                            Spacer()
                            Button("Ставить") {
                                engine.installBuiltIn(id: plugin.id)
                            }
                        }
                    }
                }
            }

            Section(header: Text("Установить свой JS-плагин")) {
                TextEditor(text: $customSource)
                    .font(.system(.caption, design: .monospaced))
                    .frame(minHeight: 150)
                Button("Проверить анализатором безопасности") {
                    analysisReport = engine.analyzeSecurity(sourceCode: customSource)
                }
                if let report = analysisReport {
                    ForEach(report.capabilities, id: \.self) { cap in
                        Label(cap, systemImage: "checkmark.shield")
                            .font(.caption)
                            .foregroundColor(.green)
                    }
                    ForEach(report.warnings, id: \.self) { warn in
                        Label(warn, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundColor(.orange)
                    }
                }
                Button("Установить плагин") {
                    switch engine.installCustom(sourceCode: customSource) {
                    case .success(let p): statusMsg = "Установлен: \(p.name)"
                    case .failure(let err): statusMsg = "Ошибка: \(err.localizedDescription)"
                    }
                }
                if let statusMsg {
                    Text(statusMsg).font(.caption).foregroundColor(.secondary)
                }
            }
        }
    }
}

// MARK: - Linux SSH Push Relay Setup

struct ExteraPushRelaySetupView: View {
    @ObservedObject private var store = ExteraConfigStore.shared
    @State private var testStatus: String?

    var body: some View {
        Form {
            Section(
                header: Text("Свой Linux-сервер → Bark (AES-256)"),
                footer: Text("Официальный Telegram на iPhone не нужен. Ваш Linux-сервер слушает MTProto и шлёт зашифрованные AES-256 пуши в Bark; тап по пушу открывает нужный чат прямо в exteraGram по схеме exteragram://chat?id=…")
            ) {
                TextField("Адрес Bark (свой или api.day.app)", text: $store.preferences.barkServerURL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                TextField("Bark Device Key", text: $store.preferences.barkDeviceKey)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                HStack {
                    TextField("AES-256 ключ (64 hex)", text: $store.preferences.barkAESKeyHex)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                    Button("Создать") {
                        store.preferences.barkAESKeyHex = ExteraPushRelayBridge.generateAES256KeyHex()
                    }
                }
                Button("Отправить тест-пуш на iPhone") {
                    Task {
                        testStatus = await ExteraPushRelayBridge.sendTestBarkPush(
                            serverURL: store.preferences.barkServerURL,
                            deviceKey: store.preferences.barkDeviceKey
                        )
                    }
                }
                if let testStatus {
                    Text(testStatus).font(.caption).foregroundColor(.secondary)
                }
            }

            Section(header: Text("Установка на Linux по SSH за 30 секунд")) {
                TextField("user@server-ip", text: $store.preferences.relayServerHost)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                let cmd = ExteraPushRelayBridge.linuxSSHInstallCommand(host: store.preferences.relayServerHost)
                Text(cmd)
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundColor(.secondary)
                    .textSelection(.enabled)
                Button("Скопировать SSH-команду") {
                    UIPasteboard.general.string = cmd
                    testStatus = "SSH-команда скопирована"
                }
            }
        }
    }
}

// MARK: - Message Shot Studio (exteraGram 13.2.2)

struct ExteraMessageShotView: View {
    let author: String
    let text: String
    let date: Date

    @State private var hideAuthor = false
    @State private var hideText = false
    @State private var showTime = true
    @State private var showWatermark = false
    @State private var copiedNotice: String?

    private var formattedTime: String {
        let df = DateFormatter()
        df.locale = Locale(identifier: "ru_RU")
        df.dateFormat = "HH:mm"
        return df.string(from: date)
    }

    var body: some View {
        Form {
            Section(header: Text("Предпросмотр снимка")) {
                VStack(alignment: .leading, spacing: 8) {
                    if !hideAuthor {
                        Text(author)
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(.blue)
                    }
                    Text(hideText ? "•••••••••••• ••••••••" : text)
                        .font(.body)
                        .foregroundColor(.primary)
                    HStack {
                        if showWatermark {
                            Text("exteraGram iOS")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        if showTime {
                            Text(formattedTime)
                                .font(.caption2.monospacedDigit())
                                .foregroundColor(.secondary)
                        }
                    }
                }
                .padding(14)
                .background(Color(.secondarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }

            Section(header: Text("Приватность (v13.2.2)")) {
                Toggle("Скрыть автора", isOn: $hideAuthor)
                Toggle("Замазать текст", isOn: $hideText)
                Toggle("Показывать время", isOn: $showTime)
                Toggle("Подпись exteraGram", isOn: $showWatermark)
            }

            Section {
                Button("Скопировать PNG в буфер обмена") {
                    let img = renderShotImage()
                    UIPasteboard.general.image = img
                    copiedNotice = "PNG-снимок (3×) скопирован"
                }
                Button("Скопировать HTML-экспорт сообщения") {
                    let html = ExteraDataExport.renderStandaloneHTML(
                        chatTitle: author,
                        messages: [ExteraExportMessage(id: 1, author: author, date: date, text: text)]
                    )
                    UIPasteboard.general.string = html
                    copiedNotice = "HTML скопирован"
                }
                if let copiedNotice {
                    Text(copiedNotice).font(.caption).foregroundColor(.secondary)
                }
            }
        }
    }

    private func renderShotImage() -> UIImage {
        let width: CGFloat = 360
        let displayBody = hideText ? "•••••••••••• ••••••••" : text
        let para = NSMutableParagraphStyle()
        para.lineBreakMode = .byWordWrapping
        let bodyAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 16),
            .foregroundColor: UIColor.label,
            .paragraphStyle: para
        ]
        let textRect = (displayBody as NSString).boundingRect(
            with: CGSize(width: width - 56, height: 1200),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: bodyAttrs,
            context: nil
        )
        let totalHeight = max(120, ceil(textRect.height) + (hideAuthor ? 78 : 104))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3.0
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: width, height: totalHeight), format: format)
        return renderer.image { ctx in
            UIColor.systemGroupedBackground.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: totalHeight))

            let cardRect = CGRect(x: 16, y: 16, width: width - 32, height: totalHeight - 32)
            let path = UIBezierPath(roundedRect: cardRect, cornerRadius: 18)
            UIColor.secondarySystemGroupedBackground.setFill()
            path.fill()

            var y: CGFloat = 30
            if !hideAuthor {
                let authorAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 14, weight: .semibold),
                    .foregroundColor: UIColor.systemBlue
                ]
                (author as NSString).draw(at: CGPoint(x: 28, y: y), withAttributes: authorAttrs)
                y += 24
            }
            (displayBody as NSString).draw(in: CGRect(x: 28, y: y, width: width - 56, height: ceil(textRect.height) + 4), withAttributes: bodyAttrs)

            let footerY = totalHeight - 38
            let metaAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 11),
                .foregroundColor: UIColor.secondaryLabel
            ]
            if showWatermark {
                ("exteraGram iOS" as NSString).draw(at: CGPoint(x: 28, y: footerY), withAttributes: metaAttrs)
            }
            if showTime {
                let sz = (formattedTime as NSString).size(withAttributes: metaAttrs)
                (formattedTime as NSString).draw(at: CGPoint(x: width - 28 - sz.width, y: footerY), withAttributes: metaAttrs)
            }
        }
    }
}

// MARK: - HEX Color Preview & IP Inspector

struct ExteraHexPreviewView: View {
    let swatches: [ExteraHexSwatch]
    @State private var copiedHex: String?

    var body: some View {
        List {
            ForEach(swatches) { swatch in
                HStack(spacing: 14) {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color(swatch.uiColor))
                        .frame(width: 44, height: 44)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(Color.primary.opacity(0.12), lineWidth: 1)
                        )
                    VStack(alignment: .leading, spacing: 2) {
                        Text(swatch.hex).font(.system(.headline, design: .monospaced))
                        Text(swatch.rgbString).font(.caption).foregroundColor(.secondary)
                    }
                    Spacer()
                    Button(copiedHex == swatch.hex ? "Скопировано" : "Копировать") {
                        UIPasteboard.general.string = swatch.hex
                        copiedHex = swatch.hex
                    }
                    .font(.caption.weight(.semibold))
                }
                .padding(.vertical, 4)
            }
        }
        .listStyle(.insetGrouped)
    }
}

struct ExteraIPInspectorView: View {
    let ipAddress: String
    @State private var info: ExteraIPInfo?
    @State private var errorText: String?

    var body: some View {
        List {
            Section(header: Text("Информация об IP")) {
                if let info {
                    row("IP", info.query)
                    if let c = info.country { row("Страна", c) }
                    if let city = info.city { row("Город", city) }
                    if let isp = info.isp { row("Провайдер", isp) }
                    if let org = info.org { row("Организация", org) }
                    if let asn = info.as { row("ASN", asn) }
                    if let tz = info.timezone { row("Часовой пояс", tz) }
                } else if let errorText {
                    Text(errorText).foregroundColor(.red)
                } else {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Запрос данных для \(ipAddress)…")
                            .foregroundColor(.secondary)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .onAppear {
            Task {
                do {
                    info = try await ExteraTextTools.lookupIP(ipAddress)
                } catch {
                    errorText = error.localizedDescription
                }
            }
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).foregroundColor(.secondary)
            Spacer()
            Text(value).multilineTextAlignment(.trailing)
        }
    }
}
