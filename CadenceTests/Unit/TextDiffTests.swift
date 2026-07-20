import XCTest

@testable import Cadence

final class TextDiffTests: XCTestCase {
    func testFR016LineDiffMarksAdditionsRemovalsAndUnchangedLines() {
        XCTAssertEqual(
            TextDiff.lines(from: "First\nOld\nLast", to: "First\nNew\nLast\nExtra"),
            [
                DiffLine(kind: .unchanged, text: "First"),
                DiffLine(kind: .added, text: "New"),
                DiffLine(kind: .removed, text: "Old"),
                DiffLine(kind: .unchanged, text: "Last"),
                DiffLine(kind: .added, text: "Extra"),
            ])
    }
}
