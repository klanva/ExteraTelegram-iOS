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

    public static func == (lhs: ExteraFeedPost, rhs: ExteraFeedPost) -> Bool {
        lhs.id == rhs.id && lhs.text == rhs.text && lhs.timestamp == rhs.timestamp
    }
}

public struct ExteraRecommendedChannel: Identifiable, Equatable {
    public var id: Int64 { peerId.toInt64() }
    public let peerId: PeerId
    public let title: String
    public let username: String?
    public let subscribers: Int32
}

public enum ExteraChannelFeedLoader {
    /// Loads Telegram's official recommended channels for the "Новости / Рекомендации" feed mode.
    public static func loadRecommendedChannels(context: AccountContext) -> Signal<[ExteraRecommendedChannel], NoError> {
        let _ = context.engine.peers.requestGlobalRecommendedChannelsIfNeeded().start()
        return context.engine.peers.recommendedChannels(peerId: nil)
        |> take(1)
        |> map { recommended -> [ExteraRecommendedChannel] in
            guard let recommended else { return [] }
            return recommended.channels.map { ch in
                ExteraRecommendedChannel(
                    peerId: ch.peer.id,
                    title: ch.peer.compactDisplayTitle,
                    username: ch.peer.addressName,
                    subscribers: ch.subscribers
                )
            }
        }
    }

    /// Loads latest posts from all broadcast channels directly out of Telegram's Postbox.
    public static func loadFeed(context: AccountContext, maxChannels: Int = 80, postsPerChannel: Int = 4) -> Signal<[ExteraFeedPost], NoError> {
        return context.engine.messages.chatList(group: .root, count: maxChannels)
        |> take(1)
        |> mapToSignal { chatList -> Signal<[ExteraFeedPost], NoError> in
            let channels: [(PeerId, String, String?)] = chatList.items.compactMap { item in
                guard case let .channel(channel) = item.renderedPeer.peer,
                      case .broadcast = channel.info else {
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
                    var collected = 0
                    transaction.scanTopMessages(peerId: peerId, namespace: Namespaces.Message.Cloud, limit: postsPerChannel * 3) { message in
                        if collected >= postsPerChannel {
                            return false
                        }
                        let trimmed = message.text.trimmingCharacters(in: .whitespacesAndNewlines)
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
                                hasMedia: hasMedia
                            )
                        )
                        collected += 1
                        return true
                    }
                }
                return posts.sorted { $0.timestamp > $1.timestamp }
            }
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
            case .json: return "JSON (совместим с Telegram Desktop)"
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
        limit: Int = 300
    ) -> Signal<URL?, NoError> {
        return context.account.postbox.transaction { transaction -> [ExteraExportMessage] in
            var exported: [ExteraExportMessage] = []
            transaction.scanTopMessages(peerId: peerId, namespace: Namespaces.Message.Cloud, limit: limit) { message in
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
            let filename = "exteraGram_\(safeName.isEmpty ? "chat" : safeName).\(format.fileExtension)"
            let outURL = FileManager.default.temporaryDirectory.appendingPathComponent(filename)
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
    public let authorPhoneCountry: String?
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
        let phoneCountry: String?
        if let user = message.author as? TelegramUser, let phone = user.phone, !phone.isEmpty {
            phoneCountry = ExteraPhoneCountryResolver.resolve(phone)?.displayLabel
        } else {
            phoneCountry = nil
        }
        return ExteraMessageDetailsPayload(
            messageId: message.id.id,
            peerIdRaw: rawId,
            botApiPeerId: botApi,
            chatTitle: chatTitle,
            authorName: author,
            authorId: message.author?.id.id._internalGetInt64Value(),
            authorPhoneCountry: phoneCountry,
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
