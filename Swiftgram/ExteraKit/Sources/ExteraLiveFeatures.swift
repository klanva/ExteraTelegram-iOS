import Foundation
import UIKit
import AccountContext
import Postbox
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData

// MARK: - Live Telegram Engine Integrations (Channel Feed, Chat Export, Copy Photo, LRCLIB Lyrics, Message Details)

public struct ExteraFeedPost: Identifiable, Equatable {
    public let id: String
    public let peerId: PeerId
    public let messageId: MessageId
    public let channelTitle: String
    public let channelUsername: String?
    public let text: String
    public let timestamp: Int32
    public let viewCount: Int?
    public let forwardCount: Int?
    public let hasMedia: Bool

    var isUnread = false
    var reactions: [MessageReaction] = []
    var choices: [String] = []
}

public enum ExteraChannelFeedLoader {
    private static func choices(_ settings: PeerReactionSettings?, reactions: [MessageReaction]) -> [String] {
        guard let settings else { return [] }
        let allowed: [String]
        switch settings.allowedReactions {
        case .empty: return []
        case .all: allowed = ["👍", "❤️", "🔥", "👏", "😁", "😢", "👎"]
        case let .limited(values):
            allowed = values.compactMap { if case let .builtin(emoji) = $0 { return emoji }; return nil }
        }
        let limitReached = settings.maxReactionCount.map { reactions.count >= Int($0) } ?? false
        return allowed.filter { emoji in
            !limitReached || reactions.contains(where: { $0.value == .builtin(emoji) })
        }
    }

    /// Read only the active account's cached channel history.
    public static func loadFeed(context: AccountContext, maxChannels: Int = 200, postsPerChannel: Int = 6) -> Signal<[ExteraFeedPost], NoError> {
        return context.engine.messages.chatList(group: .root, count: maxChannels)
        |> take(1)
        |> mapToSignal { chatList -> Signal<[ExteraFeedPost], NoError> in
            let channels: [(PeerId, String, String?)] = chatList.items.compactMap { item in
                guard case let .channel(channel) = item.renderedPeer.peer,
                      case .broadcast = channel.info, channel.participationStatus == .member else {
                    return nil
                }
                return (channel.id, channel.title, channel.username)
            }
            guard !channels.isEmpty else {
                return .single([])
            }
            return context.account.postbox.transaction { transaction -> [ExteraFeedPost] in
                var posts: [ExteraFeedPost] = []
                for (peerId, title, username) in channels {
                    let readState = transaction.getCombinedPeerReadState(peerId)
                    let settings = (transaction.getPeerCachedData(peerId: peerId) as? CachedChannelData)?.reactionSettings.knownValue
                    var seenAlbums = Set<Int64>()
                    var collected = 0
                    transaction.scanTopMessages(peerId: peerId, namespace: Namespaces.Message.Cloud, limit: postsPerChannel * 3) { message in
                        if collected >= postsPerChannel {
                            return false
                        }
                        if message.media.contains(where: { $0 is TelegramMediaAction }) { return true }
                        var message = message
                        var caption = message.text
                        if let album = message.groupingKey {
                            guard seenAlbums.insert(album).inserted else { return true }
                            let group = (transaction.getMessageGroup(message.id) ?? []).sorted { $0.id < $1.id }
                            message = group.first ?? message
                            caption = group.first(where: { !$0.text.isEmpty })?.text ?? caption
                        }
                        let reactions = mergedMessageReactions(attributes: message.attributes, isTags: false)?.reactions ?? []
                        let trimmed = caption.trimmingCharacters(in: .whitespacesAndNewlines)
                        let hasMedia = !message.media.isEmpty
                        if trimmed.isEmpty && !hasMedia {
                            return true
                        }
                        var views: Int?
                        var forwards: Int?
                        for attr in message.attributes {
                            if let v = attr as? ViewCountMessageAttribute {
                                views = v.count
                            } else if let f = attr as? ForwardCountMessageAttribute {
                                forwards = f.count
                            }
                        }
                        let body = trimmed.isEmpty ? "Медиапост" : trimmed
                        posts.append(
                            ExteraFeedPost(
                                id: "\(peerId.toInt64())_\(message.id.id)",
                                peerId: peerId,
                                messageId: message.id,
                                channelTitle: title,
                                channelUsername: username,
                                text: body,
                                timestamp: message.timestamp,
                                viewCount: views,
                                forwardCount: forwards,
                                hasMedia: hasMedia,
                                isUnread: message.flags.contains(.Incoming) && readState?.isIncomingMessageIndexRead(message.index) == false,
                                reactions: reactions,
                                choices: choices(settings, reactions: reactions)
                            )
                        )
                        collected += 1
                        return true
                    }
                }
                return posts.sorted { $0.timestamp == $1.timestamp ? $0.id < $1.id : $0.timestamp > $1.timestamp }
            }
        }
    }
    /// Re-read the current selection and permissions before changing it.
    static func toggleReaction(context: AccountContext, post: ExteraFeedPost, emoji: String) -> Signal<Never, NoError> {
        return context.account.postbox.transaction { transaction -> [UpdateMessageReaction]? in
            guard let message = transaction.getMessage(post.messageId),
                  let channel = transaction.getPeer(post.peerId) as? TelegramChannel, channel.participationStatus == .member,
                  let data = transaction.getPeerCachedData(peerId: post.peerId) as? CachedChannelData else { return nil }
            let reactions = mergedMessageReactions(attributes: message.attributes, isTags: false)?.reactions ?? []
            guard choices(data.reactionSettings.knownValue, reactions: reactions).contains(emoji) else { return nil }
            var selected: [UpdateMessageReaction] = []
            var removing = false
            for reaction in reactions where reaction.isSelected {
                switch reaction.value {
                case let .builtin(value):
                    if value == emoji { removing = true } else { selected.append(.builtin(value)) }
                case let .custom(fileId): selected.append(.custom(fileId: fileId, file: nil))
                case .stars: break
                }
            }
            if !removing { selected.append(.builtin(emoji)) }
            return selected
        }
        |> mapToSignal { selection -> Signal<Never, NoError> in
            guard let selection else { return .complete() }
            return updateMessageReactionsInteractively(account: context.account, messageIds: [post.messageId],
                reactions: selection, isLarge: false, storeAsRecentlyUsed: true)
        }
    }
}

public enum ExteraRealChatExporter {
    public enum ExportFormat: String, CaseIterable, Identifiable {
        case html
        case json
        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .html: return "HTML (веб-страница)"
            case .json: return "JSON"
            }
        }
        public var fileExtension: String { rawValue }
    }

    /// Reads real message history from Telegram Postbox and writes a shareable HTML/JSON archive file.
    public static func exportChat(
        context: AccountContext,
        peerId: PeerId,
        chatTitle: String,
        format: ExportFormat,
        limit: Int = 300,
        period: Range<Date>? = nil
    ) -> Signal<URL?, NoError> {
        return context.account.postbox.transaction { transaction -> [ExteraExportMessage] in
            var exported: [ExteraExportMessage] = []
            let cap = max(1, min(3000, limit))
            transaction.scanTopMessages(peerId: peerId, namespace: Namespaces.Message.Cloud, limit: cap) { message in
                guard exported.count < cap else { return false }
                let date = Date(timeIntervalSince1970: TimeInterval(message.timestamp))
                guard period?.contains(date) ?? true, !message.isCopyProtected(), !message.containsSecretMedia else { return true }
                let author = message.author.flatMap(EnginePeer.init)?.compactDisplayTitle ?? chatTitle
                let text = message.text.isEmpty ? (message.media.isEmpty ? "" : "[Медиавложение]") : message.text
                if !text.isEmpty {
                    exported.append(
                        ExteraExportMessage(
                            id: Int64(message.id.id),
                            author: author,
                            date: Date(timeIntervalSince1970: TimeInterval(message.timestamp)),
                            text: text
                        )
                    )
                }
                return true
            }
            return exported.reversed()
        }
        |> map { messages -> URL? in
            guard !messages.isEmpty else { return nil }
            let content: String
            switch format {
            case .html:
                content = ExteraDataExport.renderStandaloneHTML(chatTitle: chatTitle, messages: messages)
            case .json:
                content = ExteraDataExport.renderDesktopJSON(chatTitle: chatTitle, chatId: peerId.toInt64(), messages: messages)
            }
            let safeName = chatTitle
                .components(separatedBy: CharacterSet.alphanumerics.inverted)
                .filter { !$0.isEmpty }
                .prefix(4)
                .joined(separator: "_")
            let filename = "exteraGram_\(safeName.isEmpty ? "chat" : safeName)"
            let outURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "_" + String(filename.prefix(90)) + "." + format.fileExtension)
            do {
                try content.write(to: outURL, atomically: true, encoding: .utf8)
                return outURL
            } catch {
                return nil
            }
        }
    }
}

public enum ExteraMediaTools {
    /// Copies the highest-resolution cached image of a Telegram message directly to the iOS clipboard.
    public static func copyPhotoToClipboard(context: AccountContext, message: Message) -> Signal<Bool, NoError> {
        guard let image = message.media.first(where: { $0 is TelegramMediaImage }) as? TelegramMediaImage,
              let bestRep = image.representations.max(by: { $0.dimensions.width < $1.dimensions.width }) else {
            return .single(false)
        }
        return context.account.postbox.mediaBox.resourceData(bestRep.resource, option: .complete(waitUntilFetchStatus: false))
        |> take(1)
        |> deliverOnMainQueue
        |> map { data -> Bool in
            guard data.complete, let uiImage = UIImage(contentsOfFile: data.path) else {
                return false
            }
            UIPasteboard.general.image = uiImage
            return true
        }
    }

    public static func extractAudioMetadata(from message: Message) -> (artist: String, title: String)? {
        guard let file = message.media.first(where: { $0 is TelegramMediaFile }) as? TelegramMediaFile else {
            return nil
        }
        for attr in file.attributes {
            if case let .Audio(isVoice, _, title, performer, _) = attr, !isVoice {
                let cleanTitle = (title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let cleanArtist = (performer ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if !cleanTitle.isEmpty || !cleanArtist.isEmpty {
                    return (cleanArtist, cleanTitle)
                }
            }
        }
        return nil
    }
}

public struct ExteraMessageDetailsPayload: Equatable {
    public let messageId: Int32
    public let peerIdRaw: Int64
    public let botApiPeerId: String
    public let chatTitle: String
    public let authorName: String
    public let authorId: Int64?
    public let dateText: String
    public let views: Int?
    public let forwards: Int?
    public let mediaSummary: String?
    public let platformHint: String?
    public let privateLink: String?
    public let text: String

    public static func build(from message: Message, chatTitle: String) -> ExteraMessageDetailsPayload {
        let peerId = message.id.peerId
        let rawId = peerId.id._internalGetInt64Value()
        let botApi: String
        let privateLink: String?
        if peerId.namespace == Namespaces.Peer.CloudChannel {
            botApi = "-100\(rawId)"
            privateLink = "https://t.me/c/\(rawId)/\(message.id.id)"
        } else if peerId.namespace == Namespaces.Peer.CloudGroup {
            botApi = "-\(rawId)"
            privateLink = nil
        } else {
            botApi = "\(rawId)"
            privateLink = nil
        }

        let df = DateFormatter()
        df.locale = Locale(identifier: "ru_RU")
        df.dateFormat = "dd.MM.yyyy HH:mm:ss"
        let dateText = df.string(from: Date(timeIntervalSince1970: TimeInterval(message.timestamp)))

        var views: Int?
        var forwards: Int?
        for attr in message.attributes {
            if let v = attr as? ViewCountMessageAttribute {
                views = v.count
            } else if let f = attr as? ForwardCountMessageAttribute {
                forwards = f.count
            }
        }

        var mediaSummary: String?
        var platformHint: String?
        if let img = message.media.first(where: { $0 is TelegramMediaImage }) as? TelegramMediaImage,
           let best = img.representations.max(by: { $0.dimensions.width < $1.dimensions.width }) {
            mediaSummary = "Фото \(best.dimensions.width)×\(best.dimensions.height)"
            platformHint = ExteraTextTools.detectPlatform(fileName: nil, mimeType: "image/jpeg")
        } else if let file = message.media.first(where: { $0 is TelegramMediaFile }) as? TelegramMediaFile {
            let sizeKB = (file.size ?? 0) / 1024
            let fname = file.fileName ?? file.mimeType
            mediaSummary = "\(fname) (\(sizeKB) КБ · \(file.mimeType))"
            platformHint = ExteraTextTools.detectPlatform(fileName: file.fileName, mimeType: file.mimeType)
        }

        let author = message.author.flatMap(EnginePeer.init)?.compactDisplayTitle ?? chatTitle
        return ExteraMessageDetailsPayload(
            messageId: message.id.id,
            peerIdRaw: rawId,
            botApiPeerId: botApi,
            chatTitle: chatTitle,
            authorName: author,
            authorId: message.author?.id.id._internalGetInt64Value(),
            dateText: dateText,
            views: views,
            forwards: forwards,
            mediaSummary: mediaSummary,
            platformHint: platformHint,
            privateLink: privateLink,
            text: message.text
        )
    }
}

public struct ExteraLyricsResult: Equatable {
    public let trackName: String
    public let artistName: String
    public let syncedLyrics: String?
    public let plainLyrics: String?
}

public enum ExteraLyricsEngine {
    public static func fetch(artist: String, title: String) async -> ExteraLyricsResult? {
        var comps = URLComponents(string: "https://lrclib.net/api/get")
        comps?.queryItems = [
            URLQueryItem(name: "artist_name", value: artist),
            URLQueryItem(name: "track_name", value: title)
        ]
        guard let url = comps?.url else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 12
        req.setValue("exteraGram-iOS/13.2.2", forHTTPHeaderField: "User-Agent")
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return nil
            }
            return ExteraLyricsResult(
                trackName: (json["trackName"] as? String) ?? title,
                artistName: (json["artistName"] as? String) ?? artist,
                syncedLyrics: json["syncedLyrics"] as? String,
                plainLyrics: json["plainLyrics"] as? String
            )
        } catch {
            return nil
        }
    }
}
