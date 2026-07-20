import Foundation

extension AppModel {
    func searchHistory() { Task { await refreshAll() } }

    func deleteHistory(_ id: UUID) {
        Task {
            try? await historyStore.delete(id: id)
            await refreshAll()
        }
    }

    func deleteRecovery(_ id: UUID) {
        Task {
            try? await recoveryStore.remove(id: id)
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

    func retryCleanup(_ session: DictationSession) {
        guard let raw = session.rawText, !raw.isEmpty else {
            statusMessage = "No raw transcript is available to clean again."
            return
        }
        statusMessage = "Cleaning history item again…"
        Task {
            let focus = await contextReader.snapshot()
            do {
                let result = try await historyCleaner.clean(
                    CleanupRequest(
                        sessionID: SessionID(session.id),
                        mode: cleanupMode,
                        transcript: raw,
                        language: session.language,
                        appCategory: session.appCategory,
                        bundleID: session.bundleID,
                        beforeCursor: focus.beforeCursor,
                        afterCursor: focus.afterCursor,
                        style: .neutral))
                var updated = session
                updated.finalText = result.text
                updated.status = "cleaned"
                try await historyStore.save(updated)
                statusMessage = "Cleanup updated. Review the raw and cleaned text before pasting."
                await refreshAll()
            } catch let error as CadenceError {
                statusMessage = "\(error.code): Cleanup retry failed; the saved text is unchanged."
            } catch {
                statusMessage = "Cleanup retry failed; the saved text is unchanged."
            }
        }
    }

    func applyRetention(_ policy: RetentionPolicy) {
        retentionPolicy = policy
        UserDefaults.standard.set(policy.rawValue, forKey: "retentionPolicy")
        Task {
            if let store = historyStore as? SQLiteHistoryStore {
                try? await store.setRetentionPolicy(policy)
            } else if let store = historyStore as? MemoryHistoryStore {
                try? await store.setRetentionPolicy(policy)
            } else {
                try? await historyStore.enforceRetention(now: Date())
            }
            await refreshAll()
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
