import Foundation
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import AccountContext
import Display
import SwiftSignalKit
import TelegramPresentationData
import SGSwiftUI

// MARK: - Factory for Inline Highlights Converter Sheet (exteraGram 13.4.6)

public func makeExteraHighlightsController(
    presentationData: PresentationData,
    presentationDataSignal: Signal<PresentationData, NoError>,
    highlights: [ExteraInlineHighlight]
) -> ViewController {
    return SGSwiftUIController(
        title: "Пересчёт значений",
        presentationData: presentationData,
        presentationDataSignal: presentationDataSignal
    ) {
        ExteraHighlightsSheetView(initialHighlights: highlights)
    }
}

struct ExteraHighlightsSheetView: View {
    let initialHighlights: [ExteraInlineHighlight]
    @State private var copiedText: String?
    @State private var refreshing = false

    var body: some View {
        List {
            Section(header: Text("Найденные цены, единицы и время")) {
                ForEach(initialHighlights) { item in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Image(systemName: item.symbolName)
                                .foregroundColor(.blue)
                            Text(item.matchedText)
                                .font(.headline)
                            Spacer()
                            Text(item.primaryConversion)
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(.blue)
                        }
                        ForEach(item.alternatives, id: \.self) { alt in
                            Button {
                                UIPasteboard.general.string = alt
                                copiedText = alt
                            } label: {
                                HStack {
                                    Text(alt)
                                        .font(.subheadline)
                                        .foregroundColor(.primary)
                                    Spacer()
                                    Text(copiedText == alt ? "Скопировано" : "Копировать")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }

            Section(footer: Text("Курсы валют и крипты обновляются из Coinbase API (api.coinbase.com).")) {
                Button {
                    refreshing = true
                    Task {
                        await ExteraRatesCache.shared.refreshIfNeeded()
                        refreshing = false
                    }
                } label: {
                    HStack {
                        Image(systemName: "arrow.clockwise")
                        Text(refreshing ? "Обновление курсов…" : "Обновить курсы валют")
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
    }
}

// MARK: - Custom Fonts Manager (Google Fonts + Local .ttf/.otf + Fallback)

struct ExteraFontsManagerView: View {
    @ObservedObject private var store = ExteraConfigStore.shared
    @ObservedObject private var fonts = ExteraFontsEngine.shared
    @State private var showFileImporter = false
    @State private var searchQuery = ""

    private var filteredCatalog: [ExteraFontPreset] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return ExteraFontsEngine.googleFontsCatalog }
        return ExteraFontsEngine.googleFontsCatalog.filter {
            $0.family.lowercased().contains(q) || $0.category.lowercased().contains(q)
        }
    }

    var body: some View {
        Form {
            Section(header: Text("Предпросмотр шрифта")) {
                let active = store.preferences.customFontFamily
                VStack(alignment: .leading, spacing: 6) {
                    Text(active.isEmpty ? "Системный SF Pro" : active)
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.blue)
                    Text("Привет! Это exteraGram 13.4.6 — 12 345 ₽ · $99.90")
                        .font(active.isEmpty ? .body : .custom(active, size: 17))
                    Text("Начертание и кириллица применяются ко всему интерфейсу и чатам.")
                        .font(active.isEmpty ? .footnote : .custom(active, size: 13))
                        .foregroundColor(.secondary)
                }
                .padding(.vertical, 4)

                if !active.isEmpty {
                    Button("Сбросить на системный SF Pro", role: .destructive) {
                        fonts.resetToSystemFont()
                    }
                }
                if let status = fonts.lastStatus {
                    Text(status)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            Section(header: Text("Загрузка из файла и запасной шрифт")) {
                Button {
                    showFileImporter = true
                } label: {
                    Label("Импортировать .ttf / .otf из Файлов", systemImage: "doc.badge.plus")
                }

                TextField("Запасной шрифт (fallback, напр. PT Sans)", text: $store.preferences.customFontFallback)
                    .autocorrectionDisabled(true)
            }

            if !fonts.installedFonts.isEmpty {
                Section(header: Text("Установленные шрифты (\(fonts.installedFonts.count))")) {
                    ForEach(fonts.installedFonts) { item in
                        Button {
                            fonts.activateFont(family: item.family)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.family)
                                        .font(.custom(item.postScriptName, size: 16))
                                        .foregroundColor(.primary)
                                    Text("\(item.weight) · \(item.postScriptName)")
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                }
                                Spacer()
                                if store.preferences.customFontFamily == item.family {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundColor(.blue)
                                }
                            }
                        }
                    }
                    .onDelete { offsets in
                        for idx in offsets {
                            fonts.removeFont(fonts.installedFonts[idx])
                        }
                    }
                }
            }

            Section(header: Text("Каталог Google Fonts (кириллица)")) {
                TextField("Поиск шрифта…", text: $searchQuery)
                ForEach(filteredCatalog) { preset in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(preset.family)
                                .font(.subheadline.weight(.semibold))
                            Text(preset.category)
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        if store.preferences.customFontFamily == preset.family {
                            Text("Активен")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(.green)
                        } else {
                            Button(fonts.isDownloading ? "…" : "Скачать") {
                                Task { await fonts.downloadGoogleFont(family: preset.family) }
                            }
                            .disabled(fonts.isDownloading)
                        }
                    }
                }
            }
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [
                UTType(filenameExtension: "ttf") ?? .font,
                UTType(filenameExtension: "otf") ?? .font,
                .font
            ],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first {
                    switch fonts.importLocalFont(from: url) {
                    case .success(let installed):
                        fonts.activateFont(family: installed.family)
                    case .failure(let err):
                        fonts.activateFont(family: store.preferences.customFontFamily)
                        _ = err
                    }
                }
            case .failure:
                break
            }
        }
    }
}

// MARK: - Built-in WebSocket Proxy Settings (exteraGram 13.4.6)

struct ExteraWSProxySettingsView: View {
    @ObservedObject private var store = ExteraConfigStore.shared
    @ObservedObject private var engine = ExteraWSProxyEngine.shared
    @State private var pinging = false

    var body: some View {
        Form {
            Section(
                header: Text("Встроенный WebSocket-прокси"),
                footer: Text("Поднимает локальный SOCKS5-мост 127.0.0.1:\(engine.localPort) и туннелирует трафик через WSS-ретранслятор. Полезно при блокировках прямого MTProto.")
            ) {
                Picker("Режим", selection: $store.preferences.wsProxyMode) {
                    ForEach(ExteraWSProxyMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .onChange(of: store.preferences.wsProxyMode) { _ in
                    engine.startIfEnabled()
                }

                if store.preferences.wsProxyMode == .custom {
                    TextField("URL ретранслятора (wss://...)", text: $store.preferences.wsProxyCustomURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                    SecureField("Секретный ключ (необязательно)", text: $store.preferences.wsProxySecret)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                }

                HStack {
                    Image(systemName: engine.isRunning ? "checkmark.circle.fill" : "circle.dashed")
                        .foregroundColor(engine.isRunning ? .green : .secondary)
                    Text(engine.statusText)
                        .font(.footnote)
                }

                if let ms = engine.lastLatencyMs {
                    HStack {
                        Text("Пинг ретранслятора")
                        Spacer()
                        Text("\(ms) мс")
                            .font(.subheadline.monospacedDigit())
                            .foregroundColor(.green)
                    }
                }
            }

            Section {
                Button(engine.isRunning ? "Перезапустить туннель" : "Запустить туннель") {
                    if store.preferences.wsProxyMode == .off {
                        store.preferences.wsProxyMode = .auto
                    }
                    engine.startIfEnabled()
                }

                Button(pinging ? "Проверка пинга…" : "Проверить пинг WSS") {
                    pinging = true
                    let target = engine.effectiveRelayURL(prefs: store.preferences)
                    Task {
                        _ = await engine.pingRelay(target)
                        pinging = false
                    }
                }
                .disabled(pinging)

                Button("Подключить в прокси Telegram (127.0.0.1:\(engine.localPort))") {
                    if let url = URL(string: engine.currentConfig.tgSocksDeepLink) {
                        UIApplication.shared.open(url, options: [:], completionHandler: nil)
                    }
                }
            }
        }
    }
}

// MARK: - Per-Plugin Dynamic Settings Screen (toggle / input / selector)

struct ExteraSinglePluginSettingsView: View {
    let plugin: ExteraJSPlugin
    @ObservedObject private var engine = ExteraJSPluginEngine.shared
    @State private var items: [ExteraPluginSettingItem] = []

    var body: some View {
        Form {
            Section {
                HStack(spacing: 12) {
                    Text(plugin.icon).font(.largeTitle)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(plugin.name).font(.headline)
                        Text("v\(plugin.version) · \(plugin.author)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                Text(plugin.description)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }

            if !items.isEmpty {
                Section(header: Text("Параметры плагина")) {
                    ForEach(items) { item in
                        switch item.kind {
                        case "toggle":
                            Toggle(isOn: Binding(
                                get: { engine.settingValue(pluginId: plugin.id, key: item.key, fallback: item.defaultValue) == "true" },
                                set: { engine.setSettingValue(pluginId: plugin.id, key: item.key, value: $0 ? "true" : "false") }
                            )) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title)
                                    if let sub = item.subtitle {
                                        Text(sub).font(.caption).foregroundColor(.secondary)
                                    }
                                }
                            }
                        case "selector":
                            Picker(item.title, selection: Binding(
                                get: { engine.settingValue(pluginId: plugin.id, key: item.key, fallback: item.defaultValue) },
                                set: { engine.setSettingValue(pluginId: plugin.id, key: item.key, value: $0) }
                            )) {
                                ForEach(item.options, id: \.self) { opt in
                                    Text(opt).tag(opt)
                                }
                            }
                        default:
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.title).font(.caption).foregroundColor(.secondary)
                                TextField(item.defaultValue, text: Binding(
                                    get: { engine.settingValue(pluginId: plugin.id, key: item.key, fallback: item.defaultValue) },
                                    set: { engine.setSettingValue(pluginId: plugin.id, key: item.key, value: $0) }
                                ))
                            }
                        }
                    }
                }
            }

            Section(header: Text("Исходный код JS")) {
                Text(plugin.sourceCode)
                    .font(.system(.caption2, design: .monospaced))
                    .textSelection(.enabled)
            }
        }
        .onAppear {
            items = engine.settingsSchema(for: plugin)
        }
    }
}
