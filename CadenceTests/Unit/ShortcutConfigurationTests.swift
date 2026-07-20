import XCTest

@testable import Cadence

final class ShortcutConfigurationTests: XCTestCase {
    func testFR008VoiceOverConflictPreventsAmbiguousFallbackBinding() {
        XCTAssertNotNil(ShortcutConflictDetector.conflict(for: .controlOption, voiceOverEnabled: true))
        XCTAssertNil(ShortcutConflictDetector.conflict(for: .function, voiceOverEnabled: true))
        XCTAssertNil(ShortcutConflictDetector.conflict(for: .controlOption, voiceOverEnabled: false))
    }

    func testFR002HandsFreeChordSuppressesPushToTalkReleaseStop() {
        var state = PushToTalkGestureState()
        XCTAssertEqual(state.flagsChanged(isDown: true), .start)
        state.handsFreeTriggered()
        XCTAssertEqual(state.flagsChanged(isDown: false), .none)
        XCTAssertEqual(state.flagsChanged(isDown: true), .start)
        XCTAssertEqual(state.flagsChanged(isDown: false), .stop)
    }
}
