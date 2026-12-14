import Foundation
import XCTest
import TelegramCore
import ChatPresentationInterfaceState

final class ChatTextInputMentionTests: XCTestCase {
    private func peer(username: String? = nil, isBot: Bool = false) -> EnginePeer {
        return .user(TelegramUser(
            id: EnginePeer.Id(namespace: Namespaces.Peer.CloudUser, id: EnginePeer.Id.Id._internalFromInt64Value(777001)),
            accessHash: nil, firstName: "Alice", lastName: nil, username: username, phone: nil,
            photo: [], botInfo: isBot ? BotUserInfo(flags: [], inlinePlaceholder: "Search") : nil,
            restrictionInfo: nil, flags: [], emojiStatus: nil, usernames: [], storiesHidden: nil,
            nameColor: nil, backgroundEmojiId: nil, profileColor: nil, profileBackgroundEmojiId: nil,
            subscriberCount: nil, verificationIconFileId: nil))
    }

    func testUsernameHonorsSettingChangesAndNextMention() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let peer = self.peer(username: "alice")
        XCTAssertEqual(chatTextInputMentionText(peer: peer, defaults: defaults)?.string, "@alice, ")
        defaults.set(false, forKey: "extera_addCommaAfterMention")
        XCTAssertEqual(chatTextInputMentionText(peer: peer, defaults: defaults)?.string, "@alice ")
        XCTAssertEqual(chatTextInputMentionText(peer: peer, mentionNext: true, defaults: defaults)?.string, "@alice @")
        defaults.set(true, forKey: "extera_addCommaAfterMention")
        XCTAssertEqual(chatTextInputMentionText(peer: peer, mentionNext: true, defaults: defaults)?.string, "@alice, @")
    }

    func testDisplayNameDoesNotIncludePunctuationInTheEntity() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "extera_addCommaAfterMention")
        let peer = self.peer()
        let mention = try XCTUnwrap(chatTextInputMentionText(peer: peer, mentionNext: true, defaults: defaults))
        XCTAssertEqual(mention.string, "Alice, @")
        var entityRange = NSRange(location: 0, length: 0)
        XCTAssertFalse(mention.attributes(at: 0, effectiveRange: &entityRange).isEmpty)
        XCTAssertEqual(entityRange, NSRange(location: 0, length: 5))
        XCTAssertTrue(mention.attributes(at: 5, effectiveRange: nil).isEmpty)
        defaults.set(false, forKey: "extera_addCommaAfterMention")
        XCTAssertEqual(chatTextInputMentionText(peer: peer, defaults: defaults)?.string, "Alice ")
    }

    func testBotQueryStillStartsAfterASpace() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "extera_addCommaAfterMention")
        XCTAssertEqual(chatTextInputMentionText(peer: self.peer(username: "gif", isBot: true), defaults: defaults)?.string, "@gif ")
        XCTAssertEqual(chatTextInputMentionText(peer: self.peer(isBot: true), defaults: defaults)?.string, "Alice ")
    }
}
