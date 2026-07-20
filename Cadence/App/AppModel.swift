import Foundation
import SwiftUI

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var dictationState: DictationState = .idle
    @Published private(set) var history: [DictationSession] = []
    @Published private(set) var recoveryItems: [RecoveryItem] = []
    @Published private(set) var recordingLog = RecordingLogStore.load()
    @Published private(set) var partialTranscript = ""
    @Published private(set) var audioLevel: Float = 0
    @Published var personalization = PersonalizationSnapshot()
    @Published var onboardingComplete: Bool
    @Published var statusMessage = "Ready"
    @Published var handsFree = false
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
    @Published var transformProposal: TransformProposal?
    @Published var isTransforming = false
    @Published var transformMessage =
        "Select text to rewrite, or place the caret to generate."
    @Published var launchAtLogin = LaunchAtLoginService.isEnabled
    @Published var utilityMessage = ""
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
    let personalizationStore: PersonalizationStore
    let contextReader: AccessibilityContextReader
    let textInserter: any TextInserting
    let historyCleaner: any CleaningUp
    let coordinator: DictationCoordinator
    let commandMode: CommandModeCoordinator
    var pollTask: Task<Void, Never>?
    var levelTask: Task<Void, Never>?
    var shortcutMonitor: GlobalShortcutMonitor?
    var handsFreeCapTask: Task<Void, Never>?
    var lastLoggedState: DictationState?

    init() {
        onboardingComplete =
            ProcessInfo.processInfo.arguments.contains("--ui-testing")
            || UserDefaults.standard.bool(forKey: "onboardingComplete")

        let credential = KeychainCredentialStore()
        credentialStore = credential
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
        let personalization = PersonalizationStore()
        personalizationStore = personalization
        let context = AccessibilityContextReader()
        contextReader = context
        let inserter = AccessibilityTextInserter(contextReader: context)
        textInserter = inserter
        let cleaner = PersonalizedCleanup(
            base: OpenAIResponsesCleaner(credentialStore: credential), store: personalization)
        historyCleaner = cleaner
        let audio = AVAudioCaptureService()
        coordinator = DictationCoordinator(
            audio: audio,
            transcriber: OpenAIRealtimeTranscriber(credentialStore: credential),
            cleaner: cleaner,
            context: context,
            inserter: inserter,
            history: history,
            recovery: recovery)
        commandMode = CommandModeCoordinator(
            selectionReader: context,
            contextReader: context,
            transformer: OpenAITransformService(credentialStore: credential),
            inserter: inserter)

        configureShortcutMonitor()
        observeAudioLevels(audio.levels)
        Task { await refreshAll() }
    }

    deinit {
        pollTask?.cancel()
        levelTask?.cancel()
        handsFreeCapTask?.cancel()
    }

    func startDictation() {
        if dictationState.isTerminal {
            Task {
                await coordinator.reset()
                dictationState = .idle
                startDictation()
            }
            return
        }
        guard dictationState == .idle else { return }
        statusMessage = "Starting microphone"
        Task {
            beginPolling()
            await coordinator.start(
                language: selectedLanguage, cleanupMode: cleanupMode, deviceID: selectedAudioDeviceID)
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
        handsFreeCapTask?.cancel()
        handsFree = false
        Task { await coordinator.stop() }
    }

    func toggleHandsFree() {
        if handsFree {
            stopDictation()
            return
        }
        handsFree = true
        startDictation()
        handsFreeCapTask = Task {
            for second in 1...HandsFreeSessionPolicy.maximumSecond {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, handsFree else { return }
                guard
                    HandsFreeSessionPolicy.selectedDeviceIsAvailable(
                        selectedAudioDeviceID, devices: AudioDeviceCatalog.inputDevices())
                else {
                    selectedAudioDeviceID = nil
                    handsFree = false
                    utilityMessage =
                        "The selected microphone disconnected. Captured speech is being finished safely."
                    await coordinator.stop()
                    return
                }
                if second == HandsFreeSessionPolicy.warningSecond {
                    statusMessage = "Hands-free stops in one minute"
                }
            }
            guard !Task.isCancelled, handsFree else { return }
            handsFree = false
            await coordinator.stop()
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

    func refreshAll() async {
        history = (try? await historyStore.search(HistoryQuery(text: historySearch, limit: 250))) ?? []
        recoveryItems = (try? await recoveryStore.pending(now: Date())) ?? []
        personalization = await personalizationStore.load()
    }

    func configureShortcutMonitor() {
        shortcutMonitor?.stop()
        shortcutMonitor = GlobalShortcutMonitor(
            onPushStart: { [weak self] in self?.startDictation() },
            onPushStop: { [weak self] in self?.stopDictation() },
            onHandsFree: { [weak self] in self?.toggleHandsFree() },
            onCommandMode: { [weak self] in self?.prepareDefaultTransform() },
            onTransform: { [weak self] id in
                guard let preset = self?.personalization.transforms.first(where: { $0.id == id }) else {
                    return
                }
                self?.prepareTransform(preset)
            },
            onScratchpad: {
                NotificationCenter.default.post(name: .cadenceOpenScratchpad, object: nil)
            },
            pushBinding: pushToTalkBinding,
            transformBindings: transformBindings)
        shortcutMonitor?.start()
    }

    private var transformBindings: [TransformShortcut: UUID] {
        personalization.transforms.reduce(into: [:]) { result, preset in
            if preset.isEnabled, let shortcut = preset.shortcut, result[shortcut] == nil {
                result[shortcut] = preset.id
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

    func clearRecordingLog() {
        recordingLog = []
        RecordingLogStore.clear()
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
    static let cadenceOpenScratchpad = Notification.Name("com.omshejul.cadence.open-scratchpad")
    static let cadenceSelectHubSection = Notification.Name("com.omshejul.cadence.select-hub-section")
    static let cadenceFocusHubSearch = Notification.Name("com.omshejul.cadence.focus-hub-search")
}

extension DictationState {
    var statusText: String {
        switch self {
        case .idle: "Ready"
        case .preparing: "Starting microphone"
        case .listening: "Listening"
        case .committing: "Finishing transcript"
        case .cleaning: "Cleaning up"
        case .inserting: "Inserting"
        case .noSpeech: "No speech detected"
        case .succeeded(_, let count): "Inserted \(count) words"
        case .recoverableFailure: "Your words are safe in Recovery"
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
