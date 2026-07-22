import SQLite3
import XCTest

@testable import Cadence

final class SQLiteHistoryStoreTests: XCTestCase {
    func testConcurrentSavesAreSerializedByTheStoreActor() async throws {
        let store = try makeStore()
        let sessions = (0..<40).map { index in
            fixture(text: "session \(index)", date: Date().addingTimeInterval(Double(index)))
        }

        try await withThrowingTaskGroup(of: Void.self) { group in
            for session in sessions {
                group.addTask { try await store.save(session) }
            }
            try await group.waitForAll()
        }

        let persisted = try await store.search(HistoryQuery(text: "", limit: 100))
        XCTAssertEqual(Set(persisted.map(\.id)), Set(sessions.map(\.id)))
    }

    func testDeleteAllRemovesEveryHistorySession() async throws {
        let store = try makeStore()
        try await store.save(fixture(text: "one", date: Date()))
        try await store.save(fixture(text: "two", date: Date().addingTimeInterval(1)))

        try await store.deleteAll()

        let remaining = try await store.search(.recent)
        XCTAssertTrue(remaining.isEmpty)
    }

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

    func testFR013FTSReflectsHistoryUpdatesWithoutStaleMatches() async throws {
        let store = try makeStore()
        var session = fixture(text: "alpha phrase", date: Date())
        try await store.save(session)
        session.finalText = "beta phrase"
        session.rawText = "beta phrase"
        try await store.save(session)
        let stale = try await store.search(HistoryQuery(text: "alpha", limit: 10))
        let current = try await store.search(HistoryQuery(text: "beta phrase", limit: 10))
        XCTAssertTrue(stale.isEmpty)
        XCTAssertEqual(current.map(\.id), [session.id])
    }

    func testMigrationFromVersionOneAddsSearchIndexIdempotently() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(
            "cadence-v1-\(UUID()).sqlite3")
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        var database: OpaquePointer?
        XCTAssertEqual(sqlite3_open(url.path, &database), SQLITE_OK)
        let schema = """
            CREATE TABLE schema_migrations (version INTEGER PRIMARY KEY);
            INSERT INTO schema_migrations VALUES (1);
            CREATE TABLE sessions (
              id TEXT PRIMARY KEY, created_at REAL NOT NULL, completed_at REAL, duration REAL NOT NULL,
              language TEXT NOT NULL, app_category TEXT NOT NULL, bundle_id TEXT, raw_text TEXT, final_text TEXT,
              insertion_strategy TEXT, status TEXT NOT NULL, error_code TEXT, latency_ms INTEGER);
            CREATE TABLE recovery (
              id TEXT PRIMARY KEY, session_id TEXT NOT NULL, text TEXT NOT NULL, created_at REAL NOT NULL,
              expires_at REAL NOT NULL, retry_count INTEGER NOT NULL, reason TEXT NOT NULL);
            """
        XCTAssertEqual(sqlite3_exec(database, schema, nil, nil, nil), SQLITE_OK)
        sqlite3_close(database)

        let first = try SQLiteHistoryStore(url: url)
        let session = fixture(text: "migration searchable", date: Date())
        try await first.save(session)
        let migratedMatches = try await first.search(HistoryQuery(text: "migration", limit: 10))
        XCTAssertEqual(migratedMatches.first?.id, session.id)
        _ = try SQLiteHistoryStore(url: url)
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

    func testHistoryRetentionDoesNotOwnUnexpiredRecovery() async throws {
        let store = try makeStore()
        let item = recoveryFixture()
        try await store.save(item)

        try await store.setRetentionPolicy(.never)

        let pending = try await store.pending(now: Date())
        XCTAssertEqual(pending.map(\.id), [item.id])
        XCTAssertEqual(pending.map(\.text), [item.text])
    }

    func testRecoveryCanBeDeletedExplicitlyForNeverRetention() async throws {
        let store = try makeStore()
        try await store.save(recoveryFixture())

        try await store.deleteAllRecovery()

        let pending = try await store.pending(now: Date())
        XCTAssertTrue(pending.isEmpty)
    }

    func testFR007RecoveryTextIsEncryptedAtRestAndDecryptsForUse() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(
            "cadence-recovery-\(UUID()).sqlite3")
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        let cipher = try RecoveryCipher(keyData: Data(repeating: 7, count: 32))
        let store = try SQLiteHistoryStore(url: url, recoveryCipher: cipher)
        let item = RecoveryItem(
            id: UUID(), sessionID: SessionID(), text: "private recovery sentence", createdAt: Date(),
            expiresAt: Date().addingTimeInterval(600), retryCount: 0, reason: .insertionUnconfirmed
        )
        try await store.save(item)

        var database: OpaquePointer?
        XCTAssertEqual(sqlite3_open_v2(url.path, &database, SQLITE_OPEN_READONLY, nil), SQLITE_OK)
        defer { sqlite3_close(database) }
        var statement: OpaquePointer?
        XCTAssertEqual(
            sqlite3_prepare_v2(database, "SELECT text FROM recovery LIMIT 1", -1, &statement, nil),
            SQLITE_OK
        )
        defer { sqlite3_finalize(statement) }
        XCTAssertEqual(sqlite3_step(statement), SQLITE_ROW)
        let stored = sqlite3_column_text(statement, 0).map { String(cString: $0) }
        XCTAssertNotEqual(stored, item.text)
        XCTAssertTrue(stored?.hasPrefix("enc:v1:") == true)

        let recovered = try await store.pending(now: Date())
        XCTAssertEqual(recovered.first?.text, item.text)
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

    private func recoveryFixture() -> RecoveryItem {
        RecoveryItem(
            id: UUID(), sessionID: SessionID(), text: "recoverable text", createdAt: Date(),
            expiresAt: Date().addingTimeInterval(600), retryCount: 0,
            reason: .insertionUnconfirmed)
    }
}
