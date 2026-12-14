import Foundation
import XCTest
import TelegramUIPreferences
@testable import ChatListUI

final class ExteraChatListTitleTests: XCTestCase {
    func testMissingTitleModeDoesNotOverrideExplicitChoices() throws {
        let suite = "ExteraChatListTitleTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        XCTAssertEqual(ExteraChatListTitle.mode(in: defaults), 2)
        for mode in 0...3 {
            defaults.set(mode, forKey: "extera_titleTextMode")
            XCTAssertEqual(ExteraChatListTitle.mode(in: defaults), mode)
        }
    }

    func testTitleTracksOnlyTheCurrentPeer() {
        XCTAssertNil(ExteraChatListTitle.text(mode: 0, username: "alice", firstName: "Alice"))
        XCTAssertEqual(ExteraChatListTitle.text(mode: 1, username: "alice", firstName: "Alice"), "exteraGram")
        XCTAssertEqual(ExteraChatListTitle.text(mode: 2, username: "alice", firstName: "Alice"), "alice")
        XCTAssertEqual(ExteraChatListTitle.text(mode: 2, username: nil, firstName: "Bob"), "exteraGram")
        XCTAssertEqual(ExteraChatListTitle.text(mode: 2, username: "", firstName: "Bob"), "exteraGram")
        XCTAssertEqual(ExteraChatListTitle.text(mode: 3, username: nil, firstName: "Bob"), "Bob")
        XCTAssertNil(ExteraChatListTitle.text(mode: 3, username: "alice", firstName: ""))
        XCTAssertNil(ExteraChatListTitle.text(mode: 3, username: nil, firstName: nil))
        XCTAssertNil(ExteraChatListTitle.text(mode: -1, username: "alice", firstName: "Alice"))
    }

    func testPartialLegacyRecordKeepsPresentValues() throws {
        let data = Data(#"{"showProfileId":1,"sendWithReturnKey":1}"#.utf8)
        let saved = try JSONDecoder().decode(SGUISettings.self, from: data)
        XCTAssertTrue(saved.hideStories)
        XCTAssertTrue(saved.showProfileId)
        XCTAssertFalse(saved.warnOnStoriesOpen)
        XCTAssertTrue(saved.sendWithReturnKey)
    }

    func testLegacyProfileChoicesSurviveNewDefaults() throws {
        XCTAssertTrue(SGUISettings.default.hideStories)
        XCTAssertFalse(SGUISettings.default.showProfileId)
        let saved = SGUISettings(hideStories: false, showProfileId: true, warnOnStoriesOpen: true, sendWithReturnKey: true)
        let data = try JSONEncoder().encode(saved)
        XCTAssertEqual(try JSONDecoder().decode(SGUISettings.self, from: data), saved)
    }
}
