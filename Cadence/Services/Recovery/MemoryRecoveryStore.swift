import Foundation

actor MemoryRecoveryStore: RecoveryPersisting {
    private var items: [RecoveryItem] = []

    func save(_ item: RecoveryItem) async throws {
        items.removeAll { $0.id == item.id }
        items.insert(item, at: 0)
        if items.count > 20 { items.removeLast(items.count - 20) }
    }

    func pending(now: Date) async throws -> [RecoveryItem] {
        items.removeAll { $0.expiresAt <= now }
        return items
    }

    func remove(id: UUID) async throws {
        items.removeAll { $0.id == id }
    }

    func deleteAllRecovery() async throws { items.removeAll() }
}
