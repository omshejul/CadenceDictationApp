import AppKit
import Foundation
import UniformTypeIdentifiers

extension AppModel {
    func validateAndSaveKey(_ rawKey: String) async throws {
        let key = rawKey.trimmed
        guard !key.isEmpty, let endpoint = URL(string: "https://api.openai.com/v1/models") else {
            throw CadenceError.invalidCredential
        }
        var request = URLRequest(url: endpoint)
        request.timeoutInterval = 10
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        let (_, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw CadenceError.offline }
        switch http.statusCode {
        case 200..<300:
            await coordinator.cancel()
            try await credentialStore.saveAPIKey(SensitiveValue(key))
        case 401: throw CadenceError.invalidCredential
        case 403: throw CadenceError.insufficientProviderAccess
        case 429: throw CadenceError.rateLimited
        default: throw CadenceError.providerUnavailable
        }
    }

    func removeKey() async throws {
        await coordinator.cancel()
        try await credentialStore.removeAPIKey()
    }

    func selectPushToTalk(_ binding: PushToTalkBinding) {
        if let conflict = ShortcutConflictDetector.conflict(for: binding) {
            shortcutMessage = conflict
            return
        }
        pushToTalkBinding = binding
        UserDefaults.standard.set(binding.rawValue, forKey: "pushToTalkBinding")
        configureShortcutMonitor()
        shortcutMessage = "Push-to-talk: \(binding.title). Hands-free: \(binding.handsFreeTitle)."
    }

    func refreshAudioDevices() {
        audioDevices = AudioDeviceCatalog.inputDevices()
        if let id = selectedAudioDeviceID, !audioDevices.contains(where: { $0.id == id }) {
            selectedAudioDeviceID = nil
            utilityMessage = "The selected microphone disappeared; Cadence will use the system default."
        }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            try LaunchAtLoginService.setEnabled(enabled)
            launchAtLogin = LaunchAtLoginService.isEnabled
            utilityMessage = launchAtLogin ? "Cadence will launch at login." : "Launch at login is off."
        } catch {
            launchAtLogin = LaunchAtLoginService.isEnabled
            utilityMessage = "macOS could not update the launch-at-login setting."
        }
    }

    func exportDiagnostics() {
        do {
            let data = try DiagnosticsService.makeReport(
                sessions: history,
                recoveryCount: recoveryItems.count,
                dictionaryCount: personalization.dictionary.count,
                snippetCount: personalization.snippets.count,
                retentionPolicy: retentionPolicy,
                contextEnabled: contextEnabled)
            guard
                let url = saveURL(
                    title: "Export Redacted Diagnostics", filename: "cadence-diagnostics.json")
            else { return }
            try data.write(to: url, options: .atomic)
            utilityMessage = "Exported content-free diagnostics."
        } catch {
            utilityMessage = "Diagnostics export failed. No report was written."
        }
    }

    func exportPersonalization() {
        do {
            let data = try PersonalizationArchiveService.encode(personalization)
            guard
                let url = saveURL(
                    title: "Export Dictionary and Snippets", filename: "cadence-personalization.json")
            else { return }
            try data.write(to: url, options: .atomic)
            utilityMessage = "Exported dictionary and snippets."
        } catch {
            utilityMessage = "Personalization export failed."
        }
    }

    func importPersonalization() {
        let panel = NSOpenPanel()
        panel.title = "Import Dictionary and Snippets"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let archive = try PersonalizationArchiveService.decode(Data(contentsOf: url))
            let merged = PersonalizationArchiveService.merging(archive, into: personalization)
            let dictionaryCount = merged.dictionary.count - personalization.dictionary.count
            let snippetCount = merged.snippets.count - personalization.snippets.count
            Task {
                do {
                    try await personalizationStore.update(merged)
                    personalization = merged
                    utilityMessage =
                        "Imported \(dictionaryCount) dictionary entries and \(snippetCount) snippets."
                } catch {
                    utilityMessage = "Import contains conflicting or invalid entries."
                }
            }
        } catch {
            utilityMessage = "Import failed. Choose a valid Cadence JSON archive."
        }
    }

    func repairLocalData() {
        Task {
            do {
                if let store = historyStore as? SQLiteHistoryStore { try await store.repairIndexes() }
                await refreshAll()
                utilityMessage = "Local database integrity passed and search indexes were rebuilt."
            } catch let error as CadenceError {
                utilityMessage = "\(error.code): Local database repair could not complete."
            } catch {
                utilityMessage = "Local database repair could not complete."
            }
        }
    }

    func resetLocalContent() {
        Task {
            for session in history { try? await historyStore.delete(id: session.id) }
            for item in recoveryItems { try? await recoveryStore.remove(id: item.id) }
            try? await personalizationStore.update(PersonalizationStore.defaults)
            await refreshAll()
            utilityMessage =
                "Deleted local history, Recovery, dictionary, and snippets; styles, transforms, and Scratchpad were restored to defaults. The API key was kept."
        }
    }

    private func saveURL(title: String, filename: String) -> URL? {
        let panel = NSSavePanel()
        panel.title = title
        panel.nameFieldStringValue = filename
        panel.allowedContentTypes = [.json]
        return panel.runModal() == .OK ? panel.url : nil
    }
}
