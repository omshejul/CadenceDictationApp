import Foundation
import SQLite3

final class SQLiteHistoryStore: @unchecked Sendable, HistoryPersisting, RecoveryPersisting {
    private var database: OpaquePointer?
    private let url: URL
    private var retentionPolicy: RetentionPolicy

    init(url: URL? = nil, retentionPolicy: RetentionPolicy = .keep) throws {
        self.retentionPolicy = retentionPolicy
        if let url {
            self.url = url
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("Cadence", isDirectory: true)
            try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
            self.url = base.appendingPathComponent("cadence.sqlite3")
        }
        guard
            sqlite3_open_v2(
                self.url.path, &database, SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX,
                nil)
                == SQLITE_OK
        else { throw CadenceError.persistenceFailed(code: "OPEN") }
        try migrate()
    }

    deinit { sqlite3_close(database) }

    func setRetentionPolicy(_ policy: RetentionPolicy) async throws {
        retentionPolicy = policy
        try await enforceRetention(now: Date())
    }

    func save(_ session: DictationSession) async throws {
        guard retentionPolicy != .never else { return }
        let sql = """
            INSERT OR REPLACE INTO sessions
            (id, created_at, completed_at, duration, language, app_category, bundle_id, raw_text, final_text,
             insertion_strategy, status, error_code, latency_ms)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """
        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }
        bind(session.id.uuidString, at: 1, to: statement)
        sqlite3_bind_double(statement, 2, session.createdAt.timeIntervalSince1970)
        if let date = session.completedAt {
            sqlite3_bind_double(statement, 3, date.timeIntervalSince1970)
        } else {
            sqlite3_bind_null(statement, 3)
        }
        sqlite3_bind_double(statement, 4, session.durationSeconds)
        bind(session.language, at: 5, to: statement)
        bind(session.appCategory.rawValue, at: 6, to: statement)
        bind(session.bundleID, at: 7, to: statement)
        bind(session.rawText, at: 8, to: statement)
        bind(session.finalText, at: 9, to: statement)
        bind(session.insertionStrategy?.rawValue, at: 10, to: statement)
        bind(session.status, at: 11, to: statement)
        bind(session.errorCode, at: 12, to: statement)
        if let latency = session.endToInsertMilliseconds {
            sqlite3_bind_int(statement, 13, Int32(latency))
        } else {
            sqlite3_bind_null(statement, 13)
        }
        try step(statement)
    }

    func search(_ query: HistoryQuery) async throws -> [DictationSession] {
        let hasQuery = !query.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let sql = """
            SELECT id, created_at, completed_at, duration, language, app_category, bundle_id, raw_text,
                   final_text, insertion_strategy, status, error_code, latency_ms
            FROM sessions
            \(hasQuery ? "WHERE final_text LIKE ? OR raw_text LIKE ?" : "")
            ORDER BY created_at DESC LIMIT ?
            """
        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }
        var limitIndex: Int32 = 1
        if hasQuery {
            let pattern = "%\(query.text)%"
            bind(pattern, at: 1, to: statement)
            bind(pattern, at: 2, to: statement)
            limitIndex = 3
        }
        sqlite3_bind_int(statement, limitIndex, Int32(max(1, min(query.limit, 1_000))))
        var results: [DictationSession] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            guard let id = UUID(uuidString: string(statement, 0) ?? ""),
                let category = AppCategory(rawValue: string(statement, 5) ?? "")
            else { continue }
            let completed =
                sqlite3_column_type(statement, 2) == SQLITE_NULL
                ? nil : Date(timeIntervalSince1970: sqlite3_column_double(statement, 2))
            results.append(
                DictationSession(
                    id: id,
                    createdAt: Date(timeIntervalSince1970: sqlite3_column_double(statement, 1)),
                    completedAt: completed,
                    durationSeconds: sqlite3_column_double(statement, 3),
                    language: string(statement, 4) ?? "en",
                    appCategory: category,
                    bundleID: string(statement, 6),
                    rawText: string(statement, 7),
                    finalText: string(statement, 8),
                    insertionStrategy: string(statement, 9).flatMap(InsertionStrategy.init(rawValue:)),
                    status: string(statement, 10) ?? "unknown",
                    errorCode: string(statement, 11),
                    endToInsertMilliseconds: sqlite3_column_type(statement, 12) == SQLITE_NULL
                        ? nil : Int(sqlite3_column_int(statement, 12))
                )
            )
        }
        return results
    }

    func delete(id: UUID) async throws {
        let statement = try prepare("DELETE FROM sessions WHERE id = ?")
        defer { sqlite3_finalize(statement) }
        bind(id.uuidString, at: 1, to: statement)
        try step(statement)
    }

    func enforceRetention(now: Date) async throws {
        let cutoff: Date?
        switch retentionPolicy {
        case .keep: cutoff = nil
        case .twentyFourHours: cutoff = now.addingTimeInterval(-86_400)
        case .never: cutoff = Date.distantFuture
        }
        if let cutoff {
            let statement = try prepare("DELETE FROM sessions WHERE created_at < ?")
            defer { sqlite3_finalize(statement) }
            sqlite3_bind_double(statement, 1, cutoff.timeIntervalSince1970)
            try step(statement)
        }
        let recovery = try prepare("DELETE FROM recovery WHERE expires_at <= ?")
        defer { sqlite3_finalize(recovery) }
        sqlite3_bind_double(recovery, 1, now.timeIntervalSince1970)
        try step(recovery)
    }

    func save(_ item: RecoveryItem) async throws {
        guard retentionPolicy != .never else { return }
        let statement = try prepare(
            "INSERT OR REPLACE INTO recovery (id, session_id, text, created_at, expires_at, retry_count, reason) VALUES (?, ?, ?, ?, ?, ?, ?)"
        )
        defer { sqlite3_finalize(statement) }
        bind(item.id.uuidString, at: 1, to: statement)
        bind(item.sessionID.rawValue.uuidString, at: 2, to: statement)
        bind(item.text, at: 3, to: statement)
        sqlite3_bind_double(statement, 4, item.createdAt.timeIntervalSince1970)
        sqlite3_bind_double(statement, 5, item.expiresAt.timeIntervalSince1970)
        sqlite3_bind_int(statement, 6, Int32(item.retryCount))
        bind(item.reason.rawValue, at: 7, to: statement)
        try step(statement)
        try execute(
            "DELETE FROM recovery WHERE id NOT IN (SELECT id FROM recovery ORDER BY created_at DESC LIMIT 20)"
        )
    }

    func pending(now: Date) async throws -> [RecoveryItem] {
        try await enforceRetention(now: now)
        let statement = try prepare(
            "SELECT id, session_id, text, created_at, expires_at, retry_count, reason FROM recovery ORDER BY created_at DESC"
        )
        defer { sqlite3_finalize(statement) }
        var items: [RecoveryItem] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            guard let id = UUID(uuidString: string(statement, 0) ?? ""),
                let sessionID = UUID(uuidString: string(statement, 1) ?? ""),
                let reason = RecoveryReason(rawValue: string(statement, 6) ?? "")
            else { continue }
            items.append(
                RecoveryItem(
                    id: id,
                    sessionID: SessionID(sessionID),
                    text: string(statement, 2) ?? "",
                    createdAt: Date(timeIntervalSince1970: sqlite3_column_double(statement, 3)),
                    expiresAt: Date(timeIntervalSince1970: sqlite3_column_double(statement, 4)),
                    retryCount: Int(sqlite3_column_int(statement, 5)),
                    reason: reason
                )
            )
        }
        return items
    }

    func remove(id: UUID) async throws {
        let statement = try prepare("DELETE FROM recovery WHERE id = ?")
        defer { sqlite3_finalize(statement) }
        bind(id.uuidString, at: 1, to: statement)
        try step(statement)
    }

    private func migrate() throws {
        try execute("PRAGMA journal_mode=WAL")
        try execute("PRAGMA foreign_keys=ON")
        try execute("CREATE TABLE IF NOT EXISTS schema_migrations (version INTEGER PRIMARY KEY)")
        try execute(
            """
            CREATE TABLE IF NOT EXISTS sessions (
              id TEXT PRIMARY KEY, created_at REAL NOT NULL, completed_at REAL, duration REAL NOT NULL,
              language TEXT NOT NULL, app_category TEXT NOT NULL, bundle_id TEXT, raw_text TEXT, final_text TEXT,
              insertion_strategy TEXT, status TEXT NOT NULL, error_code TEXT, latency_ms INTEGER
            )
            """)
        try execute(
            """
            CREATE TABLE IF NOT EXISTS recovery (
              id TEXT PRIMARY KEY, session_id TEXT NOT NULL, text TEXT NOT NULL, created_at REAL NOT NULL,
              expires_at REAL NOT NULL, retry_count INTEGER NOT NULL, reason TEXT NOT NULL
            )
            """)
        try execute("INSERT OR IGNORE INTO schema_migrations(version) VALUES (1)")
    }

    private func prepare(_ sql: String) throws -> OpaquePointer {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw CadenceError.persistenceFailed(code: "PREPARE")
        }
        return statement
    }

    private func execute(_ sql: String) throws {
        guard sqlite3_exec(database, sql, nil, nil, nil) == SQLITE_OK else {
            throw CadenceError.persistenceFailed(code: "EXEC")
        }
    }

    private func step(_ statement: OpaquePointer) throws {
        guard sqlite3_step(statement) == SQLITE_DONE else {
            throw CadenceError.persistenceFailed(code: "STEP")
        }
    }

    private func bind(_ value: String?, at index: Int32, to statement: OpaquePointer) {
        guard let value else {
            sqlite3_bind_null(statement, index)
            return
        }
        sqlite3_bind_text(statement, index, value, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
    }

    private func string(_ statement: OpaquePointer, _ index: Int32) -> String? {
        guard let pointer = sqlite3_column_text(statement, index) else { return nil }
        return String(cString: pointer)
    }
}
