import XCTest

@testable import Cadence

final class AccessibilityInsertionVerificationTests: XCTestCase {
    func testInsertsAtCollapsedRange() {
        XCTAssertEqual(
            AccessibilityInsertionVerification.expectedValue(
                beforeValue: "hello world", insertionRange: TextRange(location: 5, length: 0),
                insertedText: ", beautiful"),
            "hello, beautiful world")
    }

    func testReplacesSelectedRange() {
        XCTAssertEqual(
            AccessibilityInsertionVerification.expectedValue(
                beforeValue: "hello world", insertionRange: TextRange(location: 6, length: 5),
                insertedText: "Cadence"),
            "hello Cadence")
    }

    func testUsesAccessibilityUTF16Offsets() {
        XCTAssertEqual(
            AccessibilityInsertionVerification.expectedValue(
                beforeValue: "A😀B", insertionRange: TextRange(location: 3, length: 0),
                insertedText: "!"),
            "A😀!B")
    }

    func testRejectsInvalidRange() {
        XCTAssertNil(
            AccessibilityInsertionVerification.expectedValue(
                beforeValue: "short", insertionRange: TextRange(location: 6, length: 0),
                insertedText: "!"))
    }
}
