import Foundation

actor OpenAIRealtimeTranscriber: Transcribing {
    nonisolated let events: AsyncThrowingStream<TranscriptionEvent, Error>
    private let continuation: AsyncThrowingStream<TranscriptionEvent, Error>.Continuation
    private let credentialStore: any CredentialStoring
    private let urlSession: URLSession
    private let costRecorder: any APICostRecording
    private var socket: URLSessionWebSocketTask?
    private var connectionTask: Task<Void, Never>?
    private var receiveTask: Task<Void, Never>?
    private var reconnectTask: Task<Void, Never>?
    private var configuration: TranscriptionConfiguration?
    private var didCommit = false
    private var bufferedChunks: [AudioChunk] = []
    private var sentChunkCount = 0
    private var isReady = false
    private var connectionError: CadenceError?
    private var isReconnecting = false
    private var deliveredFinal = false
    private var sessionUpdateGeneration = 0
    private var activeTranscriptionModel = OpenAIRealtimeTranscriber.previewTranscriptionModel
    private var realtimeCandidate: (itemID: String, text: String)?
    private var realtimePartialByItem: [String: String] = [:]

    static let reconnectDelays: [Duration] = [
        .milliseconds(500), .seconds(1), .seconds(2), .seconds(4),
    ]
    static let connectionIntent = "transcription"
    static let previewTranscriptionModel = "gpt-live-transcribe"
    static let finalTranscriptionModel = "gpt-transcribe"
    static let noiseReductionType = "far_field"
    static let sessionUpdateTimeout: Duration = .seconds(3)

    init(
        credentialStore: any CredentialStoring, urlSession: URLSession = .shared,
        costRecorder: any APICostRecording = NullAPICostRecorder()
    ) {
        self.credentialStore = credentialStore
        self.urlSession = urlSession
        self.costRecorder = costRecorder
        let stream = AsyncThrowingStream<TranscriptionEvent, Error>.makeStream()
        events = stream.stream
        continuation = stream.continuation
    }

    func startSession(configuration: TranscriptionConfiguration) async throws {
        await cancel()
        self.configuration = configuration
        didCommit = false
        deliveredFinal = false
        activeTranscriptionModel = Self.previewTranscriptionModel
        realtimeCandidate = nil
        realtimePartialByItem.removeAll(keepingCapacity: true)
        bufferedChunks.removeAll(keepingCapacity: true)
        sentChunkCount = 0
        isReady = false
        connectionError = nil
        connectionTask = Task { [weak self] in
            await self?.openInitialConnection(configuration)
        }
    }

    func append(_ chunk: AudioChunk) async throws {
        guard chunk.sessionID == configuration?.sessionID, !didCommit else { return }
        bufferedChunks.append(chunk)
        guard isReady else { return }
        let payload = AudioAppend(type: "input_audio_buffer.append", audio: chunk.pcm16.base64EncodedString())
        do {
            try await send(payload)
            sentChunkCount = bufferedChunks.count
        } catch {
            isReady = false
            beginReconnectIfAllowed()
        }
    }

    func commit() async throws {
        guard !didCommit else { return }
        guard let configuration else { throw CadenceError.offline }
        guard bufferedChunks.contains(where: { !$0.pcm16.isEmpty }) else {
            throw CadenceError.cancelled
        }
        didCommit = true
        continuation.yield(.finalTranscriptionStarted(configuration.sessionID))

        guard connectionError == nil, socket != nil, isReady else {
            connectionTask?.cancel()
            connectionTask = nil
            recordRealtimeFailure(connectionError ?? .offline)
            return
        }
        do {
            let generation = sessionUpdateGeneration
            try await sendSessionUpdate(
                configuration, model: Self.finalTranscriptionModel, delay: nil)
            try await waitForSessionUpdate(after: generation)
            activeTranscriptionModel = Self.finalTranscriptionModel
            try await send(EventType(type: "input_audio_buffer.commit"))
        } catch {
            recordRealtimeFailure(.offline)
        }
    }

    func cancel() async {
        connectionTask?.cancel()
        connectionTask = nil
        receiveTask?.cancel()
        receiveTask = nil
        reconnectTask?.cancel()
        reconnectTask = nil
        socket?.cancel(with: .normalClosure, reason: nil)
        socket = nil
        configuration = nil
        didCommit = false
        bufferedChunks.removeAll(keepingCapacity: false)
        sentChunkCount = 0
        isReady = false
        connectionError = nil
        isReconnecting = false
        deliveredFinal = false
        sessionUpdateGeneration = 0
        activeTranscriptionModel = Self.previewTranscriptionModel
        realtimeCandidate = nil
        realtimePartialByItem.removeAll(keepingCapacity: false)
    }

    private func openInitialConnection(_ configuration: TranscriptionConfiguration) async {
        do {
            try await connect(configuration: configuration, replayAudio: false)
        } catch is CancellationError {
            return
        } catch let error as CadenceError {
            connectionError = error
            if didCommit { recordRealtimeFailure(error) }
        } catch {
            let failure = CadenceError.providerUnavailable
            connectionError = failure
            if didCommit { recordRealtimeFailure(failure) }
        }
    }

    private func connect(configuration: TranscriptionConfiguration, replayAudio: Bool) async throws {
        guard let credential = try await credentialStore.loadAPIKey() else {
            throw CadenceError.missingCredential
        }
        guard
            let endpoint = URL(
                string: "wss://api.openai.com/v1/realtime?intent=\(Self.connectionIntent)")
        else {
            throw CadenceError.providerUnavailable
        }
        socket?.cancel(with: .goingAway, reason: nil)
        let token = credential.withValue { $0 }
        var request = URLRequest(url: endpoint)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let socket = urlSession.webSocketTask(with: request)
        self.socket = socket
        isReady = false
        connectionError = nil
        socket.resume()
        receiveTask?.cancel()
        receiveTask = Task { [weak self] in await self?.receiveLoop() }
        let generation = sessionUpdateGeneration
        try await sendSessionUpdate(
            configuration, model: Self.previewTranscriptionModel, delay: configuration.delay)
        try await waitForSessionUpdate(after: generation)
        if replayAudio {
            sentChunkCount = 0
        }
        try await flushBufferedAudio()
        isReady = true
        connectionError = nil
        continuation.yield(.connected(configuration.sessionID))
    }

    private func flushBufferedAudio() async throws {
        while sentChunkCount < bufferedChunks.count {
            let chunk = bufferedChunks[sentChunkCount]
            try await send(
                AudioAppend(type: "input_audio_buffer.append", audio: chunk.pcm16.base64EncodedString()))
            sentChunkCount += 1
        }
    }

    private func sendSessionUpdate(
        _ configuration: TranscriptionConfiguration, model: String,
        delay: TranscriptionDelay?
    ) async throws {
        try await sendEncoded(
            Self.sessionUpdateData(configuration: configuration, model: model, delay: delay))
    }

    static func sessionUpdateData(configuration: TranscriptionConfiguration) throws -> Data {
        try sessionUpdateData(
            configuration: configuration,
            model: Self.previewTranscriptionModel,
            delay: configuration.delay)
    }

    static func sessionUpdateData(
        configuration: TranscriptionConfiguration, model: String,
        delay: TranscriptionDelay?
    ) throws -> Data {
        let update = SessionUpdate(
            type: "session.update",
            session: .init(
                type: "transcription",
                audio: .init(
                    input: .init(
                        format: .init(type: "audio/pcm", rate: 24_000),
                        transcription: .init(
                            model: model,
                            languages: configuration.language == "auto" ? nil : [configuration.language],
                            delay: delay?.rawValue
                        ),
                        noiseReduction: .init(type: Self.noiseReductionType),
                        turnDetection: nil
                    )
                )
            )
        )
        return try JSONEncoder().encode(update)
    }

    private func waitForSessionUpdate(after generation: Int) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: Self.sessionUpdateTimeout)
        while clock.now < deadline {
            if sessionUpdateGeneration > generation { return }
            if let connectionError { throw connectionError }
            try await Task.sleep(for: .milliseconds(20))
        }
        throw CadenceError.transcriptionFailed(code: "SESSION-UPDATE-TIMEOUT")
    }

    private func send<T: Encodable>(_ value: T) async throws {
        let data = try JSONEncoder().encode(value)
        try await sendEncoded(data)
    }

    private func sendEncoded(_ data: Data) async throws {
        guard let socket else { throw CadenceError.offline }
        guard let text = String(data: data, encoding: .utf8) else {
            throw CadenceError.transcriptionFailed(code: "ENCODE")
        }
        try await socket.send(.string(text))
    }

    private func receiveLoop() async {
        guard let socket, let configuration else { return }
        let sessionID = configuration.sessionID
        do {
            while !Task.isCancelled {
                let message = try await socket.receive()
                let data: Data
                switch message {
                case .string(let text): data = Data(text.utf8)
                case .data(let value): data = value
                @unknown default: continue
                }
                if Self.eventType(data) == "session.updated" {
                    sessionUpdateGeneration += 1
                    continue
                }
                if let usage = Self.parseUsage(data),
                    let cost = OpenAIAPIPricing.transcription(
                        model: activeTranscriptionModel, usage: usage)
                {
                    await costRecorder.record(
                        APICostRecord(
                            model: activeTranscriptionModel, operation: "transcription",
                            costPicodollars: cost))
                }
                if let event = Self.parseEvent(data, sessionID: sessionID) {
                    switch event {
                    case .final(_, let itemID, let text):
                        guard !deliveredFinal else { continue }
                        let normalized = TranscriptionLanguagePolicy.normalize(text)
                        let finalText = normalized.isEmpty ? realtimeCandidate?.text ?? "" : normalized
                        deliverFinal(
                            configuration: configuration,
                            itemID: itemID,
                            text: finalText)
                    case .partial(_, let itemID, let text):
                        updateRealtimeCandidate(itemID: itemID, delta: text)
                        continuation.yield(event)
                    case .failed:
                        if case .failed(_, let error) = event {
                            recordRealtimeFailure(error)
                        }
                    default:
                        continuation.yield(event)
                    }
                }
            }
        } catch {
            guard !Task.isCancelled else { return }
            if didCommit, !deliveredFinal {
                recordRealtimeFailure(.offline)
                return
            }
            beginReconnectIfAllowed()
        }
    }

    private func recordRealtimeFailure(_ error: CadenceError) {
        connectionError = error
        isReady = false
        guard !deliveredFinal, let configuration else { return }
        if didCommit, let realtimeCandidate {
            deliverFinal(
                configuration: configuration,
                itemID: realtimeCandidate.itemID,
                text: realtimeCandidate.text)
        } else {
            deliveredFinal = true
            continuation.yield(.failed(configuration.sessionID, error))
        }
    }

    private func updateRealtimeCandidate(itemID: String, delta: String) {
        realtimePartialByItem[itemID, default: ""] += delta
        let normalized = TranscriptionLanguagePolicy.normalize(realtimePartialByItem[itemID] ?? "")
        if !normalized.isEmpty {
            realtimeCandidate = (itemID, normalized)
        }
    }

    private func deliverFinal(
        configuration: TranscriptionConfiguration, itemID: String, text: String
    ) {
        guard !deliveredFinal, self.configuration?.sessionID == configuration.sessionID else { return }
        let pcm = bufferedChunks.sorted { $0.sequence < $1.sequence }.reduce(into: Data()) {
            $0.append($1.pcm16)
        }
        let evidence = AudioSignalEvidence.analyze(pcm16: pcm)
        let validatedText = TranscriptEvidenceFilter.accepts(text, evidence: evidence) ? text : ""
        deliveredFinal = true
        continuation.yield(.final(configuration.sessionID, itemID: itemID, text: validatedText))
    }

    private func beginReconnectIfAllowed() {
        guard let configuration else { return }
        guard !didCommit else {
            recordRealtimeFailure(.transcriptionFailed(code: "SOCKET"))
            return
        }
        guard !isReconnecting else { return }
        isReady = false
        isReconnecting = true
        reconnectTask = Task { [weak self] in await self?.reconnect(configuration: configuration) }
    }

    private func reconnect(configuration: TranscriptionConfiguration) async {
        defer { isReconnecting = false }
        for delay in Self.reconnectDelays {
            do {
                try await Task.sleep(for: delay)
                guard !Task.isCancelled, !didCommit else { return }
                try await connect(configuration: configuration, replayAudio: true)
                return
            } catch is CancellationError {
                return
            } catch {
                continue
            }
        }
        connectionError = .transcriptionFailed(code: "RECONNECT")
    }

    static func parseEvent(_ data: Data, sessionID: SessionID) -> TranscriptionEvent? {
        guard let envelope = try? JSONDecoder().decode(EventEnvelope.self, from: data) else { return nil }
        switch envelope.type {
        case "conversation.item.created":
            guard let itemID = envelope.item?.id ?? envelope.itemID else { return nil }
            return .itemCreated(sessionID, itemID: itemID, previousItemID: envelope.previousItemID)
        case "conversation.item.input_audio_transcription.delta":
            return .partial(sessionID, itemID: envelope.itemID ?? "unknown", text: envelope.delta ?? "")
        case "conversation.item.input_audio_transcription.completed":
            return .final(sessionID, itemID: envelope.itemID ?? "unknown", text: envelope.transcript ?? "")
        case "error":
            let code = envelope.error?.code ?? "PROVIDER"
            return .failed(
                sessionID,
                code == "input_audio_buffer_commit_empty"
                    ? .cancelled : .transcriptionFailed(code: code))
        default:
            return nil
        }
    }

    static func parseUsage(_ data: Data) -> OpenAITranscriptionUsage? {
        try? JSONDecoder().decode(EventEnvelope.self, from: data).usage
    }

    static func eventType(_ data: Data) -> String? {
        try? JSONDecoder().decode(EventEnvelope.self, from: data).type
    }
}

private struct EventEnvelope: Decodable {
    struct ProviderError: Decodable { let code: String? }
    struct Item: Decodable { let id: String? }
    let type: String
    let itemID: String?
    let delta: String?
    let transcript: String?
    let error: ProviderError?
    let previousItemID: String?
    let item: Item?
    let usage: OpenAITranscriptionUsage?

    enum CodingKeys: String, CodingKey {
        case type, delta, transcript, error, item, usage
        case itemID = "item_id"
        case previousItemID = "previous_item_id"
    }
}

private struct EventType: Encodable { let type: String }
private struct AudioAppend: Encodable {
    let type: String
    let audio: String
}

private struct SessionUpdate: Encodable {
    struct Session: Encodable {
        struct Audio: Encodable {
            struct Input: Encodable {
                struct Format: Encodable {
                    let type: String
                    let rate: Int
                }
                struct Transcription: Encodable {
                    let model: String
                    let languages: [String]?
                    let delay: String?
                }
                struct NoiseReduction: Encodable {
                    let type: String
                }
                let format: Format
                let transcription: Transcription
                let noiseReduction: NoiseReduction
                let turnDetection: String?

                enum CodingKeys: String, CodingKey {
                    case format, transcription
                    case noiseReduction = "noise_reduction"
                    case turnDetection = "turn_detection"
                }
            }
            let input: Input
        }
        let type: String
        let audio: Audio
    }
    let type: String
    let session: Session
}
