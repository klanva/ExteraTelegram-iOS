import Foundation
import SwiftUI
import UIKit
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
    initialPrompt: String? = nil,
    insertReply: ((String) -> Void)? = nil
) -> ViewController {
    return SGSwiftUIController(
        title: "ИИ exteraGram",
        presentationData: presentationData,
        presentationDataSignal: presentationDataSignal
    ) {
        ExteraAIChatView(initialPrompt: initialPrompt, insertReply: insertReply)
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
    @State private var didRoute = false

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
                navRow(title: "Основные", subtitle: "Перевод, загрузка, профиль и архив", icon: "gearshape.fill", color: .gray) {
                    sgNav?.push(title: "Основные") { ExteraGeneralSettingsView() }
                }
                navRow(title: "Внешний вид", subtitle: "Аватарки, папки и вкладки", icon: "paintbrush.fill", color: .blue) {
                    sgNav?.push(title: "Внешний вид") { ExteraAppearanceSettingsView() }
                }
                navRow(title: "Чаты", subtitle: "Сообщения, реакции и медиа", icon: "bubble.left.and.bubble.right.fill", color: .green) {
                    sgNav?.push(title: "Чаты") { ExteraChatsSettingsView() }
                }
            }

            Section(header: Text("Инструменты")) {
                if let context {
                    navRow(title: "Лента постов каналов", subtitle: "Категории, непрочитанные и реакции", icon: "newspaper.fill", color: .indigo) {
                        sgNav?.push(title: "Лента каналов") { ExteraChannelFeedView(context: context) }
                    }
                }
                navRow(title: "ИИ-чат и роли", subtitle: "\(store.preferences.aiProvider.title) · \(store.preferences.aiModel)", icon: "sparkles", color: .purple) {
                    sgNav?.push(title: "ИИ exteraGram") { ExteraAIChatView(initialPrompt: nil) }
                }
                navRow(title: "Результаты вычислений", subtitle: "Калькулятор =, степени 2³, валюты TON/USD, часовые пояса", icon: "function", color: .teal) {
                    sgNav?.push(title: "Инлайн-вычисления") { ExteraInlineResultsSettingsView() }
                }
                navRow(title: "Виджеты Pill Stack", subtitle: "Погода, курсы и любые JSON API", icon: "capsule.fill", color: .cyan) {
                    sgNav?.push(title: "Pill Stack") { ExteraPillStackEditorView() }
                }
                navRow(title: "Плагины", subtitle: store.preferences.pluginsSafeMode || !store.preferences.pluginsEnabled ? "Приостановлены" : "Активно: \(pluginEngine.plugins.filter { $0.isInstalled && $0.isEnabled }.count) · Журнал", icon: "puzzlepiece.extension.fill", color: .orange) {
                    sgNav?.push(title: "Плагины JS") { ExteraPluginsManagerView() }
                }
            }

            Section(header: Text("Уведомления на iPhone")) {
                navRow(title: "Сервер уведомлений", subtitle: "Настройка Bark и Linux", icon: "antenna.radiowaves.left.and.right", color: .mint) {
                    sgNav?.push(title: "Сервер уведомлений") { ExteraPushRelaySetupView() }
                }
            }

            Section(header: Text("Резервная копия настроек")) {
                Button("Скопировать настройки без ключей ИИ и Bark") {
                    if let json = store.exportJSON() {
                        UIPasteboard.general.string = json
                        statusMessage = "JSON-бэкап скопирован"
                    }
                }
                Button("Импорт настроек из буфера") {
                    if let text = UIPasteboard.general.string, store.importJSON(text) {
                        pluginEngine.reload()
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
                    Text("exteraGram · Telegram 13.2.1")
                        .font(.footnote.weight(.semibold))
                    Text("Дополнительные настройки и инструменты для iPhone.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
        .listStyle(.insetGrouped)
        .onAppear {
            guard !didRoute else { return }
            if store.preferences.pillStackEnabled {
                Task { await pillEngine.refreshAll(prefs: store.preferences) }
            }
            didRoute = true
            if let section = initialSection {
                switch section {
                case "general": sgNav?.push(title: "Основные") { ExteraGeneralSettingsView() }
                case "appearance", "avatarCorners": sgNav?.push(title: "Внешний вид") { ExteraAppearanceSettingsView() }
                case "chats": sgNav?.push(title: "Чаты") { ExteraChatsSettingsView() }
                case "feed":
                    if let context {
                        sgNav?.push(title: "Лента каналов") { ExteraChannelFeedView(context: context) }
                    }
                case "ai": sgNav?.push(title: "ИИ exteraGram") { ExteraAIChatView(initialPrompt: nil) }
                case "plugins": sgNav?.push(title: "Плагины JS") { ExteraPluginsManagerView() }
                case "pills": sgNav?.push(title: "Pill Stack") { ExteraPillStackEditorView() }
                case "relay": sgNav?.push(title: "Сервер уведомлений") { ExteraPushRelaySetupView() }
                case "inlineMathResult", "inlineTimeZones": sgNav?.push(title: "Инлайн-вычисления") { ExteraInlineResultsSettingsView() }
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
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Image(systemName: "chevron.forward")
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
            Section(header: Text("Перевод сообщений (без Premium)")) {
                Picker("Сервис перевода", selection: $sg.translationBackend) {
                    Text("Yandex").tag(SGSimpleSettings.TranslationBackend.yandex)
                    Text("Google (GTranslate)").tag(SGSimpleSettings.TranslationBackend.gtranslate)
                    Text("Apple").tag(SGSimpleSettings.TranslationBackend.system)
                    Text("Telegram").tag(SGSimpleSettings.TranslationBackend.default)
                }
                Toggle("Кнопка быстрого перевода в чате", isOn: $sg.quickTranslateButton)
                Toggle("Расшифровка голосовых через Apple", isOn: $sg.transcriptionApple)
            }

            Section(header: Text("Основные")) {
                Toggle("Показывать точные числа", isOn: $store.preferences.disableNumberRounding)
                Toggle("Время с секундами", isOn: $sg.secondsInMessages)
                Toggle("Вибрация в приложении", isOn: $store.preferences.inAppVibration)
                Toggle("Фильтр «Zalgo» в сообщениях", isOn: $store.preferences.filterZalgoEnabled)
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
                            .accessibilityLabel("Закругление аватарок")
                            .accessibilityValue(store.preferences.avatarCorners >= 27.5 ? "Круг" : "\(Int(store.preferences.avatarCorners)) из 28")
                    }
                }
                .padding(.vertical, 4)
                Toggle("Единое закругление (форумы как чаты)", isOn: $store.preferences.singleCornerRadius)
            }

            Section(header: Text("Список чатов")) {
                Toggle("Принудительный снег", isOn: $sg.forceSnow)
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
                Toggle("Мини-аватарки отправителей", isOn: $store.preferences.showSenderAvatars)
                    .disabled(sg.compactChatList)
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
                        .accessibilityLabel("Размер стикеров")
                        .accessibilityValue("\(Int(sg.stickerSize))%")
                }
                Toggle("Показывать время на стикерах", isOn: $sg.stickerTimestamp)
                Picker("Форма стикеров", selection: $store.preferences.stickerShape) {
                    Text("Прямоугольная").tag(0)
                    Text("Закруглённая").tag(1)
                    Text("Сообщение").tag(2)
                }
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
                Toggle("Убрать хвостик у сообщений", isOn: $store.preferences.removeMessageTail)
                Toggle("Заменить «изменено» иконкой ✎", isOn: $store.preferences.replaceEditedWithIcon)
                Toggle("Показывать число пересылок (↪)", isOn: $store.preferences.showForwardsCount)
                Toggle("Скрыть боковую кнопку «Поделиться»", isOn: $store.preferences.hideShareButton)
            }

            Section(header: Text("Меню сообщения exteraGram")) {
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
                        .accessibilityLabel("Качество фото")
                        .accessibilityValue("\(Int(sg.outgoingPhotoQuality))%")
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

// MARK: - Live Channel Feed (exteraGram Feed from Postbox)

struct ExteraChannelFeedView: View {
    private let context: AccountContext?
    private let screenshotPosts: [ExteraFeedPost]?

    init(context: AccountContext) {
        self.context = context
        self.screenshotPosts = nil
    }

    #if EXTERA_SCREENSHOT_CAPTURE && targetEnvironment(simulator)
    init(screenshotPosts: [ExteraFeedPost]) {
        self.context = nil
        self.screenshotPosts = screenshotPosts
        self._posts = State(initialValue: screenshotPosts)
        self._isLoading = State(initialValue: false)
    }
    #endif
    @Environment(\.sgNavigation) private var sgNav
    @State private var posts: [ExteraFeedPost] = []
    @State private var isLoading = true
    @State private var filterQuery = ""
    @State private var unreadOnly = false
    @State private var categories: [ExteraFeedCategory] = []
    @State private var selectedID: UUID?
    @State private var editor: ExteraFeedCategory?
    @State private var loadTask = MetaDisposable()
    @State private var reacting = false
    @ObservedObject private var store = ExteraConfigStore.shared

    private var selected: ExteraFeedCategory? {
        categories.first { $0.id == selectedID }
    }

    private var channels: [Int64: String] {
        Dictionary(posts.map { ($0.peerId.toInt64(), $0.channelTitle) }, uniquingKeysWith: { first, _ in first })
    }

    private var filteredPosts: [ExteraFeedPost] {
        let q = filterQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let category = selected
        return posts.filter { post in
            if let category {
                guard category.matches(post.peerId.toInt64(), unread: post.isUnread, unreadOnly: unreadOnly) else { return false }
            } else if unreadOnly && !post.isUnread { return false }
            return q.isEmpty || post.channelTitle.localizedCaseInsensitiveContains(q)
                || post.text.localizedCaseInsensitiveContains(q)
                || post.channelUsername.map { ("@" + $0).localizedCaseInsensitiveContains(q) } == true
        }
    }

    var body: some View {
        let visible = filteredPosts
        return List {
            Section {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundColor(.secondary).accessibilityHidden(true)
                    TextField("Канал, @имя или текст", text: $filterQuery)
                        .autocorrectionDisabled(true)
                    if !filterQuery.isEmpty {
                        Button { filterQuery = "" } label: { Image(systemName: "xmark.circle.fill") }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Очистить поиск")
                    }
                }
                HStack {
                    Menu {
                        Picker("Категория", selection: $selectedID) {
                            Text("Все каналы").tag(nil as UUID?)
                            ForEach(categories) { category in
                                Text(category.name).tag(Optional(category.id))
                            }
                        }
                        Divider()
                        Button("Создать категорию") { editor = ExteraFeedCategory(name: "", channels: []) }
                            .disabled(posts.isEmpty)
                        if let selected {
                            Button("Изменить категорию") { editor = selected }
                        }
                    } label: {
                        Label(selected?.name ?? "Все каналы", systemImage: "line.3.horizontal.decrease.circle")
                            .frame(minHeight: 44)
                    }
                    Spacer()
                    if isLoading {
                        ProgressView().accessibilityLabel("Обновление ленты")
                    } else {
                        Button { reload() } label: {
                            Image(systemName: "arrow.clockwise").frame(width: 44, height: 44)
                        }.accessibilityLabel("Обновить ленту")
                    }
                }
                .buttonStyle(.borderless)
                Toggle("Только непрочитанные", isOn: $unreadOnly)
            }
            if !isLoading && visible.isEmpty {
                Section {
                    Text(posts.isEmpty ? "В кэше нет постов. Откройте каналы в Telegram и обновите ленту." : "По этим условиям постов нет.")
                        .foregroundColor(.secondary)
                    if unreadOnly || selectedID != nil || !filterQuery.isEmpty {
                        Button("Сбросить фильтры") { unreadOnly = false; selectedID = nil; filterQuery = "" }
                    }
                }
            } else if !visible.isEmpty {
                Section(header: Text("Каналов: \(Set(visible.map(\.peerId)).count) · Постов: \(visible.count)")) {
                    ForEach(visible) { post in
                        postRow(post)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .onAppear {
            if let context {
                categories = ExteraFeedCategory.load(for: context.account.peerId.toInt64())
            }
            reload()
        }
        .onDisappear { loadTask.set(nil) }
        .sheet(item: $editor) { category in
            ExteraCategoryEditor(category: category, channels: channels,
                existing: categories.contains { $0.id == category.id }) { change in
                if let change {
                    if let index = categories.firstIndex(where: { $0.id == change.id }) {
                        categories[index] = change
                    } else {
                        categories.append(change)
                    }
                } else {
                    categories.removeAll { $0.id == category.id }
                }
                selectedID = change?.id
                if let context {
                    ExteraFeedCategory.save(categories, for: context.account.peerId.toInt64())
                }
                editor = nil
            }
        }
    }

    private func postRow(_ post: ExteraFeedPost) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Button { openPost(post) } label: {
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        if post.isUnread {
                            Circle().fill(Color.accentColor).frame(width: 8, height: 8)
                                .accessibilityLabel("Не прочитано")
                        }
                        Text(post.channelTitle).font(.headline).foregroundColor(.accentColor)
                    }
                    Text(post.text).font(.body).foregroundColor(.primary).lineLimit(6)
                    Text(Date(timeIntervalSince1970: TimeInterval(post.timestamp)), format: .dateTime.day().month().hour().minute())
                }
                .font(.subheadline)
                .foregroundColor(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityHint("Открыть пост в канале")
            HStack(spacing: 12) {
                if post.hasMedia { Image(systemName: "photo").accessibilityLabel("Медиа") }
                if let views = post.viewCount {
                    Label(ExteraTextTools.formatCount(views, disableRounding: store.preferences.disableNumberRounding), systemImage: "eye")
                        .accessibilityLabel("Просмотров: \(views)")
                }
                if store.preferences.showForwardsCount, let count = post.forwardCount, count > 0 {
                    Label("\(count)", systemImage: "arrowshape.turn.up.right").accessibilityLabel("Пересылок: \(count)")
                }
                Spacer()
                if !store.preferences.hideReactionsChannels && !post.choices.isEmpty {
                    reactionMenu(post)
                }
            }
            .font(.caption)
            .foregroundColor(.secondary)
        }.padding(.vertical, 4)
    }

    private func reactionMenu(_ post: ExteraFeedPost) -> some View {
        Menu {
            ForEach(post.choices, id: \.self) { emoji in
                let current = post.reactions.first { $0.value == .builtin(emoji) }
                Button {
                    guard let context, !reacting else { return }
                    reacting = true
                    let _ = (ExteraChannelFeedLoader.toggleReaction(context: context, post: post, emoji: emoji)
                    |> deliverOnMainQueue).start(completed: {
                        reacting = false
                        reload()
                    })
                } label: {
                    if current?.isSelected == true {
                        Label("Убрать \(emoji) · \(current?.count ?? 0)", systemImage: "checkmark")
                    } else {
                        Text("\(emoji) · \(current?.count ?? 0)")
                    }
                }
            }
        } label: {
            let selected = post.reactions.first { $0.isSelected }
            if let selected, case let .builtin(emoji) = selected.value {
                Text("\(emoji) \(selected.count)").frame(minWidth: 44, minHeight: 44)
            } else {
                Image(systemName: "face.smiling").frame(width: 44, height: 44)
            }
        }
        .buttonStyle(.borderless)
        .disabled(reacting || isLoading)
        .accessibilityLabel("Реакции на пост")
    }

    private func reload() {
        guard let context else {
            posts = screenshotPosts ?? []
            isLoading = false
            return
        }
        isLoading = true
        loadTask.set((ExteraChannelFeedLoader.loadFeed(context: context)
        |> deliverOnMainQueue).start(next: { loaded in
            posts = loaded
            isLoading = false
        }))
    }

    private func openPost(_ post: ExteraFeedPost) {
        guard let context else { return }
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

}

private struct ExteraCategoryEditor: View {
    @State var category: ExteraFeedCategory
    let channels: [Int64: String]
    let existing: Bool
    let save: (ExteraFeedCategory?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var confirmDelete = false

    var body: some View {
        NavigationView {
            Form {
                TextField("Название категории", text: $category.name)
                Section(header: Text("Выбрано: \(category.channels.count)")) {
                    TextField("Найти канал", text: $query)
                    ForEach(channels.keys.sorted { (channels[$0] ?? "") < (channels[$1] ?? "") }, id: \.self) { id in
                        if let name = channels[id], query.isEmpty || name.localizedCaseInsensitiveContains(query) {
                            Toggle(name, isOn: Binding(get: { category.channels.contains(id) }, set: { enabled in
                                if enabled { category.channels.insert(id) } else { category.channels.remove(id) }
                            }))
                        }
                    }
                }
                if existing {
                    Button("Удалить категорию", role: .destructive) { confirmDelete = true }
                        .confirmationDialog("Удалить только категорию?", isPresented: $confirmDelete) {
                            Button("Удалить", role: .destructive) { save(nil) }
                        }
                }
            }
            .navigationTitle(existing ? "Категория" : "Новая категория")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") {
                        category.name = category.name.trimmingCharacters(in: .whitespacesAndNewlines)
                        save(category)
                    }
                    .disabled(category.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || category.channels.isEmpty)
                }
            }
        }
        .navigationViewStyle(.stack)
    }
}

// MARK: - Message details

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
            Section(header: Text("Вычисления"), footer: Text("В чате или подписи введите 2³ + 5= и нажмите пробел. Результат появится в конце строки. Курсы валют встроенные и могут устареть.")) {
                Toggle("Калькулятор и степени", isOn: $store.preferences.inlineMathEnabled)
                Toggle("Валюты (USD, EUR, RUB, TON, GRAM)", isOn: $store.preferences.inlineCurrencyEnabled)
                Toggle("Единицы измерения (км, °C, ГБ)", isOn: $store.preferences.inlineUnitsEnabled)
                Toggle("Часовые пояса (город или страна)", isOn: $store.preferences.inlineTimeZonesEnabled)
            }
            Section("Проверить выражение") {
                TextField("2³ + 10 или 50 usd to rub", text: $playgroundInput)
                    .autocorrectionDisabled(true)
                if let res = inlineEngine.evaluate(playgroundInput, prefs: store.preferences) {
                    HStack {
                        Image(systemName: res.symbolName).foregroundColor(.blue)
                        Text(res.displayTitle).font(.subheadline.weight(.semibold))
                        Spacer()
                        Text(res.subtitle).font(.caption).foregroundColor(.secondary)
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
    var insertReply: ((String) -> Void)? = nil
    @Environment(\.sgNavigation) private var sgNav
    @State private var didPrefill = false
    @ObservedObject private var store = ExteraConfigStore.shared
    @ObservedObject private var ai = ExteraAIEngine.shared
    @State private var prompt: String = ""
    @State private var showProviderConfig = false
    @State private var confirmClearHistory = false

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
                                    guard store.preferences.aiProvider != newProv else { return }
                                    store.preferences.aiApiKey = ""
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
                        if ai.hasOlderHistory {
                            Button("Показать предыдущие сообщения") { ai.loadOlderHistory() }
                        }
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
                                if let insertReply, item.role == "assistant" {
                                    Button("Добавить в черновик") {
                                        insertReply(item.text)
                                        sgNav?.dismiss()
                                    }
                                }
                            }
                        }
                        Button("Очистить историю", role: .destructive) { confirmClearHistory = true }
                            .confirmationDialog("Удалить всю историю ИИ на устройстве?", isPresented: $confirmClearHistory, titleVisibility: .visible) {
                                Button("Удалить", role: .destructive) { ai.clearHistory() }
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
                .accessibilityLabel("Отправить запрос")
                .disabled(ai.isGenerating || store.preferences.aiApiKey.isEmpty || prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(12)
            .background(Color(.systemGroupedBackground))
        }
        .onDisappear { ai.releaseOlderHistory() }
        .onAppear {
            guard !didPrefill else { return }
            didPrefill = true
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
    @State private var installing = false
    @State private var showImport = false
    @State private var confirmInstall = false
    @State private var preview = "/shrug"
    @State private var output: String?
    @State private var showLogs = false
    @State private var errorsOnly = false

    private var active: Bool { store.preferences.pluginsEnabled && !store.preferences.pluginsSafeMode }

    var body: some View {
        Form {
            Section(footer: Text("Нажмите ⚡️ в панели ввода для обработки обычного текста. Отправка остаётся за вами. Безопасный режим приостанавливает все плагины.")) {
                Toggle("Плагины", isOn: $store.preferences.pluginsEnabled)
                Toggle("Безопасный режим", isOn: $store.preferences.pluginsSafeMode)
            }
            Section("Установленные") {
                ForEach(engine.plugins.filter(\.isInstalled)) { plugin in
                    ExteraPluginRow(plugin: plugin, active: active)
                }
            }
            Section("Проверить без отправки") {
                TextField("Команда или текст", text: $preview)
                    .autocorrectionDisabled(true)
                    .onChange(of: preview) { _ in output = nil }
                Button {
                    let original = preview
                    Task {
                        let value = await engine.transformOutgoingText(original)
                        if original == preview { output = value }
                    }
                } label: {
                    if engine.isRunning { ProgressView("Обработка…") } else { Label("Выполнить", systemImage: "bolt") }
                }
                .disabled(!active || engine.isRunning || preview.isEmpty)
                if let output { Text(output).textSelection(.enabled) }
            }
            Section {
                DisclosureGroup("Журнал · \(engine.logs.count)", isExpanded: $showLogs) {
                    Toggle("Только ошибки", isOn: $errorsOnly)
                    ForEach(engine.logs.filter { !errorsOnly || $0.isError }) { entry in
                        VStack(alignment: .leading, spacing: 4) {
                            Label(entry.pluginId, systemImage: entry.isError ? "exclamationmark.triangle" : "puzzlepiece")
                                .font(.subheadline.weight(.semibold))
                            Text(entry.message)
                            HStack {
                                Text(entry.date, style: .time)
                                if let ms = entry.milliseconds { Text("\(ms) мс") }
                            }.monospacedDigit().foregroundColor(.secondary)
                        }.font(.footnote)
                    }
                    Text("Последние 60 событий текущего сеанса. Текст сообщений и ответы скриптов не записываются.")
                        .font(.footnote).foregroundColor(.secondary)
                    Button("Очистить журнал", role: .destructive) { engine.clearLogs() }
                        .disabled(engine.logs.isEmpty)
                }
            }
            catalog
            installation
        }
    }

    private var catalog: some View {
        Section("Каталог") {
            ForEach(engine.plugins.filter { !$0.isInstalled }) { plugin in
                VStack(alignment: .leading, spacing: 5) {
                    Text(plugin.name).font(.headline)
                    Text(plugin.description).font(.subheadline).foregroundColor(.secondary)
                    Button("Установить") { engine.installBuiltIn(id: plugin.id) }
                        .buttonStyle(.borderless)
                }
            }
        }
    }

    private var installation: some View {
        Section {
            DisclosureGroup("Свой плагин JavaScript", isExpanded: $showImport) {
                TextEditor(text: $customSource)
                    .font(.system(.caption, design: .monospaced))
                    .autocorrectionDisabled(true)
                    .textInputAutocapitalization(.never)
                    .frame(minHeight: 160)
                    .disabled(installing)
                    .onChange(of: customSource) { _ in analysisReport = nil; statusMsg = nil }
                Button("Проверить код") { analysisReport = engine.analyzeSecurity(sourceCode: customSource) }
                    .disabled(installing || customSource.utf8.count > 65536)
                if customSource.utf8.count > 65536 { Text("Максимум 64 КБ").foregroundColor(.secondary) }
                if let report = analysisReport {
                    ForEach(report.capabilities, id: \.self) { cap in Label(cap, systemImage: "info.circle") }
                    ForEach(report.warnings, id: \.self) { warning in Label(warning, systemImage: "exclamationmark.triangle") }
                    Button("Установить выключенным") { confirmInstall = true }
                        .disabled(installing)
                        .confirmationDialog("Установить плагин?", isPresented: $confirmInstall, titleVisibility: .visible) {
                            Button("Установить") {
                                installing = true
                                let source = customSource
                                Task {
                                    switch await engine.installCustom(sourceCode: source, confirmed: true) {
                                    case .success(let plugin): statusMsg = "Установлен «\(plugin.name)». Включите его в списке выше."
                                    case .failure(let error): statusMsg = error.localizedDescription
                                    }
                                    installing = false
                                }
                            }
                        } message: {
                            Text("Проверка кода не гарантирует безопасность. Включённый плагин получит черновик при нажатии ⚡️. Устанавливайте только код из доверенного источника.")
                        }
                }
                if let statusMsg { Text(statusMsg).font(.footnote).foregroundColor(.secondary) }
            }
        }
    }
}

private struct ExteraPluginRow: View {
    let plugin: ExteraJSPlugin
    let active: Bool
    @ObservedObject private var engine = ExteraJSPluginEngine.shared
    @State private var expanded = false
    @State private var remove = false
    @State private var fields: [ExteraPluginSettingItem] = []
    @State private var loading = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(isOn: Binding(get: { plugin.isEnabled }, set: { engine.setEnabled(id: plugin.id, enabled: $0) })) {
                Text(plugin.name).font(.body.weight(.medium))
            }
            Text(plugin.description).font(.subheadline).foregroundColor(.secondary)
            DisclosureGroup("Настройки", isExpanded: $expanded) {
                Text("\(plugin.author) · \(plugin.version)").font(.caption).foregroundColor(.secondary)
                if loading { ProgressView() }
                ForEach(fields) { field in
                    if field.kind == "toggle" {
                        Toggle(field.title, isOn: Binding(get: { value(field) == "true" }, set: { set(field, $0 ? "true" : "false") }))
                    } else if field.kind == "input" {
                        Text(field.title).font(.subheadline)
                        TextField(field.title, text: Binding(get: { value(field) }, set: { set(field, $0) }))
                            .textFieldStyle(.roundedBorder)
                    } else {
                        Text(field.title).font(.headline)
                    }
                    if let subtitle = field.subtitle { Text(subtitle).font(.caption).foregroundColor(.secondary) }
                }
                if !plugin.isBuiltIn {
                    DisclosureGroup("Исходный код") {
                        Text(plugin.sourceCode).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                    }
                }
                Button("Удалить плагин", role: .destructive) { remove = true }
                    .buttonStyle(.borderless)
                    .confirmationDialog("Удалить плагин и его настройки?", isPresented: $remove, titleVisibility: .visible) {
                        Button("Удалить", role: .destructive) { engine.uninstall(id: plugin.id) }
                    }
            }
        }
        .task(id: expanded && active && plugin.isEnabled) {
            fields = []
            loading = expanded && active && plugin.isEnabled
            if loading {
                let schema = await engine.settingsSchema(for: plugin)
                guard !Task.isCancelled else { return }
                fields = schema
                loading = false
            }
        }
    }

    private func value(_ field: ExteraPluginSettingItem) -> String {
        engine.settingValue(pluginId: plugin.id, key: field.key, fallback: field.defaultValue)
    }

    private func set(_ field: ExteraPluginSettingItem, _ value: String) {
        engine.setSettingValue(pluginId: plugin.id, key: field.key, value: value)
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
