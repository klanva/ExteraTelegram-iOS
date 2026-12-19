import SGDebugUI
import SGSettingsUI
import SGStrings
import UndoUI
import ExteraKit
//
import AccountContext
import AlertUI
import ContactListUI
import ContextUI
import Display
import Foundation
import OverlayStatusController
import Postbox
import PresentationDataUtils
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import UIKit
import ChatControllerInteraction
import ChatPresentationInterfaceState

func sgHandleInternalUrlRoute(context: AccountContext, parsedUrl: URL, navigationController: NavigationController?) -> Bool {
    guard let path = parsedUrl.pathComponents.last else {
        return false
    }
    switch path {
    case "debug":
        if let debugController = context.sharedContext.makeDebugSettingsController(context: context) {
            navigationController?.pushViewController(debugController)
            return true
        }
    case "sgdebug", "sg_debug":
        navigationController?.pushViewController(sgDebugController(context: context))
        return true
    case "settings":
        navigationController?.pushViewController(sgSettingsController(context: context))
        return true
    case "ios_settings":
        context.sharedContext.applicationBindings.openSettings()
        return true
    case "contacts":
        if let lastViewController = navigationController?.viewControllers.last as? ViewController {
            lastViewController.present(ContactsController(context: context), in: .window(.root), with: ViewControllerPresentationArguments(presentationAnimation: .modalSheet))
        }
        return true
    case "pro", "premium", "buy":
        if context.sharedContext.immediateSGStatus.status > 1 {
            navigationController?.pushViewController(context.sharedContext.makeSGProController(context: context))
        } else if let lastViewController = navigationController?.viewControllers.last as? ViewController {
            if let payWallController = context.sharedContext.makeSGPayWallController(context: context) {
                lastViewController.present(payWallController, in: .window(.root), with: ViewControllerPresentationArguments(presentationAnimation: .modalSheet))
            } else {
                lastViewController.present(context.sharedContext.makeSGUpdateIOSController(), animated: true)
            }
        }
    case "restart":
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        let lang = presentationData.strings.baseLanguageCode
        context.sharedContext.presentGlobalController(
            UndoOverlayController(
                presentationData: presentationData,
                content: .info(title: nil, text: "Common.RestartRequired".i18n(lang), timeout: nil, customUndoText: "Common.RestartNow".i18n(lang)),
                elevatedLayout: false,
                action: { action in if action == .undo { exit(0) }; return true }
            ),
            nil
        )
    case "restore_purchases", "pro_restore", "validate", "restore":
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        let lang = presentationData.strings.baseLanguageCode
        context.sharedContext.presentGlobalController(
            UndoOverlayController(
                presentationData: presentationData,
                content: .info(title: nil, text: "PayWall.Button.Restoring".i18n(lang), timeout: nil, customUndoText: nil),
                elevatedLayout: false,
                action: { _ in return false }
            ),
            nil
        )
        context.sharedContext.SGIAP?.restorePurchases {}
    default:
        break
    }
    return false
}

func sgCanRevealContent(messages: [EngineRawMessage], context: AccountContext, copyProtectionEnabled: Bool) -> Bool {
    guard !copyProtectionEnabled else {
        return false
    }
    for message in messages {
        if message.canRevealContent(contentSettings: context.currentContentSettings.with { $0 }) {
            return true
        }
    }
    return false
}

enum SGContextMenuActionFactory {
    case json(controllerInteraction: ChatControllerInteraction, context: AccountContext)
    case saveToCloud(interfaceInteraction: ChatPanelInterfaceInteraction, selectAll: Bool, isImage: Bool, messages: [EngineRawMessage])
    case hideForwardName(interfaceInteraction: ChatPanelInterfaceInteraction, selectAll: Bool, isImage: Bool, messages: [EngineRawMessage])
}

func sgMakeContextMenuAction(_ action: SGContextMenuActionFactory, chatPresentationInterfaceState: ChatPresentationInterfaceState, message: EngineRawMessage) -> ContextMenuItem {
    switch action {
    case let .json(controllerInteraction, context):
        return .action(ContextMenuActionItem(text: "JSON", icon: { theme in
            return generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/Settings"), color: theme.actionSheet.primaryTextColor)
        }, action: { _, f in
            showMessageJson(controllerInteraction: controllerInteraction, chatPresentationInterfaceState: chatPresentationInterfaceState, message: message, context: context)
            f(.default)
        }))
    case let .saveToCloud(interfaceInteraction, selectAll, isImage, messages):
        return .action(ContextMenuActionItem(text: i18n("ContextMenu.SaveToCloud", chatPresentationInterfaceState.strings.baseLanguageCode), icon: { theme in
            return generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/Fave"), color: theme.actionSheet.primaryTextColor)
        }, action: { _, f in
            interfaceInteraction.forwardMessages(selectAll || isImage ? messages : [message], "forwardMessagesToCloud")
            f(.dismissWithoutContent)
        }))
    case let .hideForwardName(interfaceInteraction, selectAll, isImage, messages):
        return .action(ContextMenuActionItem(text: chatPresentationInterfaceState.strings.NotificationSettings_Stories_CompactHideName, icon: { theme in
            return generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/Forward"), color: theme.actionSheet.primaryTextColor)
        }, action: { _, f in
            interfaceInteraction.forwardMessages(selectAll || isImage ? messages : [message], "forwardMessagesWithNoNames")
            f(.dismissWithoutContent)
        }))
    }
}

func sgMakeSelectFromUserContextMenuAction(context: AccountContext, chatPresentationInterfaceState: ChatPresentationInterfaceState, controllerInteraction: ChatControllerInteraction, interfaceInteraction: ChatPanelInterfaceInteraction, message: EngineRawMessage) -> ContextMenuItem? {
    guard let authorId = message.author?.id else {
        return nil
    }
    return .action(ContextMenuActionItem(text: i18n("ContextMenu.SelectFromUser", chatPresentationInterfaceState.strings.baseLanguageCode), icon: { theme in
        return generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/SelectAll"), color: theme.actionSheet.primaryTextColor)
    }, action: { _, f in
        let progressSignal = Signal<Never, NoError> { _ in
            let overlayController = OverlayStatusController(theme: chatPresentationInterfaceState.theme, type: .loading(cancelled: nil))
            controllerInteraction.presentGlobalOverlayController(overlayController, nil)
            return ActionDisposable { [weak overlayController] in
                Queue.mainQueue().async {
                    overlayController?.dismiss()
                }
            }
        }
        |> runOn(Queue.mainQueue())
        |> delay(0.2, queue: Queue.mainQueue())
        let progressDisposable = progressSignal.start()
        let _ = (context.account.postbox.transaction { transaction -> [MessageId] in
            let limit = 500
            var result: [MessageId] = []
            let needThreadIdFilter: Bool
            let searchThreadId: Int64?
            switch chatPresentationInterfaceState.chatLocation {
            case let .replyThread(replyThreadMessage):
                needThreadIdFilter = true
                searchThreadId = replyThreadMessage.threadId
            default:
                needThreadIdFilter = false
                searchThreadId = nil
            }
            transaction.withAllMessages(peerId: message.id.peerId, reversed: true, { searchMessage in
                if result.count >= limit {
                    return false
                }
                if searchMessage.author?.id == authorId {
                    if needThreadIdFilter && searchMessage.threadId != searchThreadId {
                        return true
                    }
                    if searchMessage.media.contains(where: { $0 is TelegramMediaAction }) {
                        return true
                    }
                    result.append(searchMessage.id)
                }
                return true
            })
            return result
        }
        |> deliverOnMainQueue)
        .start(next: { ids in
            interfaceInteraction.beginMessageSelection(ids, { transition in
                f(.custom(transition))
            })
            Queue.mainQueue().async {
                progressDisposable.dispose()
            }
        }, completed: {
            Queue.mainQueue().async {
                progressDisposable.dispose()
            }
        })
    }))
}

func exteraAppendContextMenuActions(
    sgActions: inout [ContextMenuItem],
    message: EngineRawMessage,
    chatPresentationInterfaceState: ChatPresentationInterfaceState,
    controllerInteraction: ChatControllerInteraction,
    interfaceInteraction: ChatPanelInterfaceInteraction,
    context: AccountContext
) {
    let prefs = ExteraConfigStore.shared.preferences
    let rawText = message.text
    let chatTitle = chatPresentationInterfaceState.renderedPeer?.peer.flatMap(EnginePeer.init)?.compactDisplayTitle
        ?? message.peers[message.id.peerId].flatMap(EnginePeer.init)?.compactDisplayTitle
        ?? "exteraGram"
    let authorName = message.author.flatMap(EnginePeer.init)?.compactDisplayTitle ?? chatTitle
    let messageDate = Date(timeIntervalSince1970: TimeInterval(message.timestamp))

    if prefs.showSaveNoAuthorAction {
        sgActions.append(.action(ContextMenuActionItem(text: "В Избранное без автора", icon: { theme in
            return generateTintedImage(image: UIImage(systemName: "bookmark.fill"), color: theme.actionSheet.primaryTextColor)
        }, action: { _, f in
            interfaceInteraction.forwardMessages([message], "forwardMessagesToCloudWithNoNames")
            f(.dismissWithoutContent)
        })))
    }

    if prefs.inlineHighlightsEnabled && !rawText.isEmpty {
        let highlights = ExteraInlineEngine().extractHighlights(from: rawText)
        if !highlights.isEmpty {
            sgActions.append(.action(ContextMenuActionItem(text: "Пересчитать (\(highlights.count))", icon: { theme in
                return generateTintedImage(image: UIImage(systemName: "arrow.left.arrow.right.circle"), color: theme.actionSheet.primaryTextColor)
            }, action: { _, f in
                let presentationData = context.sharedContext.currentPresentationData.with { $0 }
                let controller = makeExteraHighlightsController(
                    presentationData: presentationData,
                    presentationDataSignal: context.sharedContext.presentationData,
                    highlights: highlights
                )
                controllerInteraction.navigationController()?.pushViewController(controller)
                f(.default)
            })))
        }
    }

    if let settingLink = ExteraTextTools.extractExteraSettingLink(from: rawText) {
        sgActions.append(.action(ContextMenuActionItem(text: settingLink.title, icon: { theme in
            return generateTintedImage(image: UIImage(systemName: "slider.horizontal.3"), color: theme.actionSheet.primaryTextColor)
        }, action: { _, f in
            let presentationData = context.sharedContext.currentPresentationData.with { $0 }
            let controller = makeExteraHubController(
                context: context,
                presentationData: presentationData,
                presentationDataSignal: context.sharedContext.presentationData,
                initialSection: settingLink.key
            )
            controllerInteraction.navigationController()?.pushViewController(controller)
            f(.default)
        })))
    }

    if prefs.pluginsEnabled && !prefs.pluginsSafeMode && !rawText.isEmpty {
        let jsActions = ExteraJSPluginEngine.shared.messageMenuActions(for: rawText)
        for jsAction in jsActions.prefix(3) {
            sgActions.append(.action(ContextMenuActionItem(text: jsAction.title, icon: { theme in
                return generateTintedImage(image: UIImage(systemName: jsAction.icon) ?? UIImage(systemName: "puzzlepiece.extension"), color: theme.actionSheet.primaryTextColor)
            }, action: { _, f in
                if let res = jsAction.resultText, !res.isEmpty {
                    UIPasteboard.general.string = res
                    let presentationData = context.sharedContext.currentPresentationData.with { $0 }
                    context.sharedContext.presentGlobalController(
                        UndoOverlayController(
                            presentationData: presentationData,
                            content: .copy(text: "\(jsAction.pluginName): \(res)"),
                            elevatedLayout: false,
                            action: { _ in return false }
                        ),
                        nil
                    )
                }
                f(.default)
            })))
        }
    }

    if prefs.showDeleteOwnMessagesAction,
       (message.id.peerId.namespace == Namespaces.Peer.CloudGroup || message.id.peerId.namespace == Namespaces.Peer.CloudChannel) {
        let isGroupOrSupergroup: Bool
        if let peer = message.peers[message.id.peerId] as? TelegramChannel, case .broadcast = peer.info {
            isGroupOrSupergroup = false
        } else {
            isGroupOrSupergroup = true
        }
        if isGroupOrSupergroup {
            sgActions.append(.action(ContextMenuActionItem(text: "Удалить все мои сообщения", textColor: .destructive, icon: { theme in
                return generateTintedImage(image: UIImage(systemName: "trash.fill"), color: theme.actionSheet.destructiveActionTextColor)
            }, action: { _, f in
                let myPeerId = context.account.peerId
                let targetPeerId = message.id.peerId
                let needThreadFilter: Bool
                let threadId: Int64?
                switch chatPresentationInterfaceState.chatLocation {
                case let .replyThread(replyThreadMessage):
                    needThreadFilter = true
                    threadId = replyThreadMessage.threadId
                default:
                    needThreadFilter = false
                    threadId = nil
                }
                let _ = (context.account.postbox.transaction { transaction -> [MessageId] in
                    var ids: [MessageId] = []
                    transaction.withAllMessages(peerId: targetPeerId, reversed: true) { m in
                        if ids.count >= 500 { return false }
                        if m.author?.id == myPeerId {
                            if needThreadFilter && m.threadId != threadId { return true }
                            if m.media.contains(where: { $0 is TelegramMediaAction }) { return true }
                            ids.append(m.id)
                        }
                        return true
                    }
                    return ids
                } |> deliverOnMainQueue).start(next: { ids in
                    let presentationData = context.sharedContext.currentPresentationData.with { $0 }
                    guard !ids.isEmpty else {
                        context.sharedContext.presentGlobalController(
                            UndoOverlayController(
                                presentationData: presentationData,
                                content: .info(title: nil, text: "Ваших сообщений в кэше этого чата не найдено", timeout: 2.5, customUndoText: nil),
                                elevatedLayout: false,
                                action: { _ in return false }
                            ),
                            nil
                        )
                        return
                    }
                    let scopeLabel = needThreadFilter ? "этой теме" : "этой группе"
                    let alert = textAlertController(
                        context: context,
                        title: "Удалить все мои сообщения?",
                        text: "Найдено \(ids.count) ваших сообщений в \(scopeLabel). Они будут удалены для всех.",
                        actions: [
                            TextAlertAction(type: .genericAction, title: "Отмена", action: {}),
                            TextAlertAction(type: .destructiveAction, title: "Удалить (\(ids.count))", action: {
                                let _ = context.engine.messages.deleteMessagesInteractively(
                                    messageIds: ids,
                                    type: .forEveryone
                                ).startStandalone()
                            })
                        ]
                    )
                    controllerInteraction.presentController(alert, nil)
                })
                f(.default)
            })))
        }
    }

    if prefs.showCopyPhotoAction && message.media.contains(where: { $0 is TelegramMediaImage }) {
        sgActions.append(.action(ContextMenuActionItem(text: "Копировать фото", icon: { theme in
            return generateTintedImage(image: UIImage(systemName: "photo.on.rectangle"), color: theme.actionSheet.primaryTextColor)
        }, action: { _, f in
            let _ = ExteraMediaTools.copyPhotoToClipboard(context: context, message: message).start()
            f(.default)
        })))
    }

    if prefs.showMessageShotAction {
        sgActions.append(.action(ContextMenuActionItem(text: "Снимок (Message Shot)", icon: { theme in
            return generateTintedImage(image: UIImage(systemName: "camera.viewfinder"), color: theme.actionSheet.primaryTextColor)
        }, action: { _, f in
            let presentationData = context.sharedContext.currentPresentationData.with { $0 }
            let controller = makeExteraMessageShotController(
                presentationData: presentationData,
                presentationDataSignal: context.sharedContext.presentationData,
                author: authorName,
                text: rawText.isEmpty ? "Медиасообщение" : rawText,
                date: messageDate
            )
            controllerInteraction.navigationController()?.pushViewController(controller)
            f(.default)
        })))
    }

    if prefs.showAIAction && !rawText.isEmpty {
        sgActions.append(.action(ContextMenuActionItem(text: "ИИ · Пересказать / Ответить", icon: { theme in
            return generateTintedImage(image: UIImage(systemName: "sparkles"), color: theme.actionSheet.primaryTextColor)
        }, action: { _, f in
            let presentationData = context.sharedContext.currentPresentationData.with { $0 }
            let controller = makeExteraAIChatController(
                presentationData: presentationData,
                presentationDataSignal: context.sharedContext.presentationData,
                initialPrompt: rawText
            )
            controllerInteraction.navigationController()?.pushViewController(controller)
            f(.default)
        })))
    }

    if prefs.showRepeatAction {
        sgActions.append(.action(ContextMenuActionItem(text: "Повторить", icon: { theme in
            return generateTintedImage(image: UIImage(systemName: "arrow.2.squarepath"), color: theme.actionSheet.primaryTextColor)
        }, action: { _, f in
            interfaceInteraction.forwardMessages([message], "forwardMessagesWithNoNames")
            f(.dismissWithoutContent)
        })))
    }

    if prefs.showDetailsAction {
        sgActions.append(.action(ContextMenuActionItem(text: "Детали сообщения", icon: { theme in
            return generateTintedImage(image: UIImage(systemName: "info.circle"), color: theme.actionSheet.primaryTextColor)
        }, action: { _, f in
            let presentationData = context.sharedContext.currentPresentationData.with { $0 }
            let payload = ExteraMessageDetailsPayload.build(from: message, chatTitle: chatTitle)
            let controller = makeExteraMessageDetailsController(
                presentationData: presentationData,
                presentationDataSignal: context.sharedContext.presentationData,
                payload: payload
            )
            controllerInteraction.navigationController()?.pushViewController(controller)
            f(.default)
        })))
    }

    if prefs.showLyricsAction, let audio = ExteraMediaTools.extractAudioMetadata(from: message) {
        sgActions.append(.action(ContextMenuActionItem(text: "Текст песни (LRCLIB)", icon: { theme in
            return generateTintedImage(image: UIImage(systemName: "music.note.list"), color: theme.actionSheet.primaryTextColor)
        }, action: { _, f in
            let presentationData = context.sharedContext.currentPresentationData.with { $0 }
            let controller = makeExteraLyricsController(
                presentationData: presentationData,
                presentationDataSignal: context.sharedContext.presentationData,
                artist: audio.artist,
                title: audio.title
            )
            controllerInteraction.navigationController()?.pushViewController(controller)
            f(.default)
        })))
    }

    if prefs.showExportChatAction {
        sgActions.append(.action(ContextMenuActionItem(text: "Экспорт чата (HTML)", icon: { theme in
            return generateTintedImage(image: UIImage(systemName: "square.and.arrow.up"), color: theme.actionSheet.primaryTextColor)
        }, action: { _, f in
            let _ = (ExteraRealChatExporter.exportChat(
                context: context,
                peerId: message.id.peerId,
                chatTitle: chatTitle,
                format: .html
            ) |> deliverOnMainQueue).start(next: { fileURL in
                guard let fileURL,
                      let rootVC = controllerInteraction.navigationController()?.view.window?.rootViewController else {
                    return
                }
                let share = UIActivityViewController(activityItems: [fileURL], applicationActivities: nil)
                rootVC.present(share, animated: true)
            })
            f(.default)
        })))
    }

    if prefs.hexColorPreviewEnabled {
        let swatches = ExteraTextTools.extractHexColors(from: rawText)
        if !swatches.isEmpty {
            sgActions.append(.action(ContextMenuActionItem(text: "HEX-цвета (\(swatches.count))", icon: { theme in
                return generateTintedImage(image: UIImage(systemName: "paintpalette"), color: theme.actionSheet.primaryTextColor)
            }, action: { _, f in
                let presentationData = context.sharedContext.currentPresentationData.with { $0 }
                let controller = makeExteraHexPreviewController(
                    presentationData: presentationData,
                    presentationDataSignal: context.sharedContext.presentationData,
                    swatches: swatches
                )
                controllerInteraction.navigationController()?.pushViewController(controller)
                f(.default)
            })))
        }
    }

    if prefs.ipInspectorEnabled, let firstIP = ExteraTextTools.extractIPv4Addresses(from: rawText).first {
        sgActions.append(.action(ContextMenuActionItem(text: "Проверить IP \(firstIP)", icon: { theme in
            return generateTintedImage(image: UIImage(systemName: "network"), color: theme.actionSheet.primaryTextColor)
        }, action: { _, f in
            let presentationData = context.sharedContext.currentPresentationData.with { $0 }
            let controller = makeExteraIPInspectorController(
                presentationData: presentationData,
                presentationDataSignal: context.sharedContext.presentationData,
                ipAddress: firstIP
            )
            controllerInteraction.navigationController()?.pushViewController(controller)
            f(.default)
        })))
    }

    if prefs.botReferralGuardEnabled, let referral = ExteraTextTools.extractBotReferral(from: rawText), let cleanURL = URL(string: referral.cleanURL) {
        sgActions.append(.action(ContextMenuActionItem(text: "Открыть без рефералки", icon: { theme in
            return generateTintedImage(image: UIImage(systemName: "link"), color: theme.actionSheet.primaryTextColor)
        }, action: { _, f in
            UIApplication.shared.open(cleanURL, options: [:], completionHandler: nil)
            f(.default)
        })))
    }
}

func sgInsertContextMenu(actions: inout [ContextMenuItem], sgActions: inout [ContextMenuItem], index: Int?, chatPresentationInterfaceState: ChatPresentationInterfaceState) {
    guard !sgActions.isEmpty else {
        return
    }
    if !actions.isEmpty {
        if let index {
            actions.insert(.separator, at: index)
        } else {
            actions.append(.separator)
        }
    }
    var popSGItems: (() -> Void)? = nil
    sgActions.insert(.action(ContextMenuActionItem(text: chatPresentationInterfaceState.strings.Common_Back, icon: { theme in
        return generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/Back"), color: theme.actionSheet.primaryTextColor)
    }, iconPosition: .left, action: { _, _ in
        popSGItems?()
    })), at: 0)
    sgActions.insert(.separator, at: 1)
    let sgItems = sgActions
    let swiftgramSubMenu: ContextMenuItem = .action(ContextMenuActionItem(text: "exteraGram", icon: { theme in
        return generateTintedImage(image: UIImage(systemName: "sparkles"), color: theme.actionSheet.primaryTextColor)
    }, action: { c, _ in
        popSGItems = { [weak c] in
            c?.popItems()
        }
        c?.pushItems(items: .single(ContextController.Items(content: .list(sgItems))))
    }))
    if let index {
        actions.insert(swiftgramSubMenu, at: index + 1)
    } else {
        actions.append(swiftgramSubMenu)
    }
}
