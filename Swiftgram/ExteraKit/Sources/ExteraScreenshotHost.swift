#if EXTERA_SCREENSHOT_CAPTURE && targetEnvironment(simulator)
import Foundation
import Postbox
import SwiftUI
import TelegramCore
import UIKit

/// Simulator-only entry point. The ordinary account, database and network
/// startup is not used by this screenshot harness.
@MainActor
public enum ExteraScreenshotHost {
    public static func makeController(arguments: [String]) -> UIViewController? {
        guard let marker = arguments.firstIndex(of: "--extera-screenshot"),
              arguments.indices.contains(marker + 1),
              let page = Page(rawValue: arguments[marker + 1]) else {
            return nil
        }

        // The workflow uses a fresh simulator and a separate bundle ID.
        // Never allow the live hub to refresh endpoint-based pills here.
        ExteraConfigStore.shared.preferences.pillStackEnabled = false
        ExteraConfigStore.shared.preferences.customPills = []
        let ready = FileManager.default.temporaryDirectory.appendingPathComponent("extera-screenshot-ready")
        try? FileManager.default.removeItem(at: ready)

        return UIHostingController(rootView: NavigationView {
            content(page)
                .navigationTitle(page.title)
                .onAppear {
                    try? page.rawValue.write(to: ready, atomically: true, encoding: .utf8)
                }
        }.navigationViewStyle(.stack))
    }

    private enum Page: String {
        case feed, hub, general, appearance, plugins, relay, inline, chats
        var title: String {
            switch self {
            case .feed: return "Лента каналов"
            case .hub: return "exteraGram"
            case .general: return "Основные"
            case .appearance: return "Внешний вид"
            case .plugins: return "Плагины JS"
            case .relay: return "Сервер уведомлений"
            case .inline: return "Инлайн-вычисления"
            case .chats: return "Чаты"
            }
        }
    }

    @ViewBuilder
    private static func content(_ page: Page) -> some View {
        switch page {
        case .feed:
            ExteraChannelFeedView(screenshotPosts: fixturePosts)
        case .hub:
            ExteraHubRootView(context: nil, initialSection: nil)
        case .general:
            ExteraGeneralSettingsView()
        case .appearance:
            ExteraAppearanceSettingsView()
        case .plugins:
            ExteraPluginsManagerView()
        case .relay:
            ExteraPushRelaySetupView()
        case .inline:
            ExteraInlineResultsSettingsView()
        case .chats:
            ExteraChatsSettingsView()
        }
    }

    private static var fixturePosts: [ExteraFeedPost] {
        let demo = [
            ("Новости проекта", "Тестовый пост: обновили настройку счётчиков папок и шаг перемотки видео.", 154, 7),
            ("Дизайн iOS", "Пример публикации в ленте. Здесь нет данных реального аккаунта.", 91, 2),
            ("Заметки команды", "Проверяем отображение длинного текста, времени и счётчиков.", 42, 0)
        ]
        return demo.enumerated().map { index, item in
            let peerId = PeerId(namespace: Namespaces.Peer.CloudChannel, id: PeerId.Id._internalFromInt64Value(Int64(index + 1)))
            let id = MessageId(peerId: peerId, namespace: Namespaces.Message.Cloud, id: Int32(index + 1))
            return ExteraFeedPost(
                id: "screenshot-\(index)", peerId: peerId, messageId: id,
                channelTitle: item.0, channelUsername: nil, text: item.1,
                timestamp: 1_797_250_800 - Int32(index * 7200), viewCount: item.2,
                forwardCount: item.3, hasMedia: index == 1, isUnread: index != 1, choices: ["👍", "🔥"]
            )
        }
    }
}
#endif
