import Foundation
import SwiftUI

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var dictationState: DictationState = .idle
    @Published private(set) var history: [DictationSession] = []
    @Published private(set) var recoveryItems: [RecoveryItem] = []
    @Published private(set) var recordingLog = RecordingLogStore.load()
    @Published private(set) var apiCostSummary = APICostSummary.zero
    @Published private(set) var partialTranscript = ""
    @Published private(set) var audioLevel: Float = 0
    @Published private(set) var activeMicrophoneName: String?
    @Published var onboardingComplete: Bool
    @Published var statusMessage = "Ready"
    @Published var selectedLanguage =
        UserDefaults.standard.string(forKey: "language") ?? AppModel.defaultLanguage
    {
        didSet { UserDefaults.standard.set(selectedLanguage, forKey: "language") }
    }
    @Published var cleanupMode = CleanupMode.balanced
    @Published var contextEnabled = true {
        didSet { Task { await contextReader.setContextEnabled(contextEnabled) } }
    }
    @Published var retentionPolicy = AppModel.storedRetentionPolicy
    @Published var historySearch = ""
    @Published var audioDevices = AudioDeviceCatalog.inputDevices()
    @Published var selectedAudioDeviceID = UserDefaults.standard.string(forKey: "audioDeviceID") {
        didSet { UserDefaults.standard.set(selectedAudioDeviceID, forKey: "audioDeviceID") }
    }
    @Published var pushToTalkBinding =
        PushToTalkBinding(rawValue: UserDefaults.standard.string(forKey: "pushToTalkBinding") ?? "fn")
        ?? .function
    @Published var shortcutMessage = ""

    let credentialStore: any CredentialStoring
    let historyStore: any HistoryPersisting
    let recoveryStore: any RecoveryPersisting
    let contextReader: AccessibilityContextReader
    let textInserter: any TextInserting
    let apiCostLedger: any APICostRecording
    let coordinator: DictationCoordinator
    var pollTask: Task<Void, Never>?
    var levelTask: Task<Void, Never>?
    var activeInputTask: Task<Void, Never>?
    var shortcutMonitor: GlobalShortcutMonitor?
    var lastLoggedState: DictationState?
    private var pushToTalkHeld = false

    init() {
        onboardingComplete =
            ProcessInfo.processInfo.arguments.contains("--ui-testing")
            || UserDefaults.standard.bool(forKey: "onboardingComplete")

        let credential = KeychainCredentialStore()
        let costs = APICostLedger()
        credentialStore = credential
        apiCostLedger = costs
        let history: any HistoryPersisting
        let recovery: any RecoveryPersisting
        if let sqlite = try? SQLiteHistoryStore(retentionPolicy: Self.storedRetentionPolicy) {
            history = sqlite
            recovery = sqlite
        } else {
            history = MemoryHistoryStore(retentionPolicy: Self.storedRetentionPolicy)
            recovery = MemoryRecoveryStore()
        }
        historyStore = history
        recoveryStore = recovery
        let context = AccessibilityContextReader()
        contextReader = context
        let inserter = AccessibilityTextInserter(contextReader: context)
        textInserter = inserter
        let audio = AVAudioCaptureService()
        coordinator = DictationCoordinator(
            audio: audio,
            transcriber: OpenAIRealtimeTranscriber(
                credentialStore: credential, costRecorder: costs),
            cleaner: OpenAIResponsesCleaner(
                credentialStore: credential, costRecorder: costs),
            context: context,
            inserter: inserter,
            history: history,
            recovery: recovery)
        configureShortcutMonitor()
        observeAudioLevels(audio.levels)
        observeActiveInput(audio.activeInputs)
        if let selectedAudioDeviceID,
            !audioDevices.contains(where: { $0.id == selectedAudioDeviceID })
        {
            self.selectedAudioDeviceID = nil
        }
        Task { await refreshAll() }
    }

    deinit {
        pollTask?.cancel()
        levelTask?.cancel()
        activeInputTask?.cancel()
    }

    func startDictation(startedFromShortcut: Bool = false) {
        if dictationState.isTerminal {
            Task {
                await coordinator.reset()
                dictationState = .idle
                startDictation(startedFromShortcut: startedFromShortcut)
            }
            return
        }
        guard dictationState == .idle else { return }
        guard PermissionCenter.hasAccessibilityAccess else {
            statusMessage = "Accessibility permission is required to paste into other apps"
            PermissionCenter.requestAccessibilityPrompt()
            return
        }
        statusMessage = "Starting microphone"
        activeMicrophoneName = nil
        Task {
            beginPolling()
            await coordinator.start(
                language: selectedLanguage, cleanupMode: cleanupMode,
                deviceID: selectedAudioDeviceID)
            if startedFromShortcut, !pushToTalkHeld {
                await coordinator.stop()
            }
        }
    }

    func performDictationAction() {
        if dictationState.isListening {
            stopDictation()
        } else if dictationState.isActive {
            cancelDictation()
        } else {
            startDictation()
        }
    }

    func stopDictation() {
        Task { await coordinator.stop() }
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

    func refreshAll() async {
        history = (try? await historyStore.search(HistoryQuery(text: historySearch, limit: 250))) ?? []
        recoveryItems = (try? await recoveryStore.pending(now: Date())) ?? []
        apiCostSummary = await apiCostLedger.summary()
    }

    func configureShortcutMonitor() {
        shortcutMonitor?.stop()
        shortcutMonitor = GlobalShortcutMonitor(
            onPushStart: { [weak self] in
                self?.pushToTalkHeld = true
                self?.startDictation(startedFromShortcut: true)
            },
            onPushStop: { [weak self] in
                self?.pushToTalkHeld = false
                self?.stopDictation()
            },
            pushBinding: pushToTalkBinding)
        shortcutMonitor?.start()
    }

    private func beginPolling() {
        pollTask?.cancel()
        pollTask = Task {
            while !Task.isCancelled {
                let next = await coordinator.state
                dictationState = next
                partialTranscript = await coordinator.partialTranscript
                if !next.isListening { audioLevel = 0 }
                statusMessage = next.statusText
                if next != lastLoggedState {
                    let metrics = await coordinator.recordingMetrics
                    record(next, metrics: metrics)
                    lastLoggedState = next
                }
                if next.isTerminal {
                    await refreshAll()
                    let terminalMessage = statusMessage
                    try? await Task.sleep(for: .seconds(2))
                    guard !Task.isCancelled else { return }
                    await coordinator.reset()
                    dictationState = .idle
                    partialTranscript = ""
                    statusMessage = "Ready · \(terminalMessage)"
                    return
                }
                try? await Task.sleep(for: .milliseconds(60))
            }
        }
    }

    private func observeAudioLevels(_ levels: AsyncStream<AudioLevel>) {
        levelTask = Task { [weak self] in
            for await level in levels {
                guard !Task.isCancelled else { return }
                self?.audioLevel = min(max(level.rms * 14, 0), 1)
            }
        }
    }

    private func observeActiveInput(_ inputs: AsyncStream<AudioInputDevice>) {
        activeInputTask = Task { [weak self] in
            for await input in inputs {
                guard !Task.isCancelled else { return }
                self?.activeMicrophoneName = input.name
            }
        }
    }

    private func record(_ state: DictationState, metrics: RecordingMetrics) {
        guard let sessionID = state.sessionID else { return }
        recordingLog.insert(
            RecordingLogEntry(
                id: UUID(), sessionID: sessionID.rawValue, timestamp: Date(),
                state: state.statusText, audioChunks: metrics.chunks, audioBytes: metrics.bytes),
            at: 0)
        recordingLog = Array(recordingLog.prefix(250))
        RecordingLogStore.save(recordingLog)
    }

    private static var storedRetentionPolicy: RetentionPolicy {
        RetentionPolicy(rawValue: UserDefaults.standard.string(forKey: "retentionPolicy") ?? "keep")
            ?? .keep
    }

    private static var defaultLanguage: String {
        let supported = Set(["en", "hi", "es", "fr", "de"])
        let code = Locale.current.language.languageCode?.identifier ?? "en"
        return supported.contains(code) ? code : "en"
    }
}

extension Notification.Name {
    static let cadenceSelectHubSection = Notification.Name("com.omshejul.cadence.select-hub-section")
}

extension DictationState {
    var statusText: String {
        switch self {
        case .idle: "Ready"
        case .preparing: "Starting microphone"
        case .listening: "Listening"
        case .committing: "Finishing transcript"
        case .recovering: "Recovering speech"
        case .cleaning: "Cleaning up"
        case .inserting: "Inserting"
        case .noSpeech: "No speech detected"
        case .succeeded(_, let count): "Inserted \(count) words"
        case .recoverableFailure(_, let reason):
            switch reason {
            case .accessibilityDenied: "Allow Accessibility access to paste automatically"
            case .focusChanged: "The target app changed · text copied"
            case .insertionUnconfirmed: "Could not confirm paste · text copied"
            default: "Your words are safe in Recovery"
            }
        case .fatalFailure(_, let error): "\(error.code): \(error.recoverySuggestion)"
        }
    }

    var isListening: Bool {
        if case .listening = self { true } else { false }
    }

    var isTerminal: Bool {
        switch self {
        case .noSpeech, .succeeded, .recoverableFailure, .fatalFailure: true
        default: false
        }
    }
}
