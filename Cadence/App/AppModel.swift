import AppKit
import Foundation
import SwiftUI

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var dictationState: DictationState = .idle
    @Published private(set) var history: [DictationSession] = []
    @Published private(set) var recoveryItems: [RecoveryItem] = []
    @Published private(set) var partialTranscript = ""
    @Published var personalization = PersonalizationSnapshot()
    @Published var onboardingComplete: Bool
    @Published var statusMessage = "Ready"
    @Published var handsFree = false
    @Published var selectedLanguage = "en"
    @Published var cleanupMode = CleanupMode.balanced
    @Published var contextEnabled = true {
        didSet { Task { await contextReader.setContextEnabled(contextEnabled) } }
    }
    @Published var retentionPolicy = RetentionPolicy.keep
    @Published var historySearch = ""

    let credentialStore: any CredentialStoring
    private let historyStore: any HistoryPersisting
    private let recoveryStore: any RecoveryPersisting
    private let personalizationStore: PersonalizationStore
    private let contextReader: AccessibilityContextReader
    private let coordinator: DictationCoordinator
    private var pollTask: Task<Void, Never>?
    private var shortcutMonitor: GlobalShortcutMonitor?
    private var handsFreeCapTask: Task<Void, Never>?

    init() {
        onboardingComplete =
            ProcessInfo.processInfo.arguments.contains("--ui-testing")
            || UserDefaults.standard.bool(forKey: "onboardingComplete")
        let credential = KeychainCredentialStore()
        credentialStore = credential
        let history: any HistoryPersisting
        let recovery: any RecoveryPersisting
        if let sqlite = try? SQLiteHistoryStore() {
            history = sqlite
            recovery = sqlite
        } else {
            history = MemoryHistoryStore()
            recovery = MemoryRecoveryStore()
        }
        historyStore = history
        recoveryStore = recovery
        personalizationStore = PersonalizationStore()
        let context = AccessibilityContextReader()
        contextReader = context
        let baseCleaner = OpenAIResponsesCleaner(credentialStore: credential)
        coordinator = DictationCoordinator(
            audio: AVAudioCaptureService(),
            transcriber: OpenAIRealtimeTranscriber(credentialStore: credential),
            cleaner: PersonalizedCleanup(base: baseCleaner, store: personalizationStore),
            context: context,
            inserter: AccessibilityTextInserter(contextReader: context),
            history: history,
            recovery: recovery
        )
        shortcutMonitor = GlobalShortcutMonitor(
            onPushStart: { [weak self] in self?.startDictation() },
            onPushStop: { [weak self] in self?.stopDictation() },
            onHandsFree: { [weak self] in self?.toggleHandsFree() }
        )
        shortcutMonitor?.start()
        Task { await refreshAll() }
    }

    deinit { pollTask?.cancel() }

    func startDictation() {
        guard dictationState == .idle else { return }
        statusMessage = "Preparing microphone"
        Task {
            await coordinator.start(language: selectedLanguage, cleanupMode: cleanupMode)
            beginPolling()
        }
    }

    func stopDictation() {
        handsFreeCapTask?.cancel()
        Task { await coordinator.stop() }
    }

    func toggleHandsFree() {
        handsFree.toggle()
        if handsFree {
            startDictation()
            handsFreeCapTask = Task {
                try? await Task.sleep(for: .seconds(19 * 60))
                guard !Task.isCancelled else { return }
                statusMessage = "Hands-free stops in one minute"
                try? await Task.sleep(for: .seconds(60))
                guard !Task.isCancelled else { return }
                handsFree = false
                stopDictation()
            }
        } else {
            stopDictation()
        }
    }

    func cancelDictation() {
        Task {
            await coordinator.cancel()
            await refreshAll()
        }
    }

    func resetDictationState() {
        Task {
            await coordinator.reset()
            dictationState = await coordinator.state
        }
    }

    func completeOnboarding() {
        onboardingComplete = true
        UserDefaults.standard.set(true, forKey: "onboardingComplete")
    }

    func validateAndSaveKey(_ rawKey: String) async throws {
        let key = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty, let endpoint = URL(string: "https://api.openai.com/v1/models") else {
            throw CadenceError.invalidCredential
        }
        var request = URLRequest(url: endpoint)
        request.timeoutInterval = 10
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        let (_, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw CadenceError.offline }
        switch http.statusCode {
        case 200..<300: try await credentialStore.saveAPIKey(SensitiveValue(key))
        case 401: throw CadenceError.invalidCredential
        case 403: throw CadenceError.insufficientProviderAccess
        case 429: throw CadenceError.rateLimited
        default: throw CadenceError.providerUnavailable
        }
    }

    func removeKey() async throws { try await credentialStore.removeAPIKey() }

    func refreshAll() async {
        history = (try? await historyStore.search(HistoryQuery(text: historySearch, limit: 250))) ?? []
        recoveryItems = (try? await recoveryStore.pending(now: Date())) ?? []
        personalization = await personalizationStore.load()
    }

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

    func applyRetention(_ policy: RetentionPolicy) {
        retentionPolicy = policy
        Task {
            if let sqlite = historyStore as? SQLiteHistoryStore {
                try? await sqlite.setRetentionPolicy(policy)
            } else {
                try? await historyStore.enforceRetention(now: Date())
            }
            await refreshAll()
        }
    }

    func savePersonalization(_ update: (inout PersonalizationSnapshot) -> Void) {
        var value = personalization
        update(&value)
        Task {
            do {
                try await personalizationStore.update(value)
                personalization = value
                statusMessage = "Saved"
            } catch {
                statusMessage = "Could not save because an entry conflicts."
            }
        }
    }

    private func beginPolling() {
        pollTask?.cancel()
        pollTask = Task {
            while !Task.isCancelled {
                let next = await coordinator.state
                dictationState = next
                partialTranscript = await coordinator.partialTranscript
                statusMessage = next.statusText
                switch next {
                case .succeeded, .recoverableFailure, .fatalFailure:
                    await refreshAll()
                    return
                default: break
                }
                try? await Task.sleep(for: .milliseconds(60))
            }
        }
    }
}

extension DictationState {
    var statusText: String {
        switch self {
        case .idle: "Ready"
        case .preparing: "Preparing"
        case .listening: "Listening"
        case .committing: "Finishing transcript"
        case .cleaning: "Cleaning up"
        case .inserting: "Inserting"
        case .succeeded(_, let count): "Inserted \(count) words"
        case .recoverableFailure: "Your words are safe in Recovery"
        case .fatalFailure(_, let error): "\(error.code): \(error.recoverySuggestion)"
        }
    }

    var isListening: Bool {
        if case .listening = self { true } else { false }
    }
}
