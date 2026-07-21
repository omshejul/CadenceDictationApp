import XCTest

@testable import Cadence

final class ShortcutConfigurationTests: XCTestCase {
    func testFR008VoiceOverConflictPreventsAmbiguousFallbackBinding() {
        XCTAssertNotNil(ShortcutConflictDetector.conflict(for: .controlOption, voiceOverEnabled: true))
        XCTAssertNil(ShortcutConflictDetector.conflict(for: .function, voiceOverEnabled: true))
        XCTAssertNil(ShortcutConflictDetector.conflict(for: .controlOption, voiceOverEnabled: false))
    }

    func testPushToTalkStartsAndStopsOnce() {
        var state = PushToTalkGestureState()
        XCTAssertEqual(state.flagsChanged(isDown: true), .start)
        XCTAssertEqual(state.flagsChanged(isDown: false), .stop)
        XCTAssertEqual(state.flagsChanged(isDown: false), .none)
    }
}
