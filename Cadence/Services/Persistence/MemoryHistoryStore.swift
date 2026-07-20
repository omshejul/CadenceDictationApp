import Foundation

actor MemoryHistoryStore: HistoryPersisting {
    private var sessions: [DictationSession] = []

    func save(_ session: DictationSession) async throws {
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
    func enforceRetention(now: Date) async throws { _ = now }
}
