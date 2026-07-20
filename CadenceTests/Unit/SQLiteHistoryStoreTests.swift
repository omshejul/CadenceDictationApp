import XCTest

@testable import Cadence

final class SQLiteHistoryStoreTests: XCTestCase {
    func testFR013PersistsSearchesAndDeletesHistory() async throws {
        let store = try makeStore()
        let session = fixture(text: "A recoverable thought", date: Date())
        try await store.save(session)
        let matches = try await store.search(HistoryQuery(text: "recoverable", limit: 10)).map(\.id)
        XCTAssertEqual(matches, [session.id])
        try await store.delete(id: session.id)
        let afterDelete = try await store.search(.recent)
        XCTAssertTrue(afterDelete.isEmpty)
    }

    func testFR013TwentyFourHourRetentionDeletesExpiredRows() async throws {
        let store = try makeStore(policy: .twentyFourHours)
        try await store.save(fixture(text: "Old", date: Date().addingTimeInterval(-90_000)))
        try await store.save(fixture(text: "New", date: Date()))
        try await store.enforceRetention(now: Date())
        let retained = try await store.search(.recent).map(\.finalText)
        XCTAssertEqual(retained, ["New"])
    }

    func testFR013NeverRetentionWritesNoContent() async throws {
        let store = try makeStore(policy: .never)
        try await store.save(fixture(text: "Must not persist", date: Date()))
        let rows = try await store.search(.recent)
        XCTAssertTrue(rows.isEmpty)
    }

    private func makeStore(policy: RetentionPolicy = .keep) throws -> SQLiteHistoryStore {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(
            "cadence-test-\(UUID()).sqlite3")
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return try SQLiteHistoryStore(url: url, retentionPolicy: policy)
    }

    private func fixture(text: String, date: Date) -> DictationSession {
        DictationSession(
            id: UUID(), createdAt: date, completedAt: date, durationSeconds: 1, language: "en",
            appCategory: .other, bundleID: "com.apple.TextEdit", rawText: text, finalText: text,
            insertionStrategy: .accessibility, status: "inserted", errorCode: nil, endToInsertMilliseconds: 50
        )
    }
}
