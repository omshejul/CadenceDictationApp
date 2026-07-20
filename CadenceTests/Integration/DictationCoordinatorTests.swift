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

    func testFR007FailedInsertionCreatesRecoveryItem() async throws {
        let recovery = MemoryRecoveryStore()
        let coordinator = DictationCoordinator(
            audio: FakeAudio(), transcriber: FakeTranscriber(finalText: "safe words"), cleaner: FakeCleaner(),
            context: FakeContext(), inserter: FakeInserter(confirmed: false), history: MemoryHistoryStore(),
            recovery: recovery
        )
        await coordinator.start()
        await coordinator.stop()
        guard case .recoverableFailure = await waitForTerminal(coordinator) else {
            return XCTFail("Expected recovery")
        }
        let recovered = try await recovery.pending(now: Date()).first?.text
        XCTAssertEqual(recovered, "Safe words.")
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
        XCTAssertEqual(DictationCoordinator.commitFinalTimeout, .seconds(10))
    }

    private func waitForTerminal(_ coordinator: DictationCoordinator) async -> DictationState {
        for _ in 0..<100 {
            let state = await coordinator.state
            switch state {
            case .succeeded, .recoverableFailure, .fatalFailure: return state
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
    func stop() async {}
}

private actor FakeTranscriber: Transcribing {
    nonisolated let events: AsyncThrowingStream<TranscriptionEvent, Error>
    private let continuation: AsyncThrowingStream<TranscriptionEvent, Error>.Continuation
    private let finalItems: [(String, String)]
    private var sessionID: SessionID?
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

private actor FakeCleaner: CleaningUp {
    func clean(_ request: CleanupRequest) async throws -> CleanupResult {
        CleanupResult(
            text: SemanticGuard.localFallback(request.transcript), usedFallback: true, promptVersion: "test")
    }
}

private actor FakeContext: ContextReading {
    func snapshot() async -> FocusSnapshot { .unavailable }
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
