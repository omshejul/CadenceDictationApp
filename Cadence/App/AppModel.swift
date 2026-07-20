import AppKit
import Foundation
import SwiftUI
import UniformTypeIdentifiers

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
    @Published var selectedLanguage =
        UserDefaults.standard.string(forKey: "language")
        ?? AppModel.defaultLanguage
    {
        didSet { UserDefaults.standard.set(selectedLanguage, forKey: "language") }
    }
    @Published var cleanupMode = CleanupMode.balanced
    @Published var contextEnabled = true {
        didSet { Task { await contextReader.setContextEnabled(contextEnabled) } }
    }
    @Published var retentionPolicy =
        RetentionPolicy(
            rawValue: UserDefaults.standard.string(forKey: "retentionPolicy") ?? "keep") ?? .keep
    @Published var historySearch = ""
    @Published private(set) var transformProposal: TransformProposal?
    @Published private(set) var isTransforming = false
    @Published private(set) var transformMessage = "Select text to rewrite, or place the caret to generate."
    @Published var launchAtLogin = LaunchAtLoginService.isEnabled
    @Published private(set) var utilityMessage = ""
    @Published private(set) var audioDevices = AudioDeviceCatalog.inputDevices()
    @Published var selectedAudioDeviceID: String? = UserDefaults.standard.string(forKey: "audioDeviceID") {
        didSet { UserDefaults.standard.set(selectedAudioDeviceID, forKey: "audioDeviceID") }
    }
    @Published var pushToTalkBinding =
        PushToTalkBinding(
            rawValue: UserDefaults.standard.string(forKey: "pushToTalkBinding") ?? "fn") ?? .function
    @Published private(set) var shortcutMessage = ""

    var dictionarySuggestions: [DictionarySuggestion] {
        DictionarySuggestionEngine.suggestions(
            observations: personalization.correctionObservations,
            existingDictionary: personalization.dictionary)
    }

    let credentialStore: any CredentialStoring
    private let historyStore: any HistoryPersisting
    private let recoveryStore: any RecoveryPersisting
    private let personalizationStore: PersonalizationStore
    private let contextReader: AccessibilityContextReader
    private let textInserter: any TextInserting
    private let historyCleaner: any CleaningUp
    private let coordinator: DictationCoordinator
    private let commandMode: CommandModeCoordinator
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
        let initialRetention =
            RetentionPolicy(
                rawValue: UserDefaults.standard.string(forKey: "retentionPolicy") ?? "keep") ?? .keep
        if let sqlite = try? SQLiteHistoryStore(retentionPolicy: initialRetention) {
            history = sqlite
            recovery = sqlite
        } else {
            history = MemoryHistoryStore(retentionPolicy: initialRetention)
            recovery = MemoryRecoveryStore()
        }
        historyStore = history
        recoveryStore = recovery
        personalizationStore = PersonalizationStore()
        let context = AccessibilityContextReader()
        contextReader = context
        let inserter = AccessibilityTextInserter(contextReader: context)
        textInserter = inserter
        let baseCleaner = OpenAIResponsesCleaner(credentialStore: credential)
        let personalizedCleaner = PersonalizedCleanup(base: baseCleaner, store: personalizationStore)
        historyCleaner = personalizedCleaner
        coordinator = DictationCoordinator(
            audio: AVAudioCaptureService(),
            transcriber: OpenAIRealtimeTranscriber(credentialStore: credential),
            cleaner: personalizedCleaner,
            context: context,
            inserter: inserter,
            history: history,
            recovery: recovery
        )
        commandMode = CommandModeCoordinator(
            selectionReader: context,
            contextReader: context,
            transformer: OpenAITransformService(credentialStore: credential),
            inserter: inserter
        )
        configureShortcutMonitor()
        Task { await refreshAll() }
    }

    private func configureShortcutMonitor() {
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
            onScratchpad: { NotificationCenter.default.post(name: .cadenceOpenScratchpad, object: nil) },
            pushBinding: pushToTalkBinding,
            transformBindings: configuredTransformBindings
        )
        shortcutMonitor?.start()
    }

    deinit { pollTask?.cancel() }

    private var configuredTransformBindings: [TransformShortcut: UUID] {
        personalization.transforms.reduce(into: [:]) { result, preset in
            if preset.isEnabled, let shortcut = preset.shortcut, result[shortcut] == nil {
                result[shortcut] = preset.id
            }
        }
    }

    func startDictation() {
        switch dictationState {
        case .idle:
            break
        case .succeeded, .recoverableFailure, .fatalFailure:
            Task {
                await coordinator.reset()
                dictationState = .idle
                startDictation()
            }
            return
        default:
            return
        }
        statusMessage = "Preparing microphone"
        Task {
            await coordinator.start(
                language: selectedLanguage, cleanupMode: cleanupMode, deviceID: selectedAudioDeviceID)
            beginPolling()
        }
    }

    func stopDictation() {
        handsFreeCapTask?.cancel()
        handsFree = false
        Task { await coordinator.stop() }
    }

    func toggleHandsFree() {
        handsFree.toggle()
        if handsFree {
            startDictation()
            handsFreeCapTask = Task {
                for elapsedSeconds in 1...HandsFreeSessionPolicy.maximumSecond {
                    try? await Task.sleep(for: .seconds(1))
                    guard !Task.isCancelled, handsFree else { return }
                    let devices = AudioDeviceCatalog.inputDevices()
                    guard
                        HandsFreeSessionPolicy.selectedDeviceIsAvailable(
                            selectedAudioDeviceID, devices: devices)
                    else {
                        selectedAudioDeviceID = nil
                        handsFree = false
                        utilityMessage =
                            "The selected microphone disconnected. Captured speech is being finished safely."
                        await coordinator.stop()
                        return
                    }
                    if elapsedSeconds == HandsFreeSessionPolicy.warningSecond {
                        statusMessage = "Hands-free stops in one minute"
                    }
                }
                guard !Task.isCancelled, handsFree else { return }
                handsFree = false
                await coordinator.stop()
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
        if let selectedAudioDeviceID,
            !audioDevices.contains(where: { $0.id == selectedAudioDeviceID })
        {
            self.selectedAudioDeviceID = nil
            utilityMessage = "The selected microphone disappeared; Cadence will use the system default."
        }
    }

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

    func pasteAgain(_ session: DictationSession) {
        guard let text = session.finalText ?? session.rawText, !text.isEmpty else { return }
        Task {
            let focus = await contextReader.snapshot()
            let result = await textInserter.insert(
                InsertionRequest(
                    insertionID: UUID(),
                    sessionID: SessionID(session.id),
                    text: text,
                    originalFocus: focus,
                    allowsSelectionReplacement: false
                ))
            statusMessage =
                result.confirmed
                ? "Pasted history into the focused app."
                : "Insertion was not confirmed; the text was copied to the clipboard."
        }
    }

    func retryRecovery(_ item: RecoveryItem) {
        Task {
            let focus = await contextReader.snapshot()
            let result = await textInserter.insert(
                InsertionRequest(
                    insertionID: UUID(),
                    sessionID: item.sessionID,
                    text: item.text,
                    originalFocus: focus,
                    allowsSelectionReplacement: false
                ))
            if result.confirmed {
                try? await recoveryStore.remove(id: item.id)
                statusMessage = "Recovered text inserted."
            } else {
                var updated = item
                updated.retryCount += 1
                try? await recoveryStore.save(updated)
                statusMessage = "Retry was unconfirmed; the text remains in Recovery and on the clipboard."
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
                        style: .neutral
                    ))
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
            if let sqlite = historyStore as? SQLiteHistoryStore {
                try? await sqlite.setRetentionPolicy(policy)
            } else if let memory = historyStore as? MemoryHistoryStore {
                try? await memory.setRetentionPolicy(policy)
            } else {
                try? await historyStore.enforceRetention(now: Date())
            }
            await refreshAll()
        }
    }

    func savePersonalization(_ update: (inout PersonalizationSnapshot) -> Void) {
        var value = personalization
        update(&value)
        personalization = value
        Task {
            do {
                try await personalizationStore.update(value)
                personalization = value
                configureShortcutMonitor()
                statusMessage = "Saved"
            } catch {
                personalization = await personalizationStore.load()
                statusMessage = "Could not save because an entry conflicts."
            }
        }
    }

    func recordCorrection(spokenForm: String, desiredOutput: String) {
        let spoken = spokenForm.trimmed
        let output = desiredOutput.trimmed
        guard !spoken.isEmpty, !output.isEmpty, spoken != output else {
            statusMessage = "A correction needs different spoken and desired text."
            return
        }
        savePersonalization { snapshot in
            snapshot.correctionObservations.append(
                CorrectionObservation(
                    id: UUID(), spokenForm: spoken, desiredOutput: output, createdAt: Date()))
            if snapshot.correctionObservations.count > 2_000 {
                snapshot.correctionObservations.removeFirst(
                    snapshot.correctionObservations.count - 2_000)
            }
        }
        statusMessage = "Correction recorded locally. Repeated corrections become suggestions."
    }

    func acceptDictionarySuggestion(_ suggestion: DictionarySuggestion) {
        savePersonalization { snapshot in
            snapshot.dictionary.append(
                DictionaryEntry(
                    id: UUID(), spokenForm: suggestion.spokenForm,
                    output: suggestion.desiredOutput, isEnabled: true))
            snapshot.correctionObservations.removeAll {
                DictionarySuggestionEngine.matches($0, suggestion)
            }
        }
    }

    func dismissDictionarySuggestion(_ suggestion: DictionarySuggestion) {
        savePersonalization { snapshot in
            snapshot.correctionObservations.removeAll {
                DictionarySuggestionEngine.matches($0, suggestion)
            }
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
                contextEnabled: contextEnabled
            )
            guard
                let url = saveURL(
                    title: "Export Redacted Diagnostics",
                    filename: "cadence-diagnostics.json",
                    allowedContentTypes: [.json]
                )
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
                    title: "Export Dictionary and Snippets",
                    filename: "cadence-personalization.json",
                    allowedContentTypes: [.json]
                )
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
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let archive = try PersonalizationArchiveService.decode(Data(contentsOf: url))
            let merged = PersonalizationArchiveService.merging(archive, into: personalization)
            let addedDictionary = merged.dictionary.count - personalization.dictionary.count
            let addedSnippets = merged.snippets.count - personalization.snippets.count
            Task {
                do {
                    try await personalizationStore.update(merged)
                    personalization = merged
                    utilityMessage =
                        "Imported \(addedDictionary) dictionary entries and \(addedSnippets) snippets."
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
                if let sqlite = historyStore as? SQLiteHistoryStore {
                    try await sqlite.repairIndexes()
                }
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

    func prepareDefaultTransform() {
        guard let preset = personalization.transforms.first(where: \.isEnabled) else {
            transformMessage = "Enable a transform first."
            return
        }
        prepareTransform(preset)
    }

    func prepareTransform(_ preset: TransformPreset) {
        guard !isTransforming else { return }
        isTransforming = true
        transformMessage = "Transforming selected text"
        Task {
            let focus = await contextReader.snapshot()
            guard preset.allows(bundleID: focus.bundleID) else {
                transformMessage = "This transform is not allowed in the focused application."
                isTransforming = false
                return
            }
            do {
                transformProposal = try await commandMode.prepare(preset: preset, language: selectedLanguage)
                transformMessage = "Review the change before accepting."
            } catch let error as CadenceError {
                transformMessage =
                    "\(error.code): Use an editable, non-secure field with at most 10,000 selected characters."
            } catch {
                transformMessage = "Transform failed. The selected text was not changed."
            }
            isTransforming = false
        }
    }

    func acceptTransform() {
        guard let proposal = transformProposal else { return }
        Task {
            let result = await commandMode.accept(proposal)
            if result.confirmed {
                transformMessage = "Transform inserted. Revert uses the destination app's Undo."
                transformProposal = nil
            } else {
                transformMessage =
                    "Focus changed or insertion was unconfirmed. The original text was not replaced."
            }
        }
    }

    func dismissTransform() {
        transformProposal = nil
        transformMessage = "Transform cancelled. The original text was not changed."
    }

    func revertLastTransform() {
        SystemUndoService.undo()
        transformMessage = "Sent Undo to the focused app."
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
                    let terminalMessage = statusMessage
                    try? await Task.sleep(for: .seconds(2))
                    guard !Task.isCancelled else { return }
                    await coordinator.reset()
                    dictationState = .idle
                    partialTranscript = ""
                    statusMessage = terminalMessage == "Ready" ? "Ready" : "Ready · \(terminalMessage)"
                    return
                default: break
                }
                try? await Task.sleep(for: .milliseconds(60))
            }
        }
    }

    private func saveURL(
        title: String,
        filename: String,
        allowedContentTypes: [UTType]
    ) -> URL? {
        let panel = NSSavePanel()
        panel.title = title
        panel.nameFieldStringValue = filename
        panel.allowedContentTypes = allowedContentTypes
        return panel.runModal() == .OK ? panel.url : nil
    }

    private static var defaultLanguage: String {
        let supported = Set(["en", "hi", "es", "fr", "de"])
        let code = Locale.current.language.languageCode?.identifier ?? "en"
        return supported.contains(code) ? code : "en"
    }
}

extension Notification.Name {
    static let cadenceOpenScratchpad = Notification.Name("com.omshejul.cadence.open-scratchpad")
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
