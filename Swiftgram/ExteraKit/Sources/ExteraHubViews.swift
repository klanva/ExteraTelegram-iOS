import Foundation
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import AccountContext
import Display
import Postbox
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import SGSimpleSettings
import SGSwiftUI

// MARK: - Public ViewController Factories (mounted natively on Telegram's NavigationController)

public func makeExteraHubController(
    context: AccountContext? = nil,
    presentationData: PresentationData,
    presentationDataSignal: Signal<PresentationData, NoError>,
    initialSection: String? = nil
) -> ViewController {
    return SGSwiftUIController(
        title: "exteraGram",
        presentationData: presentationData,
        presentationDataSignal: presentationDataSignal
    ) {
        ExteraHubRootView(context: context, initialSection: initialSection)
    }
}

public func makeExteraFeedController(
    context: AccountContext,
    presentationData: PresentationData,
    presentationDataSignal: Signal<PresentationData, NoError>
) -> ViewController {
    return SGSwiftUIController(
        title: "Лента каналов",
        presentationData: presentationData,
        presentationDataSignal: presentationDataSignal
    ) {
        ExteraChannelFeedView(context: context)
    }
}

public func makeExteraMessageDetailsController(
    presentationData: PresentationData,
    presentationDataSignal: Signal<PresentationData, NoError>,
    payload: ExteraMessageDetailsPayload
) -> ViewController {
    return SGSwiftUIController(
        title: "Детали сообщения",
        presentationData: presentationData,
        presentationDataSignal: presentationDataSignal
    ) {
        ExteraMessageDetailsView(payload: payload)
    }
}

public func makeExteraLyricsController(
    presentationData: PresentationData,
    presentationDataSignal: Signal<PresentationData, NoError>,
    artist: String,
    title: String
) -> ViewController {
    return SGSwiftUIController(
        title: title.isEmpty ? "Текст песни" : title,
        presentationData: presentationData,
        presentationDataSignal: presentationDataSignal
    ) {
        ExteraLyricsView(artist: artist, title: title)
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

// MARK: - Live Bridge to SGSimpleSettings (real Telegram-iOS engine switches)

private final class ExteraSGBridge: ObservableObject {
    static let shared = ExteraSGBridge()
    private let sg = SGSimpleSettings.shared

    var translationBackend: SGSimpleSettings.TranslationBackend {
        get { sg.translationBackendEnum }
        set { objectWillChange.send(); sg.translationBackend = newValue.rawValue }
    }
    var quickTranslateButton: Bool {
        get { sg.quickTranslateButton }
        set { objectWillChange.send(); sg.quickTranslateButton = newValue }
    }
    var secondsInMessages: Bool {
        get { sg.secondsInMessages }
        set { objectWillChange.send(); sg.secondsInMessages = newValue }
    }
    var downloadSpeedBoost: SGSimpleSettings.DownloadSpeedBoostValues {
        get { SGSimpleSettings.DownloadSpeedBoostValues(rawValue: sg.downloadSpeedBoost) ?? .none }
        set { objectWillChange.send(); sg.downloadSpeedBoost = newValue.rawValue }
    }
    var uploadSpeedBoost: Bool {
        get { sg.uploadSpeedBoost }
        set { objectWillChange.send(); sg.uploadSpeedBoost = newValue }
    }
    var hidePhoneInSettings: Bool {
        get { sg.hidePhoneInSettings }
        set { objectWillChange.send(); sg.hidePhoneInSettings = newValue }
    }
    var showProfileId: Bool {
        get { sg.showProfileId }
        set { objectWillChange.send(); sg.showProfileId = newValue }
    }
    var showDC: Bool {
        get { sg.showDC }
        set { objectWillChange.send(); sg.showDC = newValue }
    }
    var showRegDate: Bool {
        get { sg.showRegDate }
        set { objectWillChange.send(); sg.showRegDate = newValue }
    }
    var showCreationDate: Bool {
        get { sg.showCreationDate }
        set { objectWillChange.send(); sg.showCreationDate = newValue }
    }
    var confirmCalls: Bool {
        get { sg.confirmCalls }
        set { objectWillChange.send(); sg.confirmCalls = newValue }
    }
    var forceSnow: Bool {
        get { sg.nyStyle == SGSimpleSettings.NYStyle.snow.rawValue }
        set {
            objectWillChange.send()
            sg.canUseNY = true
            sg.nyStyle = newValue ? SGSimpleSettings.NYStyle.snow.rawValue : SGSimpleSettings.NYStyle.default.rawValue
        }
    }
    var hideStories: Bool {
        get { sg.hideStories }
        set { objectWillChange.send(); sg.hideStories = newValue }
    }
    var warnOnStoriesOpen: Bool {
        get { sg.warnOnStoriesOpen }
        set { objectWillChange.send(); sg.warnOnStoriesOpen = newValue }
    }
    var disableSwipeToRecordStory: Bool {
        get { sg.disableSwipeToRecordStory }
        set { objectWillChange.send(); sg.disableSwipeToRecordStory = newValue }
    }
    var allChatsHidden: Bool {
        get { sg.allChatsHidden }
        set { objectWillChange.send(); sg.allChatsHidden = newValue }
    }
    var compactFolderNames: Bool {
        get { sg.compactFolderNames }
        set { objectWillChange.send(); sg.compactFolderNames = newValue }
    }
    var rememberLastFolder: Bool {
        get { sg.rememberLastFolder }
        set { objectWillChange.send(); sg.rememberLastFolder = newValue }
    }
    var compactChatList: Bool {
        get { sg.compactChatList }
        set { objectWillChange.send(); sg.compactChatList = newValue }
    }
    var hideTabBar: Bool {
        get { sg.hideTabBar }
        set { objectWillChange.send(); sg.hideTabBar = newValue }
    }
    var showTabNames: Bool {
        get { sg.showTabNames }
        set { objectWillChange.send(); sg.showTabNames = newValue }
    }
    var tabBarSearchEnabled: Bool {
        get { sg.tabBarSearchEnabled }
        set { objectWillChange.send(); sg.tabBarSearchEnabled = newValue }
    }
    var wideTabBar: Bool {
        get { sg.wideTabBar }
        set { objectWillChange.send(); sg.wideTabBar = newValue }
    }
    var stickerSize: Double {
        get { Double(sg.stickerSize) }
        set { objectWillChange.send(); sg.stickerSize = Int32(newValue.rounded()) }
    }
    var stickerTimestamp: Bool {
        get { sg.stickerTimestamp }
        set { objectWillChange.send(); sg.stickerTimestamp = newValue }
    }
    var wideChannelPosts: Bool {
        get { sg.wideChannelPosts }
        set { objectWillChange.send(); sg.wideChannelPosts = newValue }
    }
    var hideChannelBottomButton: Bool {
        get { sg.hideChannelBottomButton }
        set { objectWillChange.send(); sg.hideChannelBottomButton = newValue }
    }
    var disableScrollToNextChannel: Bool {
        get { sg.disableScrollToNextChannel }
        set { objectWillChange.send(); sg.disableScrollToNextChannel = newValue }
    }
    var disableScrollToNextTopic: Bool {
        get { sg.disableScrollToNextTopic }
        set { objectWillChange.send(); sg.disableScrollToNextTopic = newValue }
    }
    var disableSendAsButton: Bool {
        get { sg.disableSendAsButton }
        set { objectWillChange.send(); sg.disableSendAsButton = newValue }
    }
    var hideRecordingButton: Bool {
        get { sg.hideRecordingButton }
        set { objectWillChange.send(); sg.hideRecordingButton = newValue }
    }
    var disableSnapDeletionEffect: Bool {
        get { sg.disableSnapDeletionEffect }
        set { objectWillChange.send(); sg.disableSnapDeletionEffect = newValue }
    }
    var doubleTapOutgoingEdit: Bool {
        get { sg.messageDoubleTapActionOutgoing == SGSimpleSettings.MessageDoubleTapAction.edit.rawValue }
        set {
            objectWillChange.send()
            sg.messageDoubleTapActionOutgoing = newValue
                ? SGSimpleSettings.MessageDoubleTapAction.edit.rawValue
                : SGSimpleSettings.MessageDoubleTapAction.default.rawValue
        }
    }
    var sendLargePhotos: Bool {
        get { sg.sendLargePhotos }
        set { objectWillChange.send(); sg.sendLargePhotos = newValue }
    }
    var outgoingPhotoQuality: Double {
        get { Double(sg.outgoingPhotoQuality) }
        set { objectWillChange.send(); sg.outgoingPhotoQuality = Int32(newValue.rounded()) }
    }
    var disableGalleryCamera: Bool {
        get { sg.disableGalleryCamera }
        set { objectWillChange.send(); sg.disableGalleryCamera = newValue }
    }
    var startTelescopeWithRearCam: Bool {
        get { sg.startTelescopeWithRearCam }
        set { objectWillChange.send(); sg.startTelescopeWithRearCam = newValue }
    }
    var swipeToPiP: Bool {
        get { sg.videoPIPSwipeDirection == SGSimpleSettings.VideoPIPSwipeDirection.up.rawValue }
        set {
            objectWillChange.send()
            sg.videoPIPSwipeDirection = newValue
                ? SGSimpleSettings.VideoPIPSwipeDirection.up.rawValue
                : SGSimpleSettings.VideoPIPSwipeDirection.none.rawValue
        }
    }
    var videoControlsInFooter: Bool {
        get { sg.videoControlsInFooter }
        set { objectWillChange.send(); sg.videoControlsInFooter = newValue }
    }
    var combinedMediaViewer: Bool {
        get { sg.combinedMediaViewer }
        set { objectWillChange.send(); sg.combinedMediaViewer = newValue }
    }
    var transcriptionApple: Bool {
        get { sg.transcriptionBackend == SGSimpleSettings.TranscriptionBackend.apple.rawValue }
        set {
            objectWillChange.send()
            sg.transcriptionBackend = newValue
                ? SGSimpleSettings.TranscriptionBackend.apple.rawValue
                : SGSimpleSettings.TranscriptionBackend.default.rawValue
        }
    }
    var inputToolbar: Bool {
        get { sg.inputToolbar }
        set { objectWillChange.send(); sg.inputToolbar = newValue }
    }
    var sendWithReturnKey: Bool {
        get { sg.sendWithReturnKey }
        set { objectWillChange.send(); sg.sendWithReturnKey = newValue }
    }
    var forceEmojiTab: Bool {
        get { sg.forceEmojiTab }
        set { objectWillChange.send(); sg.forceEmojiTab = newValue }
    }
    var defaultEmojisFirst: Bool {
        get { sg.defaultEmojisFirst }
        set { objectWillChange.send(); sg.defaultEmojisFirst = newValue }
    }
}

// MARK: - Root Hub (Mirrors exteraGram's 3 Main Sections + Live Tools)

struct ExteraHubRootView: View {
    let context: AccountContext?
    let initialSection: String?
    @ObservedObject private var store = ExteraConfigStore.shared
    @ObservedObject private var pillEngine = ExteraPillStackEngine.shared
    @ObservedObject private var pluginEngine = ExteraJSPluginEngine.shared
    @Environment(\.sgNavigation) private var sgNav
    @State private var statusMessage: String?

    var body: some View {
        List {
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
                            Text("Обновить виджеты и курсы")
                        }
                    }
                }
            }

            Section(header: Text("Настройки exteraGram")) {
                navRow(title: "Основные", subtitle: "Перевод Telegram/Apple/Yandex, страна номера, HTML, Zalgo, ускорение", icon: "gearshape.fill", color: .gray) {
                    sgNav?.push(title: "Основные") { ExteraGeneralSettingsView() }
                }
                navRow(title: "Внешний вид", subtitle: "Свои шрифты, аватарки, снег/праздники, папки, вкладки, Pill Stack", icon: "paintbrush.fill", color: .blue) {
                    sgNav?.push(title: "Внешний вид") { ExteraAppearanceSettingsView() }
                }
                navRow(title: "Чаты", subtitle: "Подсветка цен/времени, очистка=удалить, без автора, стикеры, HD", icon: "bubble.left.and.bubble.right.fill", color: .green) {
                    sgNav?.push(title: "Чаты") { ExteraChatsSettingsView() }
                }
            }

            Section(header: Text("Инструменты exteraGram 13.4.6")) {
                if let context {
                    navRow(title: "Лента постов и Новости", subtitle: "Каналы, интересы, перевод постов и «Новости» Telegram", icon: "newspaper.fill", color: .indigo) {
                        sgNav?.push(title: "Лента каналов") { ExteraChannelFeedView(context: context) }
                    }
                }
                navRow(title: "Свои шрифты (Google Fonts)", subtitle: store.preferences.customFontFamily.isEmpty ? "Системный SF Pro · загрузка .ttf/.otf" : "Активен: \(store.preferences.customFontFamily)", icon: "textformat", color: .pink) {
                    sgNav?.push(title: "Свои шрифты") { ExteraFontsManagerView() }
                }
                navRow(title: "WebSocket-прокси", subtitle: ExteraWSProxyEngine.shared.statusText, icon: "network.badge.shield.half.filled", color: .blue) {
                    sgNav?.push(title: "WebSocket-прокси") { ExteraWSProxySettingsView() }
                }
                navRow(title: "ИИ-чат и роли без Premium", subtitle: "\(store.preferences.aiProvider.title) · \(store.preferences.aiModel)", icon: "sparkles", color: .purple) {
                    sgNav?.push(title: "ИИ exteraGram") { ExteraAIChatView(initialPrompt: nil) }
                }
                navRow(title: "Вычисления и подсветка", subtitle: "Цены, валюты (Coinbase), единицы, время, калькулятор =", icon: "function", color: .teal) {
                    sgNav?.push(title: "Инлайн-вычисления") { ExteraInlineResultsSettingsView() }
                }
                navRow(title: "Pill Stack · свои API-пилюли", subtitle: "Погода, курсы и любые JSON API", icon: "capsule.fill", color: .cyan) {
                    sgNav?.push(title: "Pill Stack") { ExteraPillStackEditorView() }
                }
                navRow(title: "Плагины JS (SDK v\(ExteraPluginAnalyzer.jsSDKVersion))", subtitle: store.preferences.pluginsSafeMode ? "Безопасный режим · проверьте виновника" : "Активно: \(pluginEngine.plugins.filter { $0.isInstalled && $0.isEnabled }.count) · Анализатор v\(ExteraPluginAnalyzer.version)", icon: "puzzlepiece.extension.fill", color: .orange) {
                    sgNav?.push(title: "Плагины JS") { ExteraPluginsManagerView() }
                }
            }

            Section(header: Text("Уведомления на iPhone")) {
                navRow(title: "Свой Linux-сервер (SSH Push Relay)", subtitle: "Bark AES-256 · exteragram:// · без оф. Telegram", icon: "antenna.radiowaves.left.and.right", color: .mint) {
                    sgNav?.push(title: "Сервер уведомлений") { ExteraPushRelaySetupView() }
                }
            }

            Section(header: Text("Резервная копия настроек")) {
                Button("Экспорт настроек exteraGram в буфер (JSON)") {
                    if let json = store.exportJSON() {
                        UIPasteboard.general.string = json
                        statusMessage = "JSON-бэкап скопирован"
                    }
                }
                Button("Импорт настроек из буфера") {
                    if let text = UIPasteboard.general.string, store.importJSON(text) {
                        statusMessage = "Настройки восстановлены и применены"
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
                    Text("exteraGram iOS 13.4.6 (Telegram-iOS · Liquid Glass)")
                        .font(.footnote.weight(.semibold))
                    Text("Нативный движок Telegram без AyuGram, без телеметрии и без платных подписок.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
        .listStyle(.insetGrouped)
        .onAppear {
            Task { await pillEngine.refreshAll(prefs: store.preferences) }
            if let section = initialSection {
                switch section.lowercased() {
                case "general": sgNav?.push(title: "Основные") { ExteraGeneralSettingsView() }
                case "appearance", "avatarcorners", "eventtype": sgNav?.push(title: "Внешний вид") { ExteraAppearanceSettingsView() }
                case "fonts": sgNav?.push(title: "Свои шрифты") { ExteraFontsManagerView() }
                case "wsproxy": sgNav?.push(title: "WebSocket-прокси") { ExteraWSProxySettingsView() }
                case "chats", "messagemenu": sgNav?.push(title: "Чаты") { ExteraChatsSettingsView() }
                case "feed", "feedtelegramnews":
                    if let context {
                        sgNav?.push(title: "Лента каналов") { ExteraChannelFeedView(context: context) }
                    }
                case "ai": sgNav?.push(title: "ИИ exteraGram") { ExteraAIChatView(initialPrompt: nil) }
                case "plugins": sgNav?.push(title: "Плагины JS") { ExteraPluginsManagerView() }
                case "pills": sgNav?.push(title: "Pill Stack") { ExteraPillStackEditorView() }
                case "relay": sgNav?.push(title: "Сервер уведомлений") { ExteraPushRelaySetupView() }
                case "inlinemathresult", "inlinetimezones", "inlinehighlights": sgNav?.push(title: "Инлайн-вычисления") { ExteraInlineResultsSettingsView() }
                default:
                    if section.lowercased().hasPrefix("plugin:") {
                        sgNav?.push(title: "Плагины JS") { ExteraPluginsManagerView() }
                    }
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

// MARK: - Screen 1: Основные (General)

struct ExteraGeneralSettingsView: View {
    @ObservedObject private var store = ExteraConfigStore.shared
    @ObservedObject private var sg = ExteraSGBridge.shared

    var body: some View {
        Form {
            Section(header: Text("Перевод сообщений")) {
                Picker("Сервис перевода", selection: $sg.translationBackend) {
                    Text("Telegram (сток)").tag(SGSimpleSettings.TranslationBackend.default)
                    Text("Apple Translate (iOS)").tag(SGSimpleSettings.TranslationBackend.system)
                    Text("Яндекс").tag(SGSimpleSettings.TranslationBackend.yandex)
                    Text("Google (GTranslate)").tag(SGSimpleSettings.TranslationBackend.gtranslate)
                }
                Toggle("Не переключаться на Google при ошибке", isOn: $store.preferences.disableGTranslateFallback)
                Toggle("Кнопка быстрого перевода в чате", isOn: $sg.quickTranslateButton)
                Toggle("Расшифровка ГС через Apple Speech", isOn: $sg.transcriptionApple)
            }

            Section(header: Text("Основные")) {
                Toggle("Отключить округление чисел (1.23K → 1 234)", isOn: $store.preferences.disableNumberRounding)
                Toggle("Форматировать время с секундами (12:34:56)", isOn: $sg.secondsInMessages)
                Toggle("Вибрация в приложении", isOn: $store.preferences.inAppVibration)
                Toggle("Фильтр «Zalgo» в сообщениях", isOn: $store.preferences.filterZalgoEnabled)
                Toggle("HTML-документы во встроенном браузере", isOn: $store.preferences.openHtmlInBrowser)
                Toggle("AdBlock во встроенном браузере", isOn: $store.preferences.enableAdBlock)
            }

            Section(header: Text("Ускорение загрузки")) {
                Picker("Ускорение скачивания", selection: $sg.downloadSpeedBoost) {
                    Text("Откл.").tag(SGSimpleSettings.DownloadSpeedBoostValues.none)
                    Text("Быстро").tag(SGSimpleSettings.DownloadSpeedBoostValues.medium)
                    Text("Ультра").tag(SGSimpleSettings.DownloadSpeedBoostValues.maximum)
                }
                .pickerStyle(.segmented)
                Toggle("Ускорение отправки", isOn: $sg.uploadSpeedBoost)
            }

            Section(header: Text("Профиль")) {
                Toggle("Страна номера телефона (флаг и название)", isOn: $store.preferences.showPhoneCountry)
                Toggle("Относительное время онлайна (5 мин назад)", isOn: $store.preferences.relativeLastSeen)
                Toggle("Скрыть номер телефона", isOn: $sg.hidePhoneInSettings)
                Toggle("Показывать ID профиля", isOn: $sg.showProfileId)
                Toggle("Показывать DC", isOn: $sg.showDC)
                Toggle("Дата регистрации аккаунта", isOn: $sg.showRegDate)
                Toggle("Дата создания чата", isOn: $sg.showCreationDate)
                Toggle("Подтверждение звонков", isOn: $sg.confirmCalls)
            }

            Section(header: Text("Архив чатов")) {
                Toggle("Скрыть архив из списка чатов", isOn: $store.preferences.hideArchiveFolder)
                Toggle("Отключить жест «Вернуть» (свайп из архива)", isOn: $store.preferences.disableUnarchiveSwipe)
            }
        }
    }
}

// MARK: - Screen 2: Внешний вид (Appearance)

struct ExteraAppearanceSettingsView: View {
    @ObservedObject private var store = ExteraConfigStore.shared
    @ObservedObject private var sg = ExteraSGBridge.shared
    @Environment(\.sgNavigation) private var sgNav

    var body: some View {
        Form {
            Section(header: Text("Закругление аватарок")) {
                HStack(spacing: 14) {
                    RoundedRectangle(cornerRadius: CGFloat(store.preferences.avatarCorners), style: .continuous)
                        .fill(LinearGradient(colors: [.blue, .purple], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 56, height: 56)
                        .overlay(
                            Text("EX")
                                .font(.headline.weight(.bold))
                                .foregroundColor(.white)
                        )
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Квадрат").font(.caption).foregroundColor(.secondary)
                            Spacer()
                            Text(store.preferences.avatarCorners >= 27.5 ? "Круг" : "\(Int(store.preferences.avatarCorners)) pt")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(.blue)
                        }
                        Slider(value: $store.preferences.avatarCorners, in: 0...28, step: 1)
                    }
                }
                .padding(.vertical, 4)
                Toggle("Единое закругление (форумы как чаты)", isOn: $store.preferences.singleCornerRadius)
            }

            Section(header: Text("Шрифт и праздники (13.4.6)")) {
                Button {
                    sgNav?.push(title: "Свои шрифты") { ExteraFontsManagerView() }
                } label: {
                    HStack {
                        Text("Свои шрифты (Google Fonts / TTF)").foregroundColor(.primary)
                        Spacer()
                        Text(store.preferences.customFontFamily.isEmpty ? "SF Pro" : store.preferences.customFontFamily)
                            .foregroundColor(.secondary)
                    }
                }
                Picker("Праздничный режим", selection: $store.preferences.festiveEventType) {
                    Text("Авто").tag(0)
                    Text("Зима ❄️").tag(1)
                    Text("День св. Валентина 💝").tag(2)
                    Text("Хэллоуин 🎃").tag(3)
                    Text("Выкл.").tag(4)
                }
                .onChange(of: store.preferences.festiveEventType) { val in
                    sg.forceSnow = (val == 1)
                    Task { @MainActor in ExteraFestiveOverlayManager.shared.syncFromPreferences() }
                }
            }

            Section(header: Text("Список чатов")) {
                Toggle("Принудительный снег", isOn: $sg.forceSnow)
                    .onChange(of: sg.forceSnow) { _ in
                        Task { @MainActor in ExteraFestiveOverlayManager.shared.syncFromPreferences() }
                    }
                Toggle("Скрыть истории", isOn: $sg.hideStories)
                Toggle("Предупреждать перед открытием историй", isOn: $sg.warnOnStoriesOpen)
                Toggle("Отключить свайп для записи истории", isOn: $sg.disableSwipeToRecordStory)
                Toggle("Скрыть плавающую кнопку создания чата", isOn: $store.preferences.hideFloatingButton)
                Picker("Текст в заголовке", selection: $store.preferences.titleTextMode) {
                    Text("Чаты").tag(0)
                    Text("exteraGram").tag(1)
                    Text("Имя пользователя").tag(2)
                    Text("Имя").tag(3)
                }
                Toggle("Компактный список чатов", isOn: $sg.compactChatList)
            }

            Section(header: Text("Папки с чатами")) {
                Picker("Счётчик уведомлений", selection: $store.preferences.tabCounterMode) {
                    Text("Все").tag(0)
                    Text("Незаглушённые").tag(1)
                    Text("Откл.").tag(2)
                }
                Toggle("Скрыть вкладку «Все чаты»", isOn: $sg.allChatsHidden)
                Toggle("Компактные названия папок", isOn: $sg.compactFolderNames)
                Toggle("Запоминать последнюю папку", isOn: $sg.rememberLastFolder)
            }

            Section(header: Text("Навигация и вкладки")) {
                Toggle("Скрыть нижнюю панель вкладок", isOn: $sg.hideTabBar)
                Toggle("Подписи вкладок", isOn: $sg.showTabNames)
                Toggle("Кнопка поиска в панели", isOn: $sg.tabBarSearchEnabled)
                Toggle("Широкая панель вкладок", isOn: $sg.wideTabBar)
                Button("Pill Stack · виджеты и курсы") {
                    sgNav?.push(title: "Pill Stack") { ExteraPillStackEditorView() }
                }
            }
        }
    }
}

// MARK: - Screen 3: Чаты (Chats)

struct ExteraChatsSettingsView: View {
    @ObservedObject private var store = ExteraConfigStore.shared
    @ObservedObject private var sg = ExteraSGBridge.shared
    @Environment(\.sgNavigation) private var sgNav

    var body: some View {
        Form {
            Section(header: Text("Стикеры и ответы")) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Размер стикеров")
                        Spacer()
                        Text("\(Int(sg.stickerSize))%").foregroundColor(.secondary)
                    }
                    Slider(value: $sg.stickerSize, in: 30...100, step: 5)
                }
                Toggle("Показывать время на стикерах", isOn: $sg.stickerTimestamp)
                Picker("Форма стикеров", selection: $store.preferences.stickerShape) {
                    Text("Прямоугольная").tag(0)
                    Text("Закруглённая").tag(1)
                    Text("Сообщение").tag(2)
                }
                .pickerStyle(.segmented)
                Toggle("Цвета ответов", isOn: $store.preferences.replyColors)
                Toggle("Эмодзи-паттерн ответов", isOn: $store.preferences.replyEmoji)
                Toggle("Фон блока ответов", isOn: $store.preferences.replyBackground)
            }

            Section(header: Text("Скрыть реакции (раздельно)")) {
                Toggle("В личных чатах", isOn: $store.preferences.hideReactionsPrivate)
                Toggle("В группах", isOn: $store.preferences.hideReactionsGroups)
                Toggle("В каналах", isOn: $store.preferences.hideReactionsChannels)
            }

            Section(header: Text("Чаты")) {
                Toggle("Скрыть нижнюю кнопку в каналах", isOn: $sg.hideChannelBottomButton)
                Toggle("Широкие посты в каналах", isOn: $sg.wideChannelPosts)
                Toggle("ИИ-функции Telegram (кнопка пересказа)", isOn: $store.preferences.telegramAiEnabled)
                Toggle("Двойной тап по своему → Изменить", isOn: $sg.doubleTapOutgoingEdit)
                Toggle("Отключить переход к след. каналу", isOn: $sg.disableScrollToNextChannel)
                Toggle("Отключить переход к след. топику", isOn: $sg.disableScrollToNextTopic)
                Toggle("Скрыть приветственный стикер", isOn: $store.preferences.disableGreetingSticker)
                Toggle("Скрывать клавиатуру при прокрутке", isOn: $store.preferences.hideKeyboardOnScroll)
                Toggle("Запятая после упоминания", isOn: $store.preferences.addCommaAfterMention)
                Toggle("Панель инструментов и инлайн-вычислений", isOn: $sg.inputToolbar)
                Toggle("Скрыть кнопку «Отправить от имени»", isOn: $sg.disableSendAsButton)
                Toggle("Скрыть кнопку записи ГС/кружка", isOn: $sg.hideRecordingButton)
                Toggle("Убрать эффект распыления при удалении", isOn: $sg.disableSnapDeletionEffect)
                Toggle("Отправлять клавишей Return", isOn: $sg.sendWithReturnKey)
                Toggle("Открывать сразу вкладку эмодзи", isOn: $sg.forceEmojiTab)
                Toggle("Стандартные эмодзи первыми", isOn: $sg.defaultEmojisFirst)
            }

            Section(header: Text("Сообщения")) {
                Toggle("Предлагать удалить при очистке в редактировании", isOn: $store.preferences.deleteOnEmptyEdit)
                Toggle("Подсветка и пересчёт цен, единиц и времени", isOn: $store.preferences.inlineHighlightsEnabled)
                Toggle("Убрать хвостик у сообщений", isOn: $store.preferences.removeMessageTail)
                Toggle("Заменить «изменено» иконкой ✎", isOn: $store.preferences.replaceEditedWithIcon)
                Toggle("Показывать число пересылок (↪)", isOn: $store.preferences.showForwardsCount)
                Toggle("Скрыть боковую кнопку «Поделиться»", isOn: $store.preferences.hideShareButton)
            }

            Section(header: Text("Меню сообщения exteraGram")) {
                Toggle("В Избранное без автора", isOn: $store.preferences.showSaveNoAuthorAction)
                Toggle("Удалить все мои сообщения (группа/тема)", isOn: $store.preferences.showDeleteOwnMessagesAction)
                Toggle("Копировать фото", isOn: $store.preferences.showCopyPhotoAction)
                Toggle("Снимок сообщения (Message Shot)", isOn: $store.preferences.showMessageShotAction)
                Toggle("ИИ · Пересказать / Ответить", isOn: $store.preferences.showAIAction)
                Toggle("Повторить", isOn: $store.preferences.showRepeatAction)
                Toggle("Детали сообщения (ID / DC / ссылка)", isOn: $store.preferences.showDetailsAction)
                Toggle("Экспорт чата (HTML / JSON)", isOn: $store.preferences.showExportChatAction)
                Toggle("Текст песни (LRCLIB)", isOn: $store.preferences.showLyricsAction)
                Toggle("Превью HEX-цветов", isOn: $store.preferences.hexColorPreviewEnabled)
                Toggle("Карточка IP-адресов", isOn: $store.preferences.ipInspectorEnabled)
                Toggle("Снятие рефералок ботов", isOn: $store.preferences.botReferralGuardEnabled)
            }

            Section(header: Text("Фото, кружки и видео")) {
                Toggle("Всегда отправлять фото в HD (2560px)", isOn: $sg.sendLargePhotos)
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Качество фото")
                        Spacer()
                        Text("\(Int(sg.outgoingPhotoQuality))%").foregroundColor(.secondary)
                    }
                    Slider(value: $sg.outgoingPhotoQuality, in: 40...100, step: 5)
                }
                Toggle("Скрывать плитку камеры в галерее", isOn: $sg.disableGalleryCamera)
                Toggle("Начинать кружки с задней камеры", isOn: $sg.startTelescopeWithRearCam)
                Picker("Перемотка двойным тапом", selection: $store.preferences.doubleTapSeekSec) {
                    Text("5 сек").tag(5.0)
                    Text("10 сек").tag(10.0)
                    Text("15 сек").tag(15.0)
                    Text("30 сек").tag(30.0)
                }
                Toggle("Картинка в картинке по свайпу", isOn: $sg.swipeToPiP)
                Toggle("Кнопки управления видео в футере", isOn: $sg.videoControlsInFooter)
                Toggle("Объединённый просмотрщик медиа", isOn: $sg.combinedMediaViewer)
            }

            Section {
                Button("Результаты вычислений и конвертер") {
                    sgNav?.push(title: "Инлайн-вычисления") { ExteraInlineResultsSettingsView() }
                }
                Button("ИИ-чат и провайдеры") {
                    sgNav?.push(title: "ИИ exteraGram") { ExteraAIChatView(initialPrompt: nil) }
                }
            }
        }
    }
}

// MARK: - Live Channel Feed 13.4.6 (Telegram News toggle + Interests + Post Translation)

struct ExteraChannelFeedView: View {
    let context: AccountContext
    @ObservedObject private var store = ExteraConfigStore.shared
    @Environment(\.sgNavigation) private var sgNav
    @State private var posts: [ExteraFeedPost] = []
    @State private var recommendedChannels: [ExteraRecommendedChannel] = []
    @State private var isLoading = true
    @State private var filterQuery = ""
    @State private var selectedInterest: String = "Все"
    @State private var translatedPosts: [String: String] = [:]
    @State private var translatingId: String?

    private let interests: [(name: String, keywords: [String])] = [
        ("Все", []),
        ("Технологии", ["ios", "apple", "ai", "ии", "код", "python", "swift", "сервер", "приложен", "обновлен", "tech"]),
        ("Новости", ["новост", "срочно", "сообща", "заявил", "итог", "мир", "росси"]),
        ("Игры", ["игр", "steam", "ps5", "xbox", "fps", "релиз", "мод", "майнкрафт"]),
        ("Крипта", ["ton", "btc", "usdt", "крипт", "курс", "доллар", "бирж"]),
        ("Медиа", ["видео", "фильм", "музык", "трек", "фото", "мем"])
    ]

    private var filteredPosts: [ExteraFeedPost] {
        var list = posts
        if selectedInterest != "Все",
           let kws = interests.first(where: { $0.name == selectedInterest })?.keywords,
           !kws.isEmpty {
            list = list.filter { post in
                let hay = (post.channelTitle + " " + post.text).lowercased()
                return kws.contains { hay.contains($0) }
            }
        }
        let q = filterQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return list }
        return list.filter {
            $0.channelTitle.lowercased().contains(q) || $0.text.lowercased().contains(q)
        }
    }

    var body: some View {
        List {
            Section {
                Toggle("Переключить на «Новости» от Telegram", isOn: $store.preferences.feedTelegramNews)
                TextField("Поиск по ленте каналов…", text: $filterQuery)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(interests, id: \.name) { item in
                            let active = selectedInterest == item.name
                            Button {
                                selectedInterest = item.name
                            } label: {
                                Text(item.name)
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(active ? .white : .primary)
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 6)
                                    .background(active ? Color.blue : Color(.secondarySystemGroupedBackground))
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 2)
                }
                Button {
                    reload()
                } label: {
                    HStack {
                        Image(systemName: "arrow.clockwise")
                        Text(isLoading ? "Загрузка постов…" : "Обновить ленту (\(filteredPosts.count))")
                    }
                }
            }

            if store.preferences.feedTelegramNews && !recommendedChannels.isEmpty {
                Section(header: Text("Новости и рекомендации Telegram (\(recommendedChannels.count))")) {
                    ForEach(recommendedChannels.prefix(20)) { ch in
                        Button {
                            openPeer(ch.peerId)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(ch.title)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundColor(.primary)
                                    if let u = ch.username, !u.isEmpty {
                                        Text("@\(u)")
                                            .font(.caption)
                                            .foregroundColor(.blue)
                                    }
                                }
                                Spacer()
                                if ch.subscribers > 0 {
                                    Text(ExteraTextTools.formatCount(Int(ch.subscribers), disableRounding: store.preferences.disableNumberRounding))
                                        .font(.caption.monospacedDigit())
                                        .foregroundColor(.secondary)
                                }
                                Image(systemName: "chevron.right")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                }
            }

            if !isLoading && filteredPosts.isEmpty {
                Section {
                    Text("Нет постов по выбранному фильтру. Попробуйте сменить интерес или обновить ленту.")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
            } else {
                ForEach(filteredPosts) { post in
                    VStack(alignment: .leading, spacing: 8) {
                        Button {
                            openPost(post)
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(post.channelTitle)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundColor(.blue)
                                    Spacer()
                                    Text(formatTime(post.timestamp))
                                        .font(.caption2.monospacedDigit())
                                        .foregroundColor(.secondary)
                                }
                                Text(translatedPosts[post.id] ?? post.text)
                                    .font(.body)
                                    .foregroundColor(.primary)
                                    .lineLimit(7)
                            }
                        }
                        .buttonStyle(.plain)

                        HStack(spacing: 14) {
                            if post.hasMedia {
                                Label("Медиа", systemImage: "photo")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                            }
                            if let views = post.viewCount {
                                Label(ExteraTextTools.formatCount(views, disableRounding: store.preferences.disableNumberRounding), systemImage: "eye")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            Button {
                                translateFeedPost(post)
                            } label: {
                                Text(translatingId == post.id ? "…" : (translatedPosts[post.id] != nil ? "Оригинал" : "Перевести"))
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(.blue)
                            }
                            .buttonStyle(.plain)

                            Button {
                                openPost(post)
                            } label: {
                                Label("К посту", systemImage: "bubble.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .listStyle(.insetGrouped)
        .onAppear { reload() }
    }

    private func translateFeedPost(_ post: ExteraFeedPost) {
        if translatedPosts[post.id] != nil {
            translatedPosts.removeValue(forKey: post.id)
            return
        }
        translatingId = post.id
        Task {
            let targetLang: String
            if #available(iOS 16.0, *) {
                targetLang = Locale.current.language.languageCode?.identifier ?? "ru"
            } else {
                targetLang = Locale.current.languageCode ?? "ru"
            }
            var translated: String?
            if SGSimpleSettings.shared.translationBackendEnum == .yandex {
                var comps = URLComponents(string: "https://translate.yandex.net/api/v1/tr.json/translate")
                comps?.queryItems = [
                    URLQueryItem(name: "id", value: UUID().uuidString.replacingOccurrences(of: "-", with: "") + "-0-0"),
                    URLQueryItem(name: "srv", value: "android"),
                    URLQueryItem(name: "lang", value: targetLang),
                    URLQueryItem(name: "text", value: post.text)
                ]
                if let url = comps?.url,
                   let (data, _) = try? await URLSession.shared.data(from: url),
                   let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let arr = obj["text"] as? [String], !arr.isEmpty {
                    translated = arr.joined(separator: "\n")
                }
            }
            if translated == nil {
                let encoded = post.text.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
                if let url = URL(string: "https://translate.googleapis.com/translate_a/single?client=gtx&sl=auto&tl=\(targetLang)&dt=t&q=\(encoded)"),
                   let (data, _) = try? await URLSession.shared.data(from: url),
                   let arr = try? JSONSerialization.jsonObject(with: data) as? [Any],
                   let sentences = arr.first as? [Any] {
                    let joined = sentences.compactMap { ($0 as? [Any])?.first as? String }.joined()
                    if !joined.isEmpty { translated = joined }
                }
            }
            await MainActor.run {
                if let translated, !translated.isEmpty {
                    translatedPosts[post.id] = translated
                }
                translatingId = nil
            }
        }
    }

    private func reload() {
        isLoading = true
        let _ = (ExteraChannelFeedLoader.loadFeed(context: context)
        |> deliverOnMainQueue).start(next: { loaded in
            posts = loaded
            isLoading = false
        })
        let _ = (ExteraChannelFeedLoader.loadRecommendedChannels(context: context)
        |> deliverOnMainQueue).start(next: { recs in
            recommendedChannels = recs
        })
    }

    private func openPeer(_ peerId: PeerId) {
        let _ = (context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: peerId))
        |> deliverOnMainQueue).start(next: { peer in
            guard let peer,
                  let nav = sgNav?.controller?.navigationController as? NavigationController else {
                return
            }
            context.sharedContext.navigateToChatController(
                NavigateToChatControllerParams(
                    navigationController: nav,
                    context: context,
                    chatLocation: .peer(peer),
                    useExisting: true
                )
            )
        })
    }

    private func openPost(_ post: ExteraFeedPost) {
        let _ = (context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: post.peerId))
        |> deliverOnMainQueue).start(next: { peer in
            guard let peer,
                  let nav = sgNav?.controller?.navigationController as? NavigationController else {
                return
            }
            context.sharedContext.navigateToChatController(
                NavigateToChatControllerParams(
                    navigationController: nav,
                    context: context,
                    chatLocation: .peer(peer),
                    subject: .message(
                        id: .id(post.messageId),
                        highlight: ChatControllerSubject.MessageHighlight(quote: nil),
                        timecode: nil,
                        setupReply: false
                    ),
                    useExisting: true
                )
            )
        })
    }

    private func formatTime(_ ts: Int32) -> String {
        let df = DateFormatter()
        df.locale = Locale(identifier: "ru_RU")
        df.dateFormat = "d MMM, HH:mm"
        return df.string(from: Date(timeIntervalSince1970: TimeInterval(ts)))
    }
}

// MARK: - Message Details & LRCLIB Lyrics Views

struct ExteraMessageDetailsView: View {
    let payload: ExteraMessageDetailsPayload
    @State private var copied: String?

    var body: some View {
        List {
            Section(header: Text("Идентификаторы")) {
                detailRow("Message ID", "\(payload.messageId)")
                detailRow("Chat ID (Telegram)", "\(payload.peerIdRaw)")
                detailRow("Chat ID (Bot API)", payload.botApiPeerId)
                if let authorId = payload.authorId {
                    detailRow("Author ID", "\(authorId)")
                }
                detailRow("Автор", payload.authorName)
                if let country = payload.authorPhoneCountry {
                    detailRow("Страна номера", country)
                }
                detailRow("Дата и секунды", payload.dateText)
                if let views = payload.views {
                    detailRow("Просмотры", ExteraTextTools.formatCount(views, disableRounding: true))
                }
                if let fwds = payload.forwards {
                    detailRow("Пересылки", ExteraTextTools.formatCount(fwds, disableRounding: true))
                }
            }

            if payload.mediaSummary != nil || payload.platformHint != nil {
                Section(header: Text("Медиа и источник")) {
                    if let media = payload.mediaSummary {
                        detailRow("Вложение", media)
                    }
                    if let platform = payload.platformHint {
                        detailRow("Отправлено с", platform)
                    }
                }
            }

            if let link = payload.privateLink {
                Section(header: Text("Ссылка на сообщение")) {
                    Text(link)
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                    Button(copied == link ? "Скопировано" : "Скопировать ссылку") {
                        UIPasteboard.general.string = link
                        copied = link
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    private func detailRow(_ title: String, _ value: String) -> some View {
        Button {
            UIPasteboard.general.string = value
            copied = value
        } label: {
            HStack {
                Text(title).foregroundColor(.secondary)
                Spacer()
                Text(value)
                    .foregroundColor(.primary)
                    .multilineTextAlignment(.trailing)
            }
        }
    }
}

struct ExteraLyricsView: View {
    let artist: String
    let title: String
    @State private var result: ExteraLyricsResult?
    @State private var loading = true
    @State private var showSynced = true

    var body: some View {
        List {
            Section(header: Text("\(artist.isEmpty ? "Исполнитель" : artist) — \(title)")) {
                if loading {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Поиск текста в LRCLIB…").foregroundColor(.secondary)
                    }
                } else if let result {
                    if result.syncedLyrics != nil && result.plainLyrics != nil {
                        Picker("Формат", selection: $showSynced) {
                            Text("Построчно (LRC)").tag(true)
                            Text("Обычный текст").tag(false)
                        }
                        .pickerStyle(.segmented)
                    }
                    let bodyText = (showSynced ? result.syncedLyrics : result.plainLyrics)
                        ?? result.plainLyrics
                        ?? result.syncedLyrics
                        ?? "Текст пуст"
                    Text(bodyText)
                        .font(.body)
                        .textSelection(.enabled)
                    Button("Скопировать текст") {
                        UIPasteboard.general.string = bodyText
                    }
                } else {
                    Text("Текст для этого трека не найден в LRCLIB.")
                        .foregroundColor(.secondary)
                }
            }
        }
        .listStyle(.insetGrouped)
        .onAppear {
            Task {
                result = await ExteraLyricsEngine.fetch(artist: artist, title: title)
                loading = false
            }
        }
    }
}

// MARK: - Inline Results Settings & Live Playground

struct ExteraInlineResultsSettingsView: View {
    @ObservedObject private var store = ExteraConfigStore.shared
    @State private var playgroundInput = "(1450 * 2 + 100) / 4="
    private let inlineEngine = ExteraInlineEngine()

    var body: some View {
        Form {
            Section(header: Text("Инлайн-вычисления и подсветка (13.4.6)")) {
                Toggle("Подсветка цен, единиц и времени в сообщениях", isOn: $store.preferences.inlineHighlightsEnabled)
                Toggle("Калькулятор и степени (2³, expr=)", isOn: $store.preferences.inlineMathEnabled)
                Toggle("Валюты (Coinbase: USD, EUR, RUB, TON, BTC)", isOn: $store.preferences.inlineCurrencyEnabled)
                Toggle("Единицы измерения (км, °C, ГБ)", isOn: $store.preferences.inlineUnitsEnabled)
                Toggle("Часовые пояса (город или страна)", isOn: $store.preferences.inlineTimeZonesEnabled)
                TextField("Тест: 2³ + 10 или $49.99, 70 кг, 18:00 UTC", text: $playgroundInput)
                if let res = inlineEngine.evaluate(playgroundInput, prefs: store.preferences) {
                    HStack {
                        Image(systemName: res.symbolName).foregroundColor(.blue)
                        Text(res.displayTitle).font(.subheadline.weight(.semibold))
                        Spacer()
                        Text(res.subtitle).font(.caption).foregroundColor(.secondary)
                    }
                }
                let highlights = inlineEngine.extractHighlights(from: playgroundInput)
                ForEach(highlights) { hl in
                    HStack {
                        Image(systemName: hl.symbolName).foregroundColor(.teal)
                        Text(hl.matchedText).font(.subheadline)
                        Spacer()
                        Text(hl.primaryConversion).font(.subheadline.weight(.semibold)).foregroundColor(.teal)
                    }
                }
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

// MARK: - JS Plugins Manager 13.4.6 (Safe Mode Culprit + Independent Analyzer + Catalog + File Import)

struct ExteraPluginsManagerView: View {
    @ObservedObject private var store = ExteraConfigStore.shared
    @ObservedObject private var engine = ExteraJSPluginEngine.shared
    @Environment(\.sgNavigation) private var sgNav
    @State private var showJSFileImporter = false
    @State private var customSource = """
    const __id__ = "custom.zap";
    const __name__ = "Молнии";
    const __icon__ = "⚡️";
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
            if store.preferences.pluginsSafeMode || engine.lastCrashReport != nil {
                Section(header: Text("Безопасный режим")) {
                    VStack(alignment: .leading, spacing: 6) {
                        Label(
                            engine.lastCrashReport != nil
                                ? "Виновник сбоя: \(engine.lastCrashReport!.pluginName)"
                                : "Безопасный режим активен",
                            systemImage: "exclamationmark.shield.fill"
                        )
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.orange)
                        if let reason = engine.lastCrashReport?.reason {
                            Text(reason)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        Text("Список плагинов ниже полностью доступен — можно отключить проблемный плагин и вернуться к работе.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .padding(.vertical, 2)

                    Button("Отключить виновника и выйти из безопасного режима") {
                        engine.disableCulpritAndExitSafeMode()
                    }
                }
            }

            Section(header: Text("Движок и анализатор (13.4.6)")) {
                Toggle("Движок JS-плагинов (JavaScriptCore)", isOn: $store.preferences.pluginsEnabled)
                Toggle("Безопасный режим", isOn: $store.preferences.pluginsSafeMode)
                Toggle("Статический анализ перед установкой", isOn: $store.preferences.pluginsStaticAnalysis)
                HStack {
                    Text("JS SDK / Анализатор")
                    Spacer()
                    Text("v\(ExteraPluginAnalyzer.jsSDKVersion) · v\(ExteraPluginAnalyzer.version)")
                        .font(.caption.monospacedDigit())
                        .foregroundColor(.secondary)
                }
            }

            Section(header: Text("Установленные (\(engine.plugins.filter(\.isInstalled).count))")) {
                ForEach(engine.plugins.filter(\.isInstalled)) { plugin in
                    HStack(spacing: 10) {
                        Text(plugin.icon).font(.title3)
                        Button {
                            sgNav?.push(title: plugin.name) { ExteraSinglePluginSettingsView(plugin: plugin) }
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(plugin.name) v\(plugin.version)")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(.primary)
                                Text(plugin.description)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                    .lineLimit(2)
                            }
                        }
                        .buttonStyle(.plain)
                        Spacer()
                        Toggle("", isOn: Binding(
                            get: { plugin.isEnabled },
                            set: { engine.setEnabled(id: plugin.id, enabled: $0) }
                        ))
                        .labelsHidden()
                    }
                    .padding(.vertical, 2)
                }
                .onDelete { offsets in
                    let installed = engine.plugins.filter(\.isInstalled)
                    for idx in offsets {
                        let target = installed[idx]
                        if !target.isBuiltIn {
                            engine.removeCustom(id: target.id)
                        }
                    }
                }
            }

            let catalog = engine.plugins.filter { !$0.isInstalled }
            Section(header: Text("Каталог плагинов")) {
                Button {
                    if let url = URL(string: ExteraJSPluginEngine.repoChannelURL) {
                        UIApplication.shared.open(url, options: [:], completionHandler: nil)
                    }
                } label: {
                    Label("Подписаться на канал репозитория (@exteraPlugins)", systemImage: "paperplane.circle.fill")
                }

                ForEach(catalog) { plugin in
                    HStack(spacing: 10) {
                        Text(plugin.icon).font(.title3)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(plugin.name).font(.subheadline.weight(.semibold))
                            Text(plugin.description).font(.caption).foregroundColor(.secondary)
                            HStack(spacing: 8) {
                                Label(ExteraTextTools.formatCount(plugin.viewsCount, disableRounding: false), systemImage: "eye")
                                Text(plugin.author)
                            }
                            .font(.caption2)
                            .foregroundColor(.secondary)
                        }
                        Spacer()
                        Button("Ставить") {
                            engine.installBuiltIn(id: plugin.id)
                        }
                    }
                }
            }

            Section(header: Text("Установить свой JS-плагин")) {
                Button {
                    showJSFileImporter = true
                } label: {
                    Label("Импортировать файл .js из Файлов", systemImage: "doc.badge.plus")
                }

                TextEditor(text: $customSource)
                    .font(.system(.caption, design: .monospaced))
                    .frame(minHeight: 150)

                Button("Проверить анализатором v\(ExteraPluginAnalyzer.version)") {
                    analysisReport = engine.analyzeSecurity(sourceCode: customSource)
                }

                if let report = analysisReport {
                    HStack {
                        Text("Уровень риска")
                        Spacer()
                        Text(report.riskLevel.title)
                            .font(.caption.weight(.semibold))
                            .foregroundColor(report.riskLevel == .safe ? .green : (report.riskLevel == .moderate ? .orange : .red))
                    }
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
                    case .success(let p): statusMsg = "Установлен: \(p.icon) \(p.name)"
                    case .failure(let err): statusMsg = "Ошибка: \(err.localizedDescription)"
                    }
                }
                if let statusMsg {
                    Text(statusMsg).font(.caption).foregroundColor(.secondary)
                }
            }

            if !engine.logs.isEmpty {
                Section(header: Text("Журнал плагинов")) {
                    ForEach(engine.logs.prefix(12)) { entry in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.pluginId)
                                .font(.caption2.weight(.semibold))
                                .foregroundColor(entry.isError ? .red : .secondary)
                            Text(entry.message)
                                .font(.caption)
                                .foregroundColor(entry.isError ? .red : .primary)
                        }
                    }
                }
            }
        }
        .fileImporter(
            isPresented: $showJSFileImporter,
            allowedContentTypes: [.javaScript, .plainText, .sourceCode],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                if let text = try? String(contentsOf: url, encoding: .utf8) {
                    customSource = text
                    analysisReport = engine.analyzeSecurity(sourceCode: text)
                    statusMsg = "Загружен файл \(url.lastPathComponent) — проверьте отчёт и нажмите «Установить»"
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
