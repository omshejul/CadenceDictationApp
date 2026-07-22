import Foundation
import SQLite3

actor SQLiteHistoryStore: HistoryPersisting, RecoveryPersisting {
    private let connection: SQLiteConnection
    private let url: URL
    private var retentionPolicy: RetentionPolicy
    private let recoveryCipher: RecoveryCipher

    init(
        url: URL? = nil,
        retentionPolicy: RetentionPolicy = .keep,
        recoveryCipher: RecoveryCipher? = nil
    ) throws {
        self.retentionPolicy = retentionPolicy
        self.recoveryCipher = try recoveryCipher ?? (url == nil ? .persistent() : .ephemeral())
        if let url {
            self.url = url
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("Cadence", isDirectory: true)
            try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
            self.url = base.appendingPathComponent("cadence.sqlite3")
        }
        connection = try SQLiteConnection(url: self.url)
        try Self.migrate(connection.pointer)
    }

    func setRetentionPolicy(_ policy: RetentionPolicy) async throws {
        retentionPolicy = policy
        try await enforceRetention(now: Date())
    }

    func save(_ session: DictationSession) async throws {
        guard retentionPolicy != .never else { return }
        let sql = """
            INSERT INTO sessions
            (id, created_at, completed_at, duration, language, app_category, bundle_id, raw_text, final_text,
             insertion_strategy, status, error_code, latency_ms)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
              created_at=excluded.created_at, completed_at=excluded.completed_at,
              duration=excluded.duration, language=excluded.language,
              app_category=excluded.app_category, bundle_id=excluded.bundle_id,
              raw_text=excluded.raw_text, final_text=excluded.final_text,
              insertion_strategy=excluded.insertion_strategy, status=excluded.status,
              error_code=excluded.error_code, latency_ms=excluded.latency_ms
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
            \(hasQuery ? "WHERE id IN (SELECT session_id FROM sessions_fts WHERE sessions_fts MATCH ?)" : "")
            ORDER BY created_at DESC LIMIT ?
            """
        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }
        var limitIndex: Int32 = 1
        if hasQuery {
            let terms = query.text.split(whereSeparator: { $0.isWhitespace }).map {
                "\"\($0.replacingOccurrences(of: "\"", with: "\"\""))\""
            }.joined(separator: " AND ")
            bind(terms, at: 1, to: statement)
            limitIndex = 2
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

    func deleteAll() async throws { try execute("DELETE FROM sessions") }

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
    }

    func save(_ item: RecoveryItem) async throws {
        guard retentionPolicy != .never else { return }
        let encryptedText = try recoveryCipher.encrypt(item.text)
        let statement = try prepare(
            "INSERT OR REPLACE INTO recovery (id, session_id, text, created_at, expires_at, retry_count, reason) VALUES (?, ?, ?, ?, ?, ?, ?)"
        )
        defer { sqlite3_finalize(statement) }
        bind(item.id.uuidString, at: 1, to: statement)
        bind(item.sessionID.rawValue.uuidString, at: 2, to: statement)
        bind(encryptedText, at: 3, to: statement)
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
        try purgeExpiredRecovery(now: now)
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
            guard let storedText = string(statement, 2) else { continue }
            let plaintext = try recoveryCipher.decrypt(storedText)
            items.append(
                RecoveryItem(
                    id: id,
                    sessionID: SessionID(sessionID),
                    text: plaintext,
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

    func deleteAllRecovery() async throws { try execute("DELETE FROM recovery") }

    private func purgeExpiredRecovery(now: Date) throws {
        let statement = try prepare("DELETE FROM recovery WHERE expires_at <= ?")
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_double(statement, 1, now.timeIntervalSince1970)
        try step(statement)
    }

    private static func migrate(_ database: OpaquePointer?) throws {
        try execute("PRAGMA journal_mode=WAL", on: database)
        try execute("PRAGMA foreign_keys=ON", on: database)
        try execute(
            "CREATE TABLE IF NOT EXISTS schema_migrations (version INTEGER PRIMARY KEY)",
            on: database)
        try execute("BEGIN IMMEDIATE", on: database)
        do {
            if !hasMigration(1, on: database) {
                try execute(
                    """
                    CREATE TABLE IF NOT EXISTS sessions (
                      id TEXT PRIMARY KEY, created_at REAL NOT NULL, completed_at REAL, duration REAL NOT NULL,
                      language TEXT NOT NULL, app_category TEXT NOT NULL, bundle_id TEXT, raw_text TEXT, final_text TEXT,
                      insertion_strategy TEXT, status TEXT NOT NULL, error_code TEXT, latency_ms INTEGER
                    )
                    """, on: database)
                try execute(
                    """
                    CREATE TABLE IF NOT EXISTS recovery (
                      id TEXT PRIMARY KEY, session_id TEXT NOT NULL, text TEXT NOT NULL, created_at REAL NOT NULL,
                      expires_at REAL NOT NULL, retry_count INTEGER NOT NULL, reason TEXT NOT NULL
                    )
                    """, on: database)
                try execute("INSERT INTO schema_migrations(version) VALUES (1)", on: database)
            }
            if !hasMigration(2, on: database) {
                try execute(
                    "CREATE VIRTUAL TABLE sessions_fts USING fts5(session_id UNINDEXED, raw_text, final_text)",
                    on: database
                )
                try execute(
                    "INSERT INTO sessions_fts(session_id, raw_text, final_text) SELECT id, raw_text, final_text FROM sessions",
                    on: database
                )
                try execute(
                    "CREATE TRIGGER sessions_fts_insert AFTER INSERT ON sessions BEGIN INSERT INTO sessions_fts(session_id, raw_text, final_text) VALUES (new.id, new.raw_text, new.final_text); END",
                    on: database
                )
                try execute(
                    "CREATE TRIGGER sessions_fts_update AFTER UPDATE ON sessions BEGIN DELETE FROM sessions_fts WHERE session_id = old.id; INSERT INTO sessions_fts(session_id, raw_text, final_text) VALUES (new.id, new.raw_text, new.final_text); END",
                    on: database
                )
                try execute(
                    "CREATE TRIGGER sessions_fts_delete AFTER DELETE ON sessions BEGIN DELETE FROM sessions_fts WHERE session_id = old.id; END",
                    on: database
                )
                try execute("INSERT INTO schema_migrations(version) VALUES (2)", on: database)
            }
            try execute("COMMIT", on: database)
        } catch {
            try? execute("ROLLBACK", on: database)
            throw error
        }
    }

    private static func hasMigration(_ version: Int32, on database: OpaquePointer?) -> Bool {
        guard
            let statement = try? prepare(
                "SELECT 1 FROM schema_migrations WHERE version = ?", on: database)
        else {
            return false
        }
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, version)
        return sqlite3_step(statement) == SQLITE_ROW
    }

    private func prepare(_ sql: String) throws -> OpaquePointer {
        try Self.prepare(sql, on: connection.pointer)
    }

    private static func prepare(_ sql: String, on database: OpaquePointer?) throws -> OpaquePointer {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw CadenceError.persistenceFailed(code: "PREPARE")
        }
        return statement
    }

    private func execute(_ sql: String) throws {
        try Self.execute(sql, on: connection.pointer)
    }

    private static func execute(_ sql: String, on database: OpaquePointer?) throws {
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

private final class SQLiteConnection: @unchecked Sendable {
    let pointer: OpaquePointer

    init(url: URL) throws {
        var opened: OpaquePointer?
        let result = sqlite3_open_v2(
            url.path, &opened, SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX,
            nil)
        guard result == SQLITE_OK, let opened else {
            sqlite3_close(opened)
            throw CadenceError.persistenceFailed(code: "OPEN")
        }
        pointer = opened
    }

    deinit { sqlite3_close(pointer) }
}
