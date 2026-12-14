import XCTest
import AccountContext
import TelegramCore
@testable import ChatInterfaceState

final class ChatRepeatTests: XCTestCase {
    private let peerId = EnginePeer.Id(namespace: Namespaces.Peer.CloudChannel, id: EnginePeer.Id.Id._internalFromInt64Value(13))

    private func message(_ id: Int32, namespace: EngineMessage.Id.Namespace = Namespaces.Message.Cloud) -> EngineMessage.Id {
        return EngineMessage.Id(peerId: self.peerId, namespace: namespace, id: id)
    }

    func testAlbumIsStagedInOrderWithCaptionsAndAttribution() throws {
        let original = ChatInterfaceState().withUpdatedSilentPosting(true)
        let preview = try XCTUnwrap(original.withStagedRepeat([message(9), message(7), message(9)], in: peerId))
        XCTAssertEqual(preview.forwardMessageIds, [message(7), message(9)])
        XCTAssertEqual(preview.forwardOptionsState?.hideCaptions, false)
        XCTAssertEqual(preview.forwardOptionsState?.hideNames, false)
        XCTAssertTrue(preview.silentPosting)
        XCTAssertNil(original.forwardMessageIds)
    }

    func testUnsuitableSourcesAreRefusedAsAUnit() {
        let state = ChatInterfaceState()
        let otherPeer = EnginePeer.Id(namespace: Namespaces.Peer.CloudChannel, id: EnginePeer.Id.Id._internalFromInt64Value(14))
        XCTAssertNil(state.withStagedRepeat([], in: peerId))
        XCTAssertNil(state.withStagedRepeat([message(1)], in: otherPeer))
        XCTAssertNil(state.withStagedRepeat([message(1), message(2, namespace: Namespaces.Message.Local)], in: peerId))
        XCTAssertNil(state.withStagedRepeat([message(1, namespace: Namespaces.Message.ScheduledCloud)], in: peerId))
    }

    func testRepeatCannotReplaceComposerWork() {
        let empty = ChatInterfaceState()
        let states = [
            empty.withUpdatedComposeInputState(ChatTextInputState(inputText: NSAttributedString(string: "draft"))),
            empty.withUpdatedForwardMessageIds([message(2)]),
            empty.withUpdatedReplyMessageSubject(.init(messageId: message(2), quote: nil, innerSubject: nil)),
            empty.withUpdatedSelectedMessages([message(2)]),
            empty.withUpdatedEditMessage(.init(messageId: message(2), inputState: .init(), disableUrlPreviews: [], inputTextMaxLength: nil, mediaCaptionIsAbove: nil)),
            empty.withUpdatedMediaDraftState(.video(.init(duration: 1.0, frames: [], framesUpdateTimestamp: 0.0, trimRange: nil))),
            empty.withUpdatedPostSuggestionState(.init(editingOriginalMessageId: nil, price: nil, timestamp: nil)),
            empty.withUpdatedSendMessageEffect(1)
        ]
        for state in states {
            XCTAssertNil(state.withStagedRepeat([message(1)], in: peerId))
        }
    }
}
