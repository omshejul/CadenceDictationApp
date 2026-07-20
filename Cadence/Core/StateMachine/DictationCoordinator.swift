import Foundation

actor DictationCoordinator {
    private let audio: any AudioCapturing
    private let transcriber: any Transcribing
    private let cleaner: any CleaningUp
    private let context: any ContextReading
    private let inserter: any TextInserting
    private let history: any HistoryPersisting
    private let recovery: any RecoveryPersisting
    private let clock = ContinuousClock()
    private var originalFocus = FocusSnapshot.unavailable
    private var activeSession: DictationSession?
    private var eventTask: Task<Void, Never>?
    private var chunkTask: Task<Void, Never>?
    private var finalByItem: [String: String] = [:]
    private var partialByItem: [String: String] = [:]
    private var itemOrder: [String] = []
    private var finalizeTask: Task<Void, Never>?
    private var insertedSessionIDs: Set<SessionID> = []
    private var activeCleanupMode = CleanupMode.balanced
    private var stopRequestedAt: Date?
    static let commitFinalTimeout: Duration = .seconds(10)
    private(set) var state: DictationState = .idle
    private(set) var partialTranscript = ""

    init(
        audio: any AudioCapturing,
        transcriber: any Transcribing,
        cleaner: any CleaningUp,
        context: any ContextReading,
        inserter: any TextInserting,
        history: any HistoryPersisting,
        recovery: any RecoveryPersisting
    ) {
        self.audio = audio
        self.transcriber = transcriber
        self.cleaner = cleaner
        self.context = context
        self.inserter = inserter
        self.history = history
        self.recovery = recovery
    }

    func start(language: String = "en", cleanupMode: CleanupMode = .balanced, deviceID: String? = nil) async {
        guard state == .idle else { return }
        let id = SessionID()
        activeCleanupMode = cleanupMode
        stopRequestedAt = nil
        partialTranscript = ""
        itemOrder.removeAll(keepingCapacity: true)
        state = .preparing(id)
        originalFocus = await context.snapshot()
        activeSession = DictationSession(
            id: id.rawValue,
            createdAt: Date(),
            completedAt: nil,
            durationSeconds: 0,
            language: language,
            appCategory: originalFocus.category,
            bundleID: originalFocus.bundleID,
            rawText: nil,
            finalText: nil,
            insertionStrategy: nil,
            status: "preparing",
            errorCode: nil,
            endToInsertMilliseconds: nil
        )
        do {
            try await transcriber.startSession(
                configuration: TranscriptionConfiguration(sessionID: id, language: language, delay: .medium)
            )
            try await audio.start(sessionID: id, deviceID: deviceID)
            state = .listening(id, startedAt: clock.now)
            observeChunks(for: id)
            observeEvents(for: id)
        } catch let error as CadenceError {
            state = .fatalFailure(id, error)
        } catch {
            state = .fatalFailure(id, .transcriptionFailed(code: "START"))
        }
    }

    func stop() async {
        guard case .listening(let id, _) = state else { return }
        state = .committing(id)
        stopRequestedAt = Date()
        await audio.stop()
        chunkTask?.cancel()
        do {
            try await transcriber.commit()
            finalizeTask?.cancel()
            finalizeTask = Task {
                try? await Task.sleep(for: Self.commitFinalTimeout)
                guard !Task.isCancelled else { return }
                await self.commitTimedOut(id: id)
            }
        } catch {
            await recover(id: id, text: assembledBestEffort(), reason: .networkFailure)
        }
    }

    func cancel() async {
        let completedText = assembledFinal()
        let id = state.sessionID
        eventTask?.cancel()
        chunkTask?.cancel()
        finalizeTask?.cancel()
        await audio.stop()
        await transcriber.cancel()
        if let id, !completedText.isEmpty {
            await recover(id: id, text: completedText, reason: .cancelledAfterCompletion)
        } else {
            state = .idle
        }
    }

    func reset() {
        guard !state.isActive else { return }
        state = .idle
        activeSession = nil
        finalByItem.removeAll()
        partialByItem.removeAll()
        itemOrder.removeAll()
        partialTranscript = ""
    }

    private func observeChunks(for id: SessionID) {
        chunkTask = Task { [audio, transcriber] in
            do {
                for try await chunk in audio.chunks {
                    guard !Task.isCancelled, chunk.sessionID == id else { continue }
                    try await transcriber.append(chunk)
                }
            } catch {
                await self.handleStreamFailure(id: id, code: "AUDIO")
            }
        }
    }

    private func observeEvents(for id: SessionID) {
        eventTask = Task { [transcriber] in
            do {
                for try await event in transcriber.events {
                    guard !Task.isCancelled else { return }
                    await self.handle(event, expected: id)
                }
            } catch {
                await self.handleStreamFailure(id: id, code: "STREAM")
            }
        }
    }

    private func handle(_ event: TranscriptionEvent, expected id: SessionID) async {
        guard event.sessionID == id, state.sessionID == id else { return }
        switch event {
        case .connected:
            return
        case .itemCreated(_, let itemID, let previousItemID):
            recordItem(itemID, after: previousItemID)
        case .partial(_, let itemID, let text):
            recordItem(itemID, after: nil)
            partialByItem[itemID, default: ""] += text
            partialTranscript = orderedKeys(for: partialByItem).compactMap { partialByItem[$0] }.joined(
                separator: " ")
        case .final(_, let itemID, let text):
            recordItem(itemID, after: nil)
            finalByItem[itemID] = text
            partialByItem.removeValue(forKey: itemID)
            partialTranscript = orderedKeys(for: finalByItem).compactMap { finalByItem[$0] }.joined(
                separator: " ")
            if case .committing = state {
                finalizeTask?.cancel()
                finalizeTask = Task {
                    try? await Task.sleep(for: .milliseconds(150))
                    guard !Task.isCancelled else { return }
                    await self.finalize(id: id)
                }
            }
        case .failed(_, let error):
            let text = assembledFinal()
            if text.isEmpty {
                state = .fatalFailure(id, error)
            } else {
                await recover(id: id, text: text, reason: .networkFailure)
            }
        }
    }

    private func finalize(id: SessionID) async {
        guard !insertedSessionIDs.contains(id) else { return }
        let raw = assembledFinal().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else {
            state = .fatalFailure(id, .transcriptionFailed(code: "EMPTY"))
            return
        }
        state = .cleaning(id, raw: raw)
        let cleaned: CleanupResult
        do {
            cleaned = try await cleaner.clean(
                CleanupRequest(
                    sessionID: id,
                    mode: activeCleanupMode,
                    transcript: raw,
                    language: activeSession?.language ?? "en",
                    appCategory: originalFocus.category,
                    bundleID: originalFocus.bundleID,
                    beforeCursor: originalFocus.beforeCursor,
                    afterCursor: originalFocus.afterCursor,
                    style: .neutral
                )
            )
        } catch {
            cleaned = CleanupResult(text: raw, usedFallback: true, promptVersion: "local-fallback")
        }
        state = .inserting(id, final: cleaned.text)
        let result = await inserter.insert(
            InsertionRequest(
                insertionID: UUID(),
                sessionID: id,
                text: cleaned.text,
                originalFocus: originalFocus,
                allowsSelectionReplacement: false
            )
        )
        guard !insertedSessionIDs.contains(id) else { return }
        insertedSessionIDs.insert(id)
        var session = activeSession
        let completedAt = Date()
        session?.completedAt = completedAt
        if let createdAt = session?.createdAt {
            session?.durationSeconds = max(0, completedAt.timeIntervalSince(createdAt))
        }
        if let stopRequestedAt {
            session?.endToInsertMilliseconds = max(
                0, Int(completedAt.timeIntervalSince(stopRequestedAt) * 1_000))
        }
        session?.rawText = raw
        session?.finalText = cleaned.text
        session?.insertionStrategy = result.strategy
        session?.status = result.confirmed ? "inserted" : "recoverable"
        if let session {
            try? await history.save(session)
            try? await history.enforceRetention(now: completedAt)
        }
        if result.confirmed {
            state = .succeeded(id, wordCount: cleaned.text.split(whereSeparator: { $0.isWhitespace }).count)
        } else {
            await recover(id: id, text: cleaned.text, reason: result.recoveryReason ?? .insertionUnconfirmed)
        }
    }

    private func recover(id: SessionID, text: String, reason: RecoveryReason) async {
        guard !text.isEmpty else {
            state = .fatalFailure(id, .transcriptionFailed(code: "NO-RECOVERY"))
            return
        }
        let item = RecoveryItem(
            id: UUID(),
            sessionID: id,
            text: text,
            createdAt: Date(),
            expiresAt: Date().addingTimeInterval(86_400),
            retryCount: 0,
            reason: reason
        )
        try? await recovery.save(item)
        state = .recoverableFailure(id, reason)
    }

    private func assembledFinal() -> String {
        orderedKeys(for: finalByItem).compactMap { finalByItem[$0] }.joined(separator: " ")
    }

    private func assembledBestEffort() -> String {
        let completed = assembledFinal()
        if !completed.isEmpty { return completed }
        return orderedKeys(for: partialByItem).compactMap { partialByItem[$0] }.joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func recordItem(_ itemID: String, after previousItemID: String?) {
        guard !itemOrder.contains(itemID) else { return }
        if let previousItemID, let index = itemOrder.firstIndex(of: previousItemID) {
            itemOrder.insert(itemID, at: index + 1)
        } else {
            itemOrder.append(itemID)
        }
    }

    private func orderedKeys<T>(for values: [String: T]) -> [String] {
        let known = itemOrder.filter { values[$0] != nil }
        return known + values.keys.filter { !known.contains($0) }.sorted()
    }

    private func commitTimedOut(id: SessionID) async {
        guard case .committing(let current) = state, current == id else { return }
        await recover(id: id, text: assembledBestEffort(), reason: .networkFailure)
    }

    private func handleStreamFailure(id: SessionID, code: String) async {
        guard state.sessionID == id else { return }
        await audio.stop()
        let text = assembledBestEffort()
        if text.isEmpty {
            state = .fatalFailure(id, .transcriptionFailed(code: code))
        } else {
            await recover(id: id, text: text, reason: .networkFailure)
        }
    }
}

extension DictationState {
    fileprivate var isActive: Bool {
        switch self {
        case .preparing, .listening, .committing, .cleaning, .inserting: true
        default: false
        }
    }
}

extension TranscriptionEvent {
    fileprivate var sessionID: SessionID {
        switch self {
        case .connected(let id), .itemCreated(let id, _, _), .partial(let id, _, _),
            .final(let id, _, _), .failed(let id, _):
            id
        }
    }
}
