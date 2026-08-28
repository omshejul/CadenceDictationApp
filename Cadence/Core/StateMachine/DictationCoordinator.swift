import Foundation

actor DictationCoordinator {
    static let commitFinalTimeout: Duration = .seconds(25)
    static let transcriptionDelay = TranscriptionDelay.minimal

    private let audio: any AudioCapturing
    private let transcriber: any Transcribing
    private let cleaner: any CleaningUp
    private let context: any ContextReading
    private let inserter: any TextInserting
    private let history: any HistoryPersisting
    private let recovery: any RecoveryPersisting
    private let clock = ContinuousClock()

    private var session: ActiveSession?
    private var transcript = TranscriptBuffer()
    private var completedSessionID: SessionID?
    private var eventTask: Task<Void, Never>?
    private var chunkTask: Task<Void, Never>?
    private var finalizeTask: Task<Void, Never>?
    private var audioChunkCount = 0
    private var audioByteCount = 0
    private var lastForwardedAudioSequence = 0
    private var audioDrainWaiter: AudioDrainWaiter?
    private var isStarting = false
    private var stopRequestedDuringStart: SessionID?

    private(set) var state: DictationState = .idle
    var partialTranscript: String { TranscriptScriptPolicy.latinized(transcript.preview) }
    var recordingMetrics: RecordingMetrics {
        RecordingMetrics(chunks: audioChunkCount, bytes: audioByteCount)
    }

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

    deinit {
        eventTask?.cancel()
        chunkTask?.cancel()
        finalizeTask?.cancel()
    }

    func start(
        language: String = "en",
        cleanupMode: CleanupMode = .balanced,
        postProcessingEnabled: Bool = true,
        appContextEnabled: Bool = true,
        deviceID: String? = nil
    ) async {
        guard state == .idle, !isStarting else { return }
        isStarting = true
        observeChunksIfNeeded()
        observeEventsIfNeeded()

        transcript.reset()
        audioChunkCount = 0
        audioByteCount = 0
        lastForwardedAudioSequence = 0
        releaseAudioDrainWaiter(success: false)
        completedSessionID = nil
        stopRequestedDuringStart = nil
        let id = SessionID()
        state = .preparing(id)
        session = ActiveSession(
            id: id, language: language, cleanupMode: cleanupMode,
            postProcessingEnabled: postProcessingEnabled, focus: .unavailable)
        isStarting = false
        async let capturedFocus = captureInitialFocus(
            includingSurroundingText: postProcessingEnabled && appContextEnabled)

        do {
            try await transcriber.startSession(
                configuration: TranscriptionConfiguration(
                    sessionID: id, language: language, delay: Self.transcriptionDelay))
            try await audio.start(sessionID: id, deviceID: deviceID)
            guard case .preparing(let current) = state, current == id else {
                _ = await audio.stop()
                await transcriber.cancel()
                return
            }
            state = .listening(id, startedAt: clock.now)
            updateFocus(await capturedFocus, sessionID: id)
            if stopRequestedDuringStart == id {
                stopRequestedDuringStart = nil
                await commit(sessionID: id)
            }
        } catch let error as CadenceError {
            _ = await audio.stop()
            await transcriber.cancel()
            state = .fatalFailure(id, error)
        } catch {
            _ = await audio.stop()
            await transcriber.cancel()
            state = .fatalFailure(id, .transcriptionFailed(code: "START"))
        }
    }

    private func updateFocus(_ focus: FocusSnapshot, sessionID: SessionID) {
        guard var active = session, active.id == sessionID else { return }
        active.updateFocus(focus)
        session = active
    }

    private func captureInitialFocus(includingSurroundingText: Bool) async -> FocusSnapshot {
        var focus = await context.snapshot(includingSurroundingText: includingSurroundingText)
        for _ in 0..<7 where focus.elementIdentifier == nil {
            try? await Task.sleep(for: .milliseconds(35))
            focus = await context.snapshot(includingSurroundingText: includingSurroundingText)
        }
        return focus
    }

    func stop() async {
        if case .preparing(let id) = state {
            stopRequestedDuringStart = id
            return
        }
        guard case .listening(let id, _) = state else { return }
        await commit(sessionID: id)
    }

    private func commit(sessionID id: SessionID) async {
        state = .committing(id)
        session?.stopRequestedAt = Date()
        let checkpoint = await audio.stop()
        guard await drainAudio(through: checkpoint, sessionID: id) else { return }
        guard state.sessionID == id else { return }
        do {
            try await transcriber.commit()
            scheduleFinalTimeout(for: id)
        } catch CadenceError.cancelled {
            await finishEmptySession(id: id)
        } catch {
            await recover(id: id, text: transcript.bestEffort, reason: .networkFailure)
        }
    }

    func cancel() async {
        let id = state.sessionID
        let completedText = transcript.bestEffort.trimmed
        finalizeTask?.cancel()
        finalizeTask = nil
        releaseAudioDrainWaiter(success: false)
        _ = await audio.stop()
        await transcriber.cancel()
        if let id, !completedText.isEmpty {
            await recover(id: id, text: completedText, reason: .cancelledAfterCompletion)
        } else {
            state = .idle
        }
    }

    func reset() async {
        guard !state.isActive else { return }
        finalizeTask?.cancel()
        finalizeTask = nil
        releaseAudioDrainWaiter(success: false)
        state = .idle
        session = nil
        transcript.reset()
        completedSessionID = nil
    }

    private func observeChunksIfNeeded() {
        guard chunkTask == nil else { return }
        chunkTask = Task { [weak self, audio] in
            do {
                for try await chunk in audio.chunks {
                    guard !Task.isCancelled, let self else { return }
                    try await self.forward(chunk, sessionID: chunk.sessionID)
                }
            } catch {
                guard !Task.isCancelled, let self else { return }
                await self.audioStreamFailed()
            }
        }
    }

    private func forward(_ chunk: AudioChunk, sessionID: SessionID) async throws {
        guard state.sessionID == sessionID else { return }
        audioChunkCount += 1
        audioByteCount += chunk.pcm16.count
        try await transcriber.append(chunk)
        lastForwardedAudioSequence = max(lastForwardedAudioSequence, chunk.sequence)
        if let waiter = audioDrainWaiter,
            waiter.sessionID == sessionID,
            lastForwardedAudioSequence >= waiter.finalSequence
        {
            releaseAudioDrainWaiter(success: true)
        }
    }

    private func drainAudio(
        through checkpoint: AudioCaptureCheckpoint?, sessionID: SessionID
    ) async -> Bool {
        guard let checkpoint else { return true }
        guard checkpoint.sessionID == sessionID else { return false }
        guard lastForwardedAudioSequence < checkpoint.finalSequence else { return true }
        return await withCheckedContinuation { continuation in
            audioDrainWaiter = AudioDrainWaiter(
                sessionID: sessionID,
                finalSequence: checkpoint.finalSequence,
                continuation: continuation)
        }
    }

    private func releaseAudioDrainWaiter(success: Bool) {
        audioDrainWaiter?.continuation.resume(returning: success)
        audioDrainWaiter = nil
    }

    private func observeEventsIfNeeded() {
        guard eventTask == nil else { return }
        eventTask = Task { [weak self, transcriber] in
            do {
                for try await event in transcriber.events {
                    guard !Task.isCancelled, let self else { return }
                    await self.handle(event)
                }
            } catch {
                guard !Task.isCancelled, let self else { return }
                await self.eventStreamFailed()
            }
        }
    }

    private func handle(_ event: TranscriptionEvent) async {
        let id = event.sessionID
        guard state.sessionID == id else { return }
        switch event {
        case .connected:
            break
        case .finalTranscriptionStarted:
            if case .committing = state { state = .transcribing(id) }
        case .itemCreated(_, let itemID, let previousItemID):
            transcript.record(itemID, after: previousItemID)
        case .partial(_, let itemID, let text):
            transcript.appendPartial(text, itemID: itemID)
        case .final(_, let itemID, let text):
            transcript.setFinal(text, itemID: itemID)
            if case .committing = state { scheduleFinalize(for: id) }
            if case .transcribing = state { scheduleFinalize(for: id) }
        case .failed(_, let error):
            let bestEffort = transcript.bestEffort.trimmed
            if error == .cancelled, bestEffort.isEmpty {
                await finishEmptySession(id: id)
                return
            }
            if bestEffort.isEmpty {
                state = .fatalFailure(id, error)
            } else {
                await recover(id: id, text: bestEffort, reason: .networkFailure)
            }
        }
    }

    private func scheduleFinalize(for id: SessionID) {
        finalizeTask?.cancel()
        finalizeTask = Task {
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            await self.finalize(id: id)
        }
    }

    private func scheduleFinalTimeout(for id: SessionID) {
        finalizeTask?.cancel()
        finalizeTask = Task {
            try? await Task.sleep(for: Self.commitFinalTimeout)
            guard !Task.isCancelled else { return }
            await self.commitTimedOut(id: id)
        }
    }

    private func finalize(id: SessionID) async {
        guard completedSessionID != id, var session, session.id == id else { return }
        let raw = TranscriptScriptPolicy.latinized(transcript.final.trimmed)
        guard !raw.isEmpty else {
            await finishEmptySession(id: id)
            return
        }

        let cleaned: CleanupResult
        if session.postProcessingEnabled {
            state = .cleaning(id, raw: raw)
            do {
                cleaned = try await cleaner.clean(
                    CleanupRequest(
                        sessionID: id,
                        mode: session.cleanupMode,
                        transcript: raw,
                        language: session.record.language,
                        appCategory: session.focus.category,
                        bundleID: session.focus.bundleID,
                        beforeCursor: session.focus.beforeCursor,
                        afterCursor: session.focus.afterCursor,
                        style: .neutral))
            } catch {
                cleaned = CleanupResult(text: raw, usedFallback: true, promptVersion: "local-fallback")
            }
        } else {
            cleaned = CleanupResult(text: raw, usedFallback: false, promptVersion: "disabled")
        }

        let finalText = TranscriptScriptPolicy.latinized(cleaned.text)
        state = .inserting(id, final: finalText)
        let result = await inserter.insert(
            InsertionRequest(
                insertionID: UUID(),
                sessionID: id,
                text: finalText,
                originalFocus: session.focus,
                allowsSelectionReplacement: false))
        guard completedSessionID != id else { return }
        completedSessionID = id

        let completedAt = Date()
        session.complete(at: completedAt, raw: raw, final: finalText, insertionResult: result)
        try? await history.save(session.record)
        try? await history.enforceRetention(now: completedAt)

        if result.confirmed {
            state = .succeeded(id, wordCount: cleaned.text.split(whereSeparator: \.isWhitespace).count)
        } else {
            await recover(
                id: id, text: cleaned.text,
                reason: result.recoveryReason ?? .insertionUnconfirmed)
        }
    }

    private func recover(id: SessionID, text: String, reason: RecoveryReason) async {
        guard !text.isEmpty else {
            state = .fatalFailure(id, .transcriptionFailed(code: "NO-RECOVERY"))
            return
        }
        try? await recovery.save(
            RecoveryItem(
                id: UUID(), sessionID: id, text: text, createdAt: Date(),
                expiresAt: Date().addingTimeInterval(86_400), retryCount: 0, reason: reason))
        state = .recoverableFailure(id, reason)
    }

    private func commitTimedOut(id: SessionID) async {
        guard state.sessionID == id else { return }
        switch state {
        case .committing, .transcribing: break
        default: return
        }
        guard !transcript.bestEffort.trimmed.isEmpty else {
            await finishEmptySession(id: id)
            return
        }
        await recover(id: id, text: transcript.bestEffort, reason: .networkFailure)
    }

    private func finishEmptySession(id: SessionID) async {
        _ = await audio.stop()
        finalizeTask?.cancel()
        finalizeTask = nil
        await transcriber.cancel()
        state = .noSpeech(id)
        session = nil
        transcript.reset()
        completedSessionID = nil
    }

    private func eventStreamFailed() async {
        guard let id = state.sessionID else { return }
        await streamFailed(sessionID: id, code: "STREAM")
    }

    private func audioStreamFailed() async {
        chunkTask = nil
        releaseAudioDrainWaiter(success: false)
        guard let id = state.sessionID else { return }
        await streamFailed(sessionID: id, code: "AUDIO")
    }

    private func streamFailed(sessionID id: SessionID, code: String) async {
        guard state.sessionID == id else { return }
        _ = await audio.stop()
        if transcript.bestEffort.isEmpty {
            state = .fatalFailure(id, .transcriptionFailed(code: code))
        } else {
            await recover(id: id, text: transcript.bestEffort, reason: .networkFailure)
        }
    }
}

private struct AudioDrainWaiter {
    let sessionID: SessionID
    let finalSequence: Int
    let continuation: CheckedContinuation<Bool, Never>
}

private struct ActiveSession {
    let id: SessionID
    private(set) var focus: FocusSnapshot
    let cleanupMode: CleanupMode
    let postProcessingEnabled: Bool
    var record: DictationSession
    var stopRequestedAt: Date?

    init(
        id: SessionID,
        language: String,
        cleanupMode: CleanupMode,
        postProcessingEnabled: Bool,
        focus: FocusSnapshot
    ) {
        self.id = id
        self.focus = focus
        self.cleanupMode = cleanupMode
        self.postProcessingEnabled = postProcessingEnabled
        record = DictationSession(
            id: id.rawValue, createdAt: Date(), completedAt: nil, durationSeconds: 0,
            language: language, appCategory: focus.category, bundleID: focus.bundleID,
            rawText: nil, finalText: nil, insertionStrategy: nil, status: "preparing",
            errorCode: nil, endToInsertMilliseconds: nil)
    }

    mutating func updateFocus(_ focus: FocusSnapshot) {
        self.focus = focus
        record.appCategory = focus.category
        record.bundleID = focus.bundleID
    }

    mutating func complete(
        at date: Date, raw: String, final: String, insertionResult: InsertionResult
    ) {
        record.completedAt = date
        record.durationSeconds = max(0, date.timeIntervalSince(record.createdAt))
        if let stopRequestedAt {
            record.endToInsertMilliseconds = max(0, Int(date.timeIntervalSince(stopRequestedAt) * 1_000))
        }
        record.rawText = raw
        record.finalText = final
        record.insertionStrategy = insertionResult.strategy
        record.status = insertionResult.confirmed ? "inserted" : "recoverable"
        record.errorCode = insertionResult.recoveryReason?.rawValue
    }
}

private struct TranscriptBuffer {
    private var itemOrder: [String] = []
    private var partialByItem: [String: String] = [:]
    private var finalByItem: [String: String] = [:]

    private(set) var preview = ""
    var final: String { joined(finalByItem) }
    var partial: String { joined(partialByItem).trimmed }
    var bestEffort: String { final.isEmpty ? partial : final }

    mutating func reset() {
        itemOrder.removeAll(keepingCapacity: true)
        partialByItem.removeAll(keepingCapacity: true)
        finalByItem.removeAll(keepingCapacity: true)
        preview = ""
    }

    mutating func record(_ itemID: String, after previousItemID: String?) {
        guard !itemOrder.contains(itemID) else { return }
        if let previousItemID, let index = itemOrder.firstIndex(of: previousItemID) {
            itemOrder.insert(itemID, at: index + 1)
        } else {
            itemOrder.append(itemID)
        }
    }

    mutating func appendPartial(_ text: String, itemID: String) {
        record(itemID, after: nil)
        partialByItem[itemID, default: ""] += text
        preview = joined(partialByItem)
    }

    mutating func setFinal(_ text: String, itemID: String) {
        record(itemID, after: nil)
        finalByItem[itemID] = text
        partialByItem.removeValue(forKey: itemID)
        preview = joined(finalByItem)
    }

    private func joined(_ values: [String: String]) -> String {
        let known = itemOrder.filter { values[$0] != nil }
        let unknown = values.keys.filter { !known.contains($0) }.sorted()
        return (known + unknown).compactMap { values[$0] }.joined(separator: " ")
    }
}

extension TranscriptionEvent {
    fileprivate var sessionID: SessionID {
        switch self {
        case .connected(let id), .finalTranscriptionStarted(let id),
            .itemCreated(let id, _, _), .partial(let id, _, _), .final(let id, _, _),
            .failed(let id, _):
            id
        }
    }
}
