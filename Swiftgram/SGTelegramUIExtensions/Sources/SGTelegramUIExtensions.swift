import SGDebugUI
import SGSettingsUI
import SGStrings
import UndoUI
import ExteraKit
import TextFormat
//
import AccountContext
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
import ChatInterfaceState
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

let exteraRepeatInCurrentChatMode = "exteraRepeatInCurrentChat"

func exteraRepeatPreview(messages: [EngineRawMessage], state: ChatPresentationInterfaceState) -> ChatInterfaceState? {
    guard let peerId = state.chatLocation.peerId, peerId != state.accountPeerId,
          !state.isNotAccessible, !state.peerIsBlocked, !state.copyProtectionEnabled,
          state.inputTextPanelState.mediaRecordingState == nil,
          canReplyInChat(state, accountPeerId: state.accountPeerId), canSendMessagesToChat(state) else {
        return nil
    }
    switch state.subject {
    case nil, .message:
        break
    default:
        return nil
    }
    if let channel = state.renderedPeer?.peer as? TelegramChannel {
        if case .broadcast = channel.info {
            return nil
        }
        if channel.isMonoForum || (channel.isForum && state.chatLocation.threadId == nil) {
            return nil
        }
    }
    for message in messages {
        if let threadId = state.chatLocation.threadId, message.threadId != threadId {
            return nil
        }
        if message.isCopyProtected() || message.containsSecretMedia || message.adAttribute != nil ||
           message.media.contains(where: { ($0 as? TelegramMediaMap)?.liveBroadcastingTimeout != nil }) {
            return nil
        }
    }
    return state.interfaceState.withStagedRepeat(messages.map(\.id), in: peerId)
}

func exteraAppendContextMenuActions(
    sgActions: inout [ContextMenuItem],
    message: EngineRawMessage,
    repeatMessages: [EngineRawMessage],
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

    let canCopy = !chatPresentationInterfaceState.copyProtectionEnabled && !message.isCopyProtected() && !message.containsSecretMedia
    if canCopy && prefs.showCopyPhotoAction && message.media.contains(where: { $0 is TelegramMediaImage }) {
        sgActions.append(.action(ContextMenuActionItem(text: "Копировать фото", icon: { theme in
            return generateTintedImage(image: UIImage(systemName: "photo.on.rectangle"), color: theme.actionSheet.primaryTextColor)
        }, action: { _, f in
            let _ = ExteraMediaTools.copyPhotoToClipboard(context: context, message: message).start()
            f(.default)
        })))
    }

    if canCopy && prefs.showMessageShotAction {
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

    if canCopy && prefs.showAIAction && !rawText.isEmpty {
        sgActions.append(.action(ContextMenuActionItem(text: "ИИ · Пересказать / Ответить", icon: { theme in
            return generateTintedImage(image: UIImage(systemName: "sparkles"), color: theme.actionSheet.primaryTextColor)
        }, action: { _, f in
            let presentationData = context.sharedContext.currentPresentationData.with { $0 }
            let controller = makeExteraAIChatController(
                presentationData: presentationData,
                presentationDataSignal: context.sharedContext.presentationData,
                initialPrompt: rawText,
                insertReply: chatPresentationInterfaceState.interfaceState.editMessage == nil ? { reply in
                    interfaceInteraction.updateTextInputStateAndMode { current, mode in
                        let fragment = convertMarkdownToAttributes(NSAttributedString(string: reply))
                        let insert = NSMutableAttributedString(string: current.isEmpty ? "" : "\n")
                        insert.append(fragment)
                        let end = NSRange(location: current.content.length, length: 0)
                        return (current.replacingFlatRange(end, with: insert), mode)
                    }
                } : nil
            )
            controllerInteraction.navigationController()?.pushViewController(controller)
            f(.default)
        })))
    }

    if prefs.showRepeatAction, !repeatMessages.isEmpty, exteraRepeatPreview(messages: repeatMessages, state: chatPresentationInterfaceState) != nil {
        sgActions.append(.action(ContextMenuActionItem(text: "Повторить", icon: { theme in
            return generateTintedImage(image: UIImage(systemName: "arrow.2.squarepath"), color: theme.actionSheet.primaryTextColor)
        }, action: { _, f in
            interfaceInteraction.forwardMessages(repeatMessages, exteraRepeatInCurrentChatMode)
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

    if prefs.showExportChatAction && canCopy && message.id.peerId.namespace != Namespaces.Peer.SecretChat {
        sgActions.append(.action(ContextMenuActionItem(text: "Экспорт чата", icon: { theme in
            return generateTintedImage(image: UIImage(systemName: "square.and.arrow.up"), color: theme.actionSheet.primaryTextColor)
        }, action: { _, f in
            let controller = makeExteraExportController(context: context, peerId: message.id.peerId, chatTitle: chatTitle)
            controllerInteraction.navigationController()?.pushViewController(controller)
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
