import Foundation

actor MemoryHistoryStore: HistoryPersisting {
    private var sessions: [DictationSession] = []
    private var retentionPolicy: RetentionPolicy

    init(retentionPolicy: RetentionPolicy = .keep) { self.retentionPolicy = retentionPolicy }

    func setRetentionPolicy(_ policy: RetentionPolicy) async throws {
        retentionPolicy = policy
        try await enforceRetention(now: Date())
    }

    func save(_ session: DictationSession) async throws {
        guard retentionPolicy != .never else { return }
        sessions.removeAll { $0.id == session.id }
        sessions.append(session)
    }

    func search(_ query: HistoryQuery) async throws -> [DictationSession] {
        sessions
            .filter {
                query.text.isEmpty
                    || ($0.finalText ?? "").localizedCaseInsensitiveContains(query.text)
                    || ($0.rawText ?? "").localizedCaseInsensitiveContains(query.text)
            }
            .sorted { $0.createdAt > $1.createdAt }
            .prefix(query.limit)
            .map { $0 }
    }

    func delete(id: UUID) async throws { sessions.removeAll { $0.id == id } }
    func deleteAll() async throws { sessions.removeAll() }
    func enforceRetention(now: Date) async throws {
        switch retentionPolicy {
        case .keep: break
        case .twentyFourHours:
            sessions.removeAll { $0.createdAt < now.addingTimeInterval(-86_400) }
        case .never:
            sessions.removeAll()
        }
    }
}
