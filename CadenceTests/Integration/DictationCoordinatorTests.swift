import XCTest

@testable import Cadence

final class DictationCoordinatorTests: XCTestCase {
    func testFR001ToFR007EndToEndPipelineInsertsAndPersistsExactlyOnce() async throws {
        let transcriber = FakeTranscriber(finalText: "hello cadence")
        let history = MemoryHistoryStore()
        let recovery = MemoryRecoveryStore()
        let inserter = FakeInserter(confirmed: true)
        let coordinator = DictationCoordinator(
            audio: FakeAudio(), transcriber: transcriber, cleaner: FakeCleaner(), context: FakeContext(),
            inserter: inserter, history: history, recovery: recovery
        )
        await coordinator.start()
        guard case .listening = await coordinator.state else { return XCTFail("Expected listening") }
        await coordinator.stop()
        let state = await waitForTerminal(coordinator)
        guard case .succeeded(_, let count) = state else { return XCTFail("Expected success, got \(state)") }
        XCTAssertEqual(count, 2)
        let insertCount = await inserter.insertCount
        let persisted = try await history.search(.recent).first?.finalText
        XCTAssertEqual(insertCount, 1)
        XCTAssertEqual(persisted, "Hello cadence.")
    }

    func testDisabledPostProcessingSkipsLunaAndUsesRawTranscript() async throws {
        let cleaner = CountingCleaner()
        let history = MemoryHistoryStore()
        let coordinator = DictationCoordinator(
            audio: FakeAudio(), transcriber: FakeTranscriber(finalText: "raw transcript"),
            cleaner: cleaner, context: FakeContext(), inserter: FakeInserter(confirmed: true),
            history: history, recovery: MemoryRecoveryStore())

        await coordinator.start(postProcessingEnabled: false)
        await coordinator.stop()
        guard case .succeeded = await waitForTerminal(coordinator) else {
            return XCTFail("Expected success")
        }

        let cleanupCalls = await cleaner.callCount
        let persisted = try await history.search(.recent).first?.finalText
        XCTAssertEqual(cleanupCalls, 0)
        XCTAssertEqual(persisted, "raw transcript")
    }

    func testNearbyTextCollectionRequiresPostProcessingAndAppContext() async {
        let configurations = [
            (postProcessing: false, appContext: false, expected: false),
            (postProcessing: false, appContext: true, expected: false),
            (postProcessing: true, appContext: false, expected: false),
            (postProcessing: true, appContext: true, expected: true),
        ]

        for configuration in configurations {
            let context = ContextOptionRecorder()
            let coordinator = DictationCoordinator(
                audio: FakeAudio(), transcriber: FakeTranscriber(finalText: "test"),
                cleaner: FakeCleaner(), context: context, inserter: FakeInserter(confirmed: true),
                history: MemoryHistoryStore(), recovery: MemoryRecoveryStore())

            await coordinator.start(
                postProcessingEnabled: configuration.postProcessing,
                appContextEnabled: configuration.appContext)

            let requestedValue = await context.lastRequestedValue
            XCTAssertEqual(
                requestedValue,
                configuration.expected,
                "Unexpected context collection for \(configuration)")
            await coordinator.cancel()
        }
    }

    func testHindiPipelinePersistsLatinScriptOnly() async throws {
        let history = MemoryHistoryStore()
        let coordinator = DictationCoordinator(
            audio: FakeAudio(), transcriber: FakeTranscriber(finalText: "यह ठीक है"),
            cleaner: FakeCleaner(), context: FakeContext(), inserter: FakeInserter(confirmed: true),
            history: history, recovery: MemoryRecoveryStore())

        await coordinator.start(language: "hi")
        await coordinator.stop()
        guard case .succeeded = await waitForTerminal(coordinator) else {
            return XCTFail("Expected success")
        }

        let persisted = try await history.search(.recent).first?.finalText ?? ""
        XCTAssertFalse(TranscriptScriptPolicy.containsDevanagari(persisted))
        XCTAssertTrue(persisted.range(of: #"^[A-Za-z .]+$"#, options: .regularExpression) != nil)
    }

    func testFR007FailedInsertionCreatesRecoveryItem() async throws {
        let recovery = MemoryRecoveryStore()
        let history = MemoryHistoryStore()
        let coordinator = DictationCoordinator(
            audio: FakeAudio(), transcriber: FakeTranscriber(finalText: "safe words"), cleaner: FakeCleaner(),
            context: FakeContext(), inserter: FakeInserter(confirmed: false), history: history,
            recovery: recovery
        )
        await coordinator.start()
        await coordinator.stop()
        guard case .recoverableFailure = await waitForTerminal(coordinator) else {
            return XCTFail("Expected recovery")
        }
        let recovered = try await recovery.pending(now: Date()).first?.text
        let saved = try await history.search(.recent).first
        XCTAssertEqual(recovered, "Safe words.")
        XCTAssertEqual(saved?.errorCode, RecoveryReason.insertionUnconfirmed.rawValue)
    }

    func testFR003OutOfOrderCompletedItemsAreReconciledBeforeSingleInsertion() async throws {
        let history = MemoryHistoryStore()
        let inserter = FakeInserter(confirmed: true)
        let coordinator = DictationCoordinator(
            audio: FakeAudio(),
            transcriber: FakeTranscriber(finalItems: [("b", "world"), ("a", "hello")]),
            cleaner: FakeCleaner(), context: FakeContext(), inserter: inserter,
            history: history, recovery: MemoryRecoveryStore()
        )
        await coordinator.start()
        await coordinator.stop()
        guard case .succeeded = await waitForTerminal(coordinator) else { return XCTFail("Expected success") }
        let persisted = try await history.search(.recent).first?.finalText
        let insertCount = await inserter.insertCount
        XCTAssertEqual(persisted, "Hello world.")
        XCTAssertEqual(insertCount, 1)
    }

    func testFR003PartialDeltasAccumulateButFinalDoesNotDuplicateThem() async throws {
        let history = MemoryHistoryStore()
        let coordinator = DictationCoordinator(
            audio: FakeAudio(), transcriber: DeltaTranscriber(), cleaner: FakeCleaner(),
            context: FakeContext(), inserter: FakeInserter(confirmed: true),
            history: history, recovery: MemoryRecoveryStore())
        await coordinator.start()
        await coordinator.stop()
        try? await Task.sleep(for: .milliseconds(20))
        let preview = await coordinator.partialTranscript
        XCTAssertEqual(preview, "Hello")
        guard case .succeeded = await waitForTerminal(coordinator) else { return XCTFail("Expected success") }
        let saved = try await history.search(.recent)
        XCTAssertEqual(saved.first?.finalText, "Hello.")
    }

    func testFR003CommitHasBoundedFinalTimeout() {
        XCTAssertEqual(DictationCoordinator.commitFinalTimeout, .seconds(25))
    }

    func testFR003EmptyAudioCommitShowsNoSpeechWithoutRecovery() async throws {
        let recovery = MemoryRecoveryStore()
        let coordinator = DictationCoordinator(
            audio: FakeAudio(), transcriber: EmptyCommitTranscriber(), cleaner: FakeCleaner(),
            context: FakeContext(), inserter: FakeInserter(confirmed: true),
            history: MemoryHistoryStore(), recovery: recovery)

        await coordinator.start()
        await coordinator.stop()
        for _ in 0..<50 {
            if case .noSpeech = await coordinator.state { break }
            try? await Task.sleep(for: .milliseconds(10))
        }

        let state = await coordinator.state
        let recovered = try await recovery.pending(now: Date())
        guard case .noSpeech = state else { return XCTFail("Expected no-speech feedback") }
        XCTAssertTrue(recovered.isEmpty)
    }

    func testFR003ConsecutiveSessionsReuseOneStreamObserver() async throws {
        let transcriber = FakeTranscriber(finalText: "hello cadence")
        let inserter = FakeInserter(confirmed: true)
        let coordinator = DictationCoordinator(
            audio: FakeAudio(), transcriber: transcriber, cleaner: FakeCleaner(), context: FakeContext(),
            inserter: inserter, history: MemoryHistoryStore(), recovery: MemoryRecoveryStore()
        )

        for _ in 0..<2 {
            await coordinator.start()
            guard case .listening = await coordinator.state else {
                return XCTFail("Expected listening")
            }
            await coordinator.stop()
            guard case .succeeded = await waitForTerminal(coordinator) else {
                return XCTFail("Expected success")
            }
            await coordinator.reset()
        }

        let insertCount = await inserter.insertCount
        XCTAssertEqual(insertCount, 2)
    }

    func testFR003ConsecutiveSessionsKeepReceivingAudioChunks() async throws {
        let audio = EmittingAudio()
        let coordinator = DictationCoordinator(
            audio: audio, transcriber: FakeTranscriber(finalText: "hello cadence"),
            cleaner: FakeCleaner(), context: FakeContext(), inserter: FakeInserter(confirmed: true),
            history: MemoryHistoryStore(), recovery: MemoryRecoveryStore())

        for _ in 0..<3 {
            await coordinator.start()
            for _ in 0..<50 {
                let metrics = await coordinator.recordingMetrics
                if metrics.chunks > 0 { break }
                try? await Task.sleep(for: .milliseconds(10))
            }
            let metrics = await coordinator.recordingMetrics
            XCTAssertEqual(metrics.chunks, 1)
            await coordinator.stop()
            guard case .succeeded = await waitForTerminal(coordinator) else {
                return XCTFail("Expected success")
            }
            await coordinator.reset()
        }
    }

    func testFR003CommitWaitsForFinalCapturedChunkToReachTranscriber() async {
        let audio = StopDrainAudio()
        let probe = DrainOrderingProbe()
        let coordinator = DictationCoordinator(
            audio: audio, transcriber: DrainOrderingTranscriber(probe: probe),
            cleaner: FakeCleaner(), context: FakeContext(),
            inserter: FakeInserter(confirmed: true), history: MemoryHistoryStore(),
            recovery: MemoryRecoveryStore())

        await coordinator.start()
        let stopTask = Task { await coordinator.stop() }
        for _ in 0..<100 where !(await probe.appendStarted) {
            try? await Task.sleep(for: .milliseconds(2))
        }

        let appendStarted = await probe.appendStarted
        let commitCalledBeforeRelease = await probe.commitCalled
        XCTAssertTrue(appendStarted)
        XCTAssertFalse(commitCalledBeforeRelease)

        await probe.releaseAppend()
        await stopTask.value
        guard case .succeeded = await waitForTerminal(coordinator) else {
            return XCTFail("Expected the drained session to succeed")
        }
        let committedBeforeAppendFinished = await probe.committedBeforeAppendFinished
        XCTAssertFalse(committedBeforeAppendFinished)
    }

    func testFR001ConcurrentStartsCreateOnlyOneSession() async throws {
        let transcriber = FakeTranscriber(finalText: "hello cadence")
        let coordinator = DictationCoordinator(
            audio: FakeAudio(), transcriber: transcriber, cleaner: FakeCleaner(),
            context: SlowContext(), inserter: FakeInserter(confirmed: true),
            history: MemoryHistoryStore(), recovery: MemoryRecoveryStore())

        async let first: Void = coordinator.start()
        try await Task.sleep(for: .milliseconds(1))
        async let second: Void = coordinator.start()
        _ = await (first, second)

        let startCount = await transcriber.startCount
        XCTAssertEqual(startCount, 1)
    }

    func testRetriesTransientlyUnavailableInsertionTarget() async {
        let target = FocusSnapshot(
            processID: 42, bundleID: "com.openai.codex", elementIdentifier: "composer",
            selection: TextRange(location: 0, length: 0), beforeCursor: "", afterCursor: "",
            isSecure: false, category: .aiPrompting)
        let context = TransientFocusContext(target: target)
        let inserter = FocusCapturingInserter()
        let coordinator = DictationCoordinator(
            audio: FakeAudio(), transcriber: FakeTranscriber(finalText: "hello cadence"),
            cleaner: FakeCleaner(), context: context, inserter: inserter,
            history: MemoryHistoryStore(), recovery: MemoryRecoveryStore())

        await coordinator.start()
        await coordinator.stop()
        _ = await waitForTerminal(coordinator)

        let captured = await inserter.originalFocus
        let attempts = await context.attempts
        XCTAssertEqual(captured?.processID, 42)
        XCTAssertEqual(captured?.bundleID, "com.openai.codex")
        XCTAssertEqual(captured?.elementIdentifier, "composer")
        XCTAssertEqual(attempts, 2)
    }

    func testRecordingStartsWhileInsertionFocusIsStillBeingCaptured() async {
        let context = GatedContext()
        let audioProbe = AudioStartProbe()
        let coordinator = DictationCoordinator(
            audio: ProbedAudio(probe: audioProbe),
            transcriber: FakeTranscriber(finalText: "hello cadence"), cleaner: FakeCleaner(),
            context: context, inserter: FakeInserter(confirmed: true),
            history: MemoryHistoryStore(), recovery: MemoryRecoveryStore())

        let startTask = Task { await coordinator.start() }
        for _ in 0..<50 where !(await audioProbe.didStart) {
            try? await Task.sleep(for: .milliseconds(2))
        }

        let didStart = await audioProbe.didStart
        XCTAssertTrue(didStart, "Audio capture must not wait for context lookup")
        await context.release()
        await startTask.value
        await coordinator.cancel()
    }

    func testShortcutReleaseDuringAudioStartupStillCommitsTheSession() async {
        let gate = AudioStartGate()
        let coordinator = DictationCoordinator(
            audio: GatedStartAudio(gate: gate),
            transcriber: FakeTranscriber(finalText: "captured from key down"),
            cleaner: FakeCleaner(), context: FakeContext(),
            inserter: FakeInserter(confirmed: true), history: MemoryHistoryStore(),
            recovery: MemoryRecoveryStore())

        let startTask = Task { await coordinator.start() }
        for _ in 0..<50 {
            if case .preparing = await coordinator.state { break }
            try? await Task.sleep(for: .milliseconds(2))
        }
        await coordinator.stop()
        await gate.release()
        await startTask.value

        guard case .succeeded = await waitForTerminal(coordinator) else {
            return XCTFail("A key-up during startup must commit instead of being ignored")
        }
    }

    func testHighAccuracyTranscriptionIsVisibleWhileItRuns() async {
        let transcriber = FinalTranscriptionTranscriber()
        let coordinator = DictationCoordinator(
            audio: FakeAudio(), transcriber: transcriber, cleaner: FakeCleaner(),
            context: FakeContext(), inserter: FakeInserter(confirmed: true),
            history: MemoryHistoryStore(), recovery: MemoryRecoveryStore())

        await coordinator.start()
        await coordinator.stop()
        for _ in 0..<50 {
            if case .transcribing = await coordinator.state { break }
            try? await Task.sleep(for: .milliseconds(2))
        }
        guard case .transcribing = await coordinator.state else {
            return XCTFail("Expected visible high-accuracy finalization state")
        }

        await transcriber.finish(text: "recovered foreground speech")
        guard case .succeeded = await waitForTerminal(coordinator) else {
            return XCTFail("Expected recovered speech to finish normally")
        }
    }

    func testLunaPostProcessingIsVisibleWhileItRuns() async {
        let cleaner = GatedCleaner()
        let coordinator = DictationCoordinator(
            audio: FakeAudio(), transcriber: FakeTranscriber(finalText: "hello cadence"),
            cleaner: cleaner, context: FakeContext(), inserter: FakeInserter(confirmed: true),
            history: MemoryHistoryStore(), recovery: MemoryRecoveryStore())

        await coordinator.start(postProcessingEnabled: true)
        await coordinator.stop()
        for _ in 0..<100 {
            if case .cleaning = await coordinator.state { break }
            try? await Task.sleep(for: .milliseconds(5))
        }
        let processingState = await coordinator.state
        guard case .cleaning = processingState else {
            return XCTFail("Expected visible Luna post-processing state")
        }
        XCTAssertEqual(processingState.statusText, "Post-processing with Luna")

        await cleaner.finish()
        guard case .succeeded = await waitForTerminal(coordinator) else {
            return XCTFail("Expected post-processing to finish normally")
        }
    }

    func testProviderFailureRecoversUsablePartialTranscript() async throws {
        let recovery = MemoryRecoveryStore()
        let coordinator = DictationCoordinator(
            audio: FakeAudio(), transcriber: PartialFailureTranscriber(),
            cleaner: FakeCleaner(), context: FakeContext(),
            inserter: FakeInserter(confirmed: true), history: MemoryHistoryStore(),
            recovery: recovery)

        await coordinator.start()
        await coordinator.stop()

        guard case .recoverableFailure = await waitForTerminal(coordinator) else {
            return XCTFail("Expected the partial transcript to be recovered")
        }
        let recovered = try await recovery.pending(now: Date()).first?.text
        XCTAssertEqual(recovered, "usable partial words")
    }

    func testCancellationRecoversWordsAlreadyReceived() async throws {
        let recovery = MemoryRecoveryStore()
        let coordinator = DictationCoordinator(
            audio: FakeAudio(), transcriber: PartialDuringRecordingTranscriber(),
            cleaner: FakeCleaner(), context: FakeContext(),
            inserter: FakeInserter(confirmed: true), history: MemoryHistoryStore(),
            recovery: recovery)

        await coordinator.start()
        for _ in 0..<50 where await coordinator.partialTranscript.isEmpty {
            try? await Task.sleep(for: .milliseconds(5))
        }
        await coordinator.cancel()

        guard case .recoverableFailure = await coordinator.state else {
            return XCTFail("Expected cancellation to preserve received words")
        }
        let recovered = try await recovery.pending(now: Date()).first?.text
        XCTAssertEqual(recovered, "words before cancellation")
    }

    private func waitForTerminal(_ coordinator: DictationCoordinator) async -> DictationState {
        for _ in 0..<100 {
            let state = await coordinator.state
            switch state {
            case .noSpeech, .succeeded, .recoverableFailure, .fatalFailure: return state
            default: try? await Task.sleep(for: .milliseconds(10))
            }
        }
        return await coordinator.state
    }
}

private final class FakeAudio: @unchecked Sendable, AudioCapturing {
    let levels: AsyncStream<AudioLevel>
    let chunks: AsyncThrowingStream<AudioChunk, Error>
    init() {
        levels = AsyncStream { $0.finish() }
        chunks = AsyncThrowingStream { _ in }
    }
    func start(sessionID: SessionID, deviceID: String?) async throws {
        _ = sessionID
        _ = deviceID
    }
    func stop() async -> AudioCaptureCheckpoint? { nil }
}

private final class EmittingAudio: @unchecked Sendable, AudioCapturing {
    let levels: AsyncStream<AudioLevel>
    let chunks: AsyncThrowingStream<AudioChunk, Error>
    private let continuation: AsyncThrowingStream<AudioChunk, Error>.Continuation
    private var sessionID: SessionID?

    init() {
        levels = AsyncStream { $0.finish() }
        let stream = AsyncThrowingStream<AudioChunk, Error>.makeStream()
        chunks = stream.stream
        continuation = stream.continuation
    }

    func start(sessionID: SessionID, deviceID: String?) async throws {
        _ = deviceID
        self.sessionID = sessionID
        continuation.yield(
            AudioChunk(sessionID: sessionID, sequence: 1, pcm16: Data(repeating: 1, count: 32)))
    }

    func stop() async -> AudioCaptureCheckpoint? {
        sessionID.map { AudioCaptureCheckpoint(sessionID: $0, finalSequence: 1) }
    }
}

private actor StopDrainAudio: AudioCapturing {
    nonisolated let levels = AsyncStream<AudioLevel> { $0.finish() }
    nonisolated let chunks: AsyncThrowingStream<AudioChunk, Error>
    private let continuation: AsyncThrowingStream<AudioChunk, Error>.Continuation
    private var sessionID: SessionID?
    private var didEmitFinalChunk = false

    init() {
        let stream = AsyncThrowingStream<AudioChunk, Error>.makeStream()
        chunks = stream.stream
        continuation = stream.continuation
    }

    func start(sessionID: SessionID, deviceID: String?) async throws {
        _ = deviceID
        self.sessionID = sessionID
        didEmitFinalChunk = false
    }

    func stop() async -> AudioCaptureCheckpoint? {
        guard let sessionID else { return nil }
        let shouldEmit = !didEmitFinalChunk
        didEmitFinalChunk = true
        if shouldEmit {
            continuation.yield(
                AudioChunk(
                    sessionID: sessionID, sequence: 1,
                    pcm16: Data(repeating: 1, count: 32)))
        }
        return AudioCaptureCheckpoint(sessionID: sessionID, finalSequence: 1)
    }
}

private actor DrainOrderingProbe {
    private(set) var appendStarted = false
    private(set) var appendFinished = false
    private(set) var commitCalled = false
    private(set) var committedBeforeAppendFinished = false
    private var appendReleased = false
    private var appendContinuation: CheckedContinuation<Void, Never>?

    func waitDuringAppend() async {
        appendStarted = true
        if !appendReleased {
            await withCheckedContinuation { appendContinuation = $0 }
        }
        appendFinished = true
    }

    func releaseAppend() {
        appendReleased = true
        appendContinuation?.resume()
        appendContinuation = nil
    }

    func recordCommit() {
        commitCalled = true
        committedBeforeAppendFinished = !appendFinished
    }
}

private actor DrainOrderingTranscriber: Transcribing {
    nonisolated let events: AsyncThrowingStream<TranscriptionEvent, Error>
    private let continuation: AsyncThrowingStream<TranscriptionEvent, Error>.Continuation
    private let probe: DrainOrderingProbe
    private var sessionID: SessionID?

    init(probe: DrainOrderingProbe) {
        self.probe = probe
        let stream = AsyncThrowingStream<TranscriptionEvent, Error>.makeStream()
        events = stream.stream
        continuation = stream.continuation
    }

    func startSession(configuration: TranscriptionConfiguration) async throws {
        sessionID = configuration.sessionID
    }

    func append(_ chunk: AudioChunk) async throws {
        _ = chunk
        await probe.waitDuringAppend()
    }

    func commit() async throws {
        await probe.recordCommit()
        if let sessionID {
            continuation.yield(
                .final(sessionID, itemID: "final", text: "complete drained transcript"))
        }
    }

    func cancel() async {}
}

private actor AudioStartProbe {
    private(set) var didStart = false
    func markStarted() { didStart = true }
}

private final class ProbedAudio: @unchecked Sendable, AudioCapturing {
    let levels = AsyncStream<AudioLevel> { $0.finish() }
    let chunks = AsyncThrowingStream<AudioChunk, Error> { _ in }
    private let probe: AudioStartProbe

    init(probe: AudioStartProbe) { self.probe = probe }

    func start(sessionID: SessionID, deviceID: String?) async throws {
        _ = sessionID
        _ = deviceID
        await probe.markStarted()
    }

    func stop() async -> AudioCaptureCheckpoint? { nil }
}

private actor AudioStartGate {
    private var isReleased = false
    private var continuation: CheckedContinuation<Void, Never>?

    func wait() async {
        if !isReleased {
            await withCheckedContinuation { continuation = $0 }
        }
    }

    func release() {
        isReleased = true
        continuation?.resume()
        continuation = nil
    }
}

private final class GatedStartAudio: @unchecked Sendable, AudioCapturing {
    let levels = AsyncStream<AudioLevel> { $0.finish() }
    let chunks = AsyncThrowingStream<AudioChunk, Error> { _ in }
    private let gate: AudioStartGate

    init(gate: AudioStartGate) { self.gate = gate }

    func start(sessionID: SessionID, deviceID: String?) async throws {
        _ = sessionID
        _ = deviceID
        await gate.wait()
    }

    func stop() async -> AudioCaptureCheckpoint? { nil }
}

private actor FakeTranscriber: Transcribing {
    nonisolated let events: AsyncThrowingStream<TranscriptionEvent, Error>
    private let continuation: AsyncThrowingStream<TranscriptionEvent, Error>.Continuation
    private let finalItems: [(String, String)]
    private var sessionID: SessionID?
    private(set) var startCount = 0
    init(finalText: String) {
        let stream = AsyncThrowingStream<TranscriptionEvent, Error>.makeStream()
        events = stream.stream
        continuation = stream.continuation
        finalItems = [("item-1", finalText)]
    }
    init(finalItems: [(String, String)]) {
        let stream = AsyncThrowingStream<TranscriptionEvent, Error>.makeStream()
        events = stream.stream
        continuation = stream.continuation
        self.finalItems = finalItems
    }
    func startSession(configuration: TranscriptionConfiguration) async throws {
        startCount += 1
        sessionID = configuration.sessionID
    }
    func append(_ chunk: AudioChunk) async throws { _ = chunk }
    func commit() async throws {
        if let sessionID {
            let logicalOrder = finalItems.sorted { $0.0 < $1.0 }
            for (index, item) in logicalOrder.enumerated() {
                continuation.yield(
                    .itemCreated(
                        sessionID,
                        itemID: item.0,
                        previousItemID: index == 0 ? nil : logicalOrder[index - 1].0))
            }
            for item in finalItems { continuation.yield(.final(sessionID, itemID: item.0, text: item.1)) }
        }
    }
    func cancel() async {}
}

private actor SlowContext: ContextReading {
    func snapshot(includingSurroundingText _: Bool) async -> FocusSnapshot {
        try? await Task.sleep(for: .milliseconds(30))
        return .unavailable
    }
}

private actor GatedContext: ContextReading {
    private var released = false
    private var continuation: CheckedContinuation<Void, Never>?

    func snapshot(includingSurroundingText _: Bool) async -> FocusSnapshot {
        if !released {
            await withCheckedContinuation { continuation = $0 }
        }
        return FocusSnapshot(
            processID: 42, bundleID: "com.openai.codex", elementIdentifier: "composer",
            selection: nil, beforeCursor: "", afterCursor: "", isSecure: false,
            category: .aiPrompting)
    }

    func release() {
        released = true
        continuation?.resume()
        continuation = nil
    }
}

private actor TransientFocusContext: ContextReading {
    private let target: FocusSnapshot
    private(set) var attempts = 0

    init(target: FocusSnapshot) { self.target = target }

    func snapshot(includingSurroundingText _: Bool) -> FocusSnapshot {
        attempts += 1
        return attempts == 1 ? .unavailable : target
    }
}

private actor ContextOptionRecorder: ContextReading {
    private(set) var lastRequestedValue: Bool?

    func snapshot(includingSurroundingText: Bool) -> FocusSnapshot {
        lastRequestedValue = includingSurroundingText
        return FocusSnapshot(
            processID: 42, bundleID: "com.openai.codex", elementIdentifier: "composer",
            selection: TextRange(location: 0, length: 0),
            beforeCursor: includingSurroundingText ? "Nearby text" : "",
            afterCursor: "", isSecure: false, category: .aiPrompting)
    }
}

private actor FocusCapturingInserter: TextInserting {
    private(set) var originalFocus: FocusSnapshot?

    func insert(_ request: InsertionRequest) -> InsertionResult {
        originalFocus = request.originalFocus
        return InsertionResult(confirmed: true, strategy: .paste, recoveryReason: nil)
    }
}

private actor DeltaTranscriber: Transcribing {
    nonisolated let events: AsyncThrowingStream<TranscriptionEvent, Error>
    private let continuation: AsyncThrowingStream<TranscriptionEvent, Error>.Continuation
    private var sessionID: SessionID?
    init() {
        let stream = AsyncThrowingStream<TranscriptionEvent, Error>.makeStream()
        events = stream.stream
        continuation = stream.continuation
    }
    func startSession(configuration: TranscriptionConfiguration) async throws {
        sessionID = configuration.sessionID
    }
    func append(_ chunk: AudioChunk) async throws { _ = chunk }
    func commit() async throws {
        guard let sessionID else { return }
        continuation.yield(.partial(sessionID, itemID: "a", text: "Hel"))
        continuation.yield(.partial(sessionID, itemID: "a", text: "lo"))
        Task {
            try? await Task.sleep(for: .milliseconds(30))
            continuation.yield(.final(sessionID, itemID: "a", text: "Hello"))
        }
    }
    func cancel() async {}
}

private actor EmptyCommitTranscriber: Transcribing {
    nonisolated let events: AsyncThrowingStream<TranscriptionEvent, Error>
    private let continuation: AsyncThrowingStream<TranscriptionEvent, Error>.Continuation
    private var sessionID: SessionID?

    init() {
        let stream = AsyncThrowingStream<TranscriptionEvent, Error>.makeStream()
        events = stream.stream
        continuation = stream.continuation
    }

    func startSession(configuration: TranscriptionConfiguration) async throws {
        sessionID = configuration.sessionID
    }

    func append(_ chunk: AudioChunk) async throws { _ = chunk }

    func commit() async throws {
        if let sessionID { continuation.yield(.failed(sessionID, .cancelled)) }
    }

    func cancel() async {}
}

private actor FinalTranscriptionTranscriber: Transcribing {
    nonisolated let events: AsyncThrowingStream<TranscriptionEvent, Error>
    private let continuation: AsyncThrowingStream<TranscriptionEvent, Error>.Continuation
    private var sessionID: SessionID?

    init() {
        let stream = AsyncThrowingStream<TranscriptionEvent, Error>.makeStream()
        events = stream.stream
        continuation = stream.continuation
    }

    func startSession(configuration: TranscriptionConfiguration) async throws {
        sessionID = configuration.sessionID
    }

    func append(_ chunk: AudioChunk) async throws { _ = chunk }

    func commit() async throws {
        if let sessionID { continuation.yield(.finalTranscriptionStarted(sessionID)) }
    }

    func finish(text: String) {
        if let sessionID {
            continuation.yield(.final(sessionID, itemID: "fallback", text: text))
        }
    }

    func cancel() async {}
}

private actor PartialFailureTranscriber: Transcribing {
    nonisolated let events: AsyncThrowingStream<TranscriptionEvent, Error>
    private let continuation: AsyncThrowingStream<TranscriptionEvent, Error>.Continuation
    private var sessionID: SessionID?

    init() {
        let stream = AsyncThrowingStream<TranscriptionEvent, Error>.makeStream()
        events = stream.stream
        continuation = stream.continuation
    }

    func startSession(configuration: TranscriptionConfiguration) async throws {
        sessionID = configuration.sessionID
    }

    func append(_ chunk: AudioChunk) async throws { _ = chunk }

    func commit() async throws {
        guard let sessionID else { return }
        continuation.yield(
            .partial(sessionID, itemID: "partial", text: "usable partial words"))
        continuation.yield(.failed(sessionID, .offline))
    }

    func cancel() async {}
}

private actor PartialDuringRecordingTranscriber: Transcribing {
    nonisolated let events: AsyncThrowingStream<TranscriptionEvent, Error>
    private let continuation: AsyncThrowingStream<TranscriptionEvent, Error>.Continuation

    init() {
        let stream = AsyncThrowingStream<TranscriptionEvent, Error>.makeStream()
        events = stream.stream
        continuation = stream.continuation
    }

    func startSession(configuration: TranscriptionConfiguration) async throws {
        continuation.yield(
            .partial(
                configuration.sessionID, itemID: "partial",
                text: "words before cancellation"))
    }

    func append(_ chunk: AudioChunk) async throws { _ = chunk }
    func commit() async throws {}
    func cancel() async {}
}

private actor FakeCleaner: CleaningUp {
    func clean(_ request: CleanupRequest) async throws -> CleanupResult {
        CleanupResult(
            text: SemanticGuard.localFallback(request.transcript), usedFallback: true, promptVersion: "test")
    }
}

private actor CountingCleaner: CleaningUp {
    private(set) var callCount = 0

    func clean(_ request: CleanupRequest) async throws -> CleanupResult {
        callCount += 1
        return CleanupResult(text: "processed", usedFallback: false, promptVersion: "test")
    }
}

private actor GatedCleaner: CleaningUp {
    private var continuation: CheckedContinuation<Void, Never>?

    func clean(_ request: CleanupRequest) async throws -> CleanupResult {
        await withCheckedContinuation { continuation in
            self.continuation = continuation
        }
        return CleanupResult(text: request.transcript, usedFallback: false, promptVersion: "test")
    }

    func finish() {
        continuation?.resume()
        continuation = nil
    }
}

private actor FakeContext: ContextReading {
    func snapshot(includingSurroundingText _: Bool) async -> FocusSnapshot { .unavailable }
}

private actor FakeInserter: TextInserting {
    private(set) var insertCount = 0
    private let confirmed: Bool
    init(confirmed: Bool) { self.confirmed = confirmed }
    func insert(_ request: InsertionRequest) async -> InsertionResult {
        _ = request
        insertCount += 1
        return InsertionResult(
            confirmed: confirmed,
            strategy: confirmed ? .accessibility : .clipboardRecovery,
            recoveryReason: confirmed ? nil : .insertionUnconfirmed
        )
    }
}
