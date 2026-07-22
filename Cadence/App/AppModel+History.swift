import Foundation

extension AppModel {
    func searchHistory() { Task { await refreshAll() } }

    func deleteHistory(_ id: UUID) {
        Task {
            for recovery in recoveryItems where recovery.sessionID.rawValue == id {
                try? await recoveryStore.remove(id: recovery.id)
            }
            try? await historyStore.delete(id: id)
            await refreshAll()
        }
    }

    func deleteAllHistoryAndUsage() {
        Task {
            do {
                try await historyStore.deleteAll()
                await apiCostLedger.reset()
                await refreshAll()
                statusMessage = "History and API usage deleted."
            } catch {
                statusMessage = "Could not delete history."
            }
        }
    }

    func dismissRecovery(_ item: RecoveryItem) {
        Task {
            try? await recoveryStore.remove(id: item.id)
            await refreshAll()
        }
    }

    func pasteAgain(_ session: DictationSession) {
        guard let text = session.finalText ?? session.rawText, !text.isEmpty else { return }
        Task {
            let result = await insert(text, sessionID: SessionID(session.id))
            statusMessage =
                result.confirmed
                ? "Pasted history into the focused app."
                : "Insertion was not confirmed; the text was copied to the clipboard."
        }
    }

    func retryRecovery(_ item: RecoveryItem) {
        Task {
            let result = await insert(item.text, sessionID: item.sessionID)
            if result.confirmed {
                try? await recoveryStore.remove(id: item.id)
                statusMessage = "Recovered text inserted."
            } else {
                var updated = item
                updated.retryCount += 1
                try? await recoveryStore.save(updated)
                statusMessage =
                    "Retry was unconfirmed; the text remains in Recovery and on the clipboard."
            }
            await refreshAll()
        }
    }

    func applyRetention(_ policy: RetentionPolicy) {
        Task {
            do {
                try await historyStore.setRetentionPolicy(policy)
                if policy == .never {
                    try await recoveryStore.deleteAllRecovery()
                }
                retentionPolicy = policy
                UserDefaults.standard.set(policy.rawValue, forKey: "retentionPolicy")
                await refreshAll()
                statusMessage = "History retention updated."
            } catch {
                statusMessage = "Could not update history retention."
            }
        }
    }

    private func insert(_ text: String, sessionID: SessionID) async -> InsertionResult {
        let focus = await contextReader.snapshot()
        return await textInserter.insert(
            InsertionRequest(
                insertionID: UUID(), sessionID: sessionID, text: text,
                originalFocus: focus, allowsSelectionReplacement: false))
    }
}
