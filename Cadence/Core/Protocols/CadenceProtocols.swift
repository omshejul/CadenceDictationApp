import Foundation

protocol AudioCapturing: Sendable {
    var levels: AsyncStream<AudioLevel> { get }
    var chunks: AsyncThrowingStream<AudioChunk, Error> { get }
    func start(sessionID: SessionID, deviceID: String?) async throws
    /// Stops capture and returns the last chunk sequence emitted for the active session.
    ///
    /// Consumers must drain through this checkpoint before committing transcription.
    func stop() async -> AudioCaptureCheckpoint?
}

protocol Transcribing: Sendable {
    func startSession(configuration: TranscriptionConfiguration) async throws
    func append(_ chunk: AudioChunk) async throws
    func commit() async throws
    var events: AsyncThrowingStream<TranscriptionEvent, Error> { get }
    func cancel() async
}

protocol CleaningUp: Sendable {
    func clean(_ request: CleanupRequest) async throws -> CleanupResult
}

protocol ContextReading: Sendable {
    func snapshot(includingSurroundingText: Bool) async -> FocusSnapshot
}

extension ContextReading {
    func snapshot() async -> FocusSnapshot {
        await snapshot(includingSurroundingText: false)
    }
}

protocol TextInserting: Sendable {
    func insert(_ request: InsertionRequest) async -> InsertionResult
}

protocol CredentialStoring: Sendable {
    func loadAPIKey() async throws -> SensitiveValue?
    func saveAPIKey(_ value: SensitiveValue) async throws
    func removeAPIKey() async throws
}

protocol APICostRecording: Sendable {
    func record(_ record: APICostRecord) async
    func summary() async -> APICostSummary
    func reset() async
}

protocol HistoryPersisting: Sendable {
    func save(_ session: DictationSession) async throws
    func search(_ query: HistoryQuery) async throws -> [DictationSession]
    func delete(id: UUID) async throws
    func deleteAll() async throws
    func setRetentionPolicy(_ policy: RetentionPolicy) async throws
    func enforceRetention(now: Date) async throws
}

protocol RecoveryPersisting: Sendable {
    func save(_ item: RecoveryItem) async throws
    func pending(now: Date) async throws -> [RecoveryItem]
    func remove(id: UUID) async throws
    func deleteAllRecovery() async throws
}
