import XCTest

@testable import Cadence

final class UsageSummaryTests: XCTestCase {
    func testUsageAggregatesWordsPaceAndDistinctActiveDays() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let day = Date(timeIntervalSince1970: 1_700_000_000)
        let sessions = [
            session(text: "one two three", duration: 3, date: day),
            session(text: "four five seven", duration: 3, date: day.addingTimeInterval(60)),
            session(text: "eight nine ten", duration: 3, date: day.addingTimeInterval(86_400)),
        ]

        let summary = UsageSummary(sessions: sessions, calendar: calendar)

        XCTAssertEqual(summary.totalWords, 9)
        XCTAssertEqual(summary.averageWordsPerMinute, 60)
        XCTAssertEqual(summary.activeDays, 2)
    }

    func testUsageIgnoresNoSpeechSessions() {
        let summary = UsageSummary(
            sessions: [session(text: nil, duration: 20, date: Date())])

        XCTAssertEqual(summary, UsageSummary(sessions: []))
    }

    private func session(text: String?, duration: Double, date: Date) -> DictationSession {
        DictationSession(
            id: UUID(), createdAt: date, completedAt: date, durationSeconds: duration,
            language: "en", appCategory: .other, bundleID: nil, rawText: text, finalText: text,
            insertionStrategy: text == nil ? nil : .accessibility,
            status: text == nil ? "no_speech" : "inserted", errorCode: nil,
            endToInsertMilliseconds: nil)
    }
}
