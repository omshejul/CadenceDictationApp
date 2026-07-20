import Foundation

protocol AudioCapturing: Sendable {
    var levels: AsyncStream<AudioLevel> { get }
    var chunks: AsyncThrowingStream<AudioChunk, Error> { get }
    func start(sessionID: SessionID, deviceID: String?) async throws
    func stop() async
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
    func snapshot() async -> FocusSnapshot
}

protocol TextInserting: Sendable {
    func insert(_ request: InsertionRequest) async -> InsertionResult
}

protocol CredentialStoring: Sendable {
    func loadAPIKey() async throws -> SensitiveValue?
    func saveAPIKey(_ value: SensitiveValue) async throws
    func removeAPIKey() async throws
}

protocol HistoryPersisting: Sendable {
    func save(_ session: DictationSession) async throws
    func search(_ query: HistoryQuery) async throws -> [DictationSession]
    func delete(id: UUID) async throws
    func enforceRetention(now: Date) async throws
}

protocol RecoveryPersisting: Sendable {
    func save(_ item: RecoveryItem) async throws
    func pending(now: Date) async throws -> [RecoveryItem]
    func remove(id: UUID) async throws
}

protocol SelectionReading: Sendable {
    func selectedText(maximumLength: Int) async -> SelectionSnapshot?
}

protocol TextTransforming: Sendable {
    func transform(_ request: TransformRequest) async throws -> TransformResult
}
