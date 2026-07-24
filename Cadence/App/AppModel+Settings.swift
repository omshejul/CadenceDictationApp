import Foundation

extension AppModel {
    var microphoneDisplayName: String {
        if let activeMicrophoneName { return activeMicrophoneName }
        if let selectedAudioDeviceID,
            let selected = audioDevices.first(where: { $0.id == selectedAudioDeviceID })
        {
            return selected.name
        }
        return audioDevices.first(where: \.isBuiltIn)?.name ?? "Microphone"
    }

    var automaticMicrophoneLabel: String {
        let builtIn = audioDevices.first(where: \.isBuiltIn)?.name ?? "System Default"
        return "\(builtIn) (Recommended)"
    }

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
        shortcutMessage = "Push-to-talk: \(binding.title)."
    }

}
