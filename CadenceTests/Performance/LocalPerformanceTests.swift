import XCTest

@testable import Cadence

final class LocalPerformanceTests: XCTestCase {
    func testFR011TenThousandDictionaryEntriesActivateWithinLocalBudget() {
        let dictionary = (0..<10_000).map { index in
            DictionaryEntry(
                id: UUID(), spokenForm: "private term \(index)", output: "Term\(index)",
                isEnabled: true)
        }
        let snapshot = PersonalizationSnapshot(dictionary: dictionary)
        let clock = ContinuousClock()
        let start = clock.now

        let output = PersonalizationEngine.apply(
            "Please use private term 9999 in this sentence.", snapshot: snapshot)

        XCTAssertEqual(output, "Please use Term9999 in this sentence.")
        XCTAssertLessThan(start.duration(to: clock.now), .seconds(1))
    }

    func testFR013FTSSearchWithinLocalBudgetAtOneThousandRows() async throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("CadencePerformance-\(UUID().uuidString).sqlite3")
        let store = try SQLiteHistoryStore(url: url)
        for index in 0..<1_000 {
            try await store.save(
                DictationSession(
                    id: UUID(), createdAt: Date(timeIntervalSince1970: Double(index)),
                    durationSeconds: 1, language: "en", appCategory: .other,
                    rawText: index == 999 ? "unique performance needle" : "ordinary transcript \(index)",
                    finalText: "final transcript \(index)", status: "inserted"))
        }
        let clock = ContinuousClock()
        let start = clock.now

        let matches = try await store.search(HistoryQuery(text: "performance needle", limit: 10))

        XCTAssertEqual(matches.count, 1)
        XCTAssertLessThan(start.duration(to: clock.now), .milliseconds(500))
    }

    func testFR009CapsulePlacementMathWithinLocalBudget() {
        let screen = CGRect(x: 0, y: 0, width: 1_512, height: 982)
        let panel = CGRect(x: 640, y: 24, width: 220, height: 54)
        let clock = ContinuousClock()
        let start = clock.now
        var placement = CapsulePlacement(edge: .bottom, fraction: 0.5)

        for _ in 0..<100_000 {
            placement = CapsulePlacement.capture(panelFrame: panel, screenFrame: screen)
            _ = placement.origin(panelSize: panel.size, screenFrame: screen)
        }

        XCTAssertEqual(placement.edge, .bottom)
        XCTAssertLessThan(start.duration(to: clock.now), .milliseconds(500))
    }
}
