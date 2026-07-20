import Foundation

actor OpenAIRealtimeTranscriber: Transcribing {
    nonisolated let events: AsyncThrowingStream<TranscriptionEvent, Error>
    private let continuation: AsyncThrowingStream<TranscriptionEvent, Error>.Continuation
    private let credentialStore: any CredentialStoring
    private let urlSession: URLSession
    private let noisySpeechFallback: NoisySpeechFallbackTranscriber
    private var socket: URLSessionWebSocketTask?
    private var connectionTask: Task<Void, Never>?
    private var receiveTask: Task<Void, Never>?
    private var reconnectTask: Task<Void, Never>?
    private var fallbackTask: Task<Void, Never>?
    private var configuration: TranscriptionConfiguration?
    private var didCommit = false
    private var hasFinal = false
    private var bufferedChunks: [AudioChunk] = []
    private var sentChunkCount = 0
    private var isReady = false
    private var connectionError: CadenceError?
    private var isReconnecting = false
    private var deliveredFinal = false
    private var fallbackItemID: String?

    static let reconnectDelays: [Duration] = [
        .milliseconds(500), .seconds(1), .seconds(2), .seconds(4),
    ]
    static let connectionIntent = "transcription"
    static let transcriptionModel = "gpt-realtime-whisper"
    static let noiseReductionType = "far_field"
    static let noisySpeechFallbackDelay: Duration = .seconds(1)

    init(credentialStore: any CredentialStoring, urlSession: URLSession = .shared) {
        self.credentialStore = credentialStore
        self.urlSession = urlSession
        noisySpeechFallback = NoisySpeechFallbackTranscriber(
            credentialStore: credentialStore, session: urlSession)
        let stream = AsyncThrowingStream<TranscriptionEvent, Error>.makeStream()
        events = stream.stream
        continuation = stream.continuation
    }

    func startSession(configuration: TranscriptionConfiguration) async throws {
        await cancel()
        self.configuration = configuration
        didCommit = false
        hasFinal = false
        deliveredFinal = false
        fallbackItemID = nil
        fallbackTask?.cancel()
        fallbackTask = nil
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
        guard bufferedChunks.contains(where: { !$0.pcm16.isEmpty }) else {
            throw CadenceError.cancelled
        }
        if let connectionTask { await connectionTask.value }
        if let connectionError { throw connectionError }
        if let reconnectTask { await reconnectTask.value }
        guard socket != nil, isReady else { throw CadenceError.offline }
        didCommit = true
        try await send(EventType(type: "input_audio_buffer.commit"))
        scheduleNoisySpeechFallback(after: Self.noisySpeechFallbackDelay)
    }

    func cancel() async {
        connectionTask?.cancel()
        connectionTask = nil
        receiveTask?.cancel()
        receiveTask = nil
        reconnectTask?.cancel()
        reconnectTask = nil
        fallbackTask?.cancel()
        fallbackTask = nil
        socket?.cancel(with: .normalClosure, reason: nil)
        socket = nil
        configuration = nil
        didCommit = false
        hasFinal = false
        bufferedChunks.removeAll(keepingCapacity: false)
        sentChunkCount = 0
        isReady = false
        connectionError = nil
        isReconnecting = false
        deliveredFinal = false
        fallbackItemID = nil
    }

    private func openInitialConnection(_ configuration: TranscriptionConfiguration) async {
        do {
            try await connect(configuration: configuration, replayAudio: false)
        } catch is CancellationError {
            return
        } catch let error as CadenceError {
            connectionError = error
            continuation.yield(.failed(configuration.sessionID, error))
        } catch {
            let failure = CadenceError.providerUnavailable
            connectionError = failure
            continuation.yield(.failed(configuration.sessionID, failure))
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
        socket.resume()
        try await sendSessionUpdate(configuration)
        if replayAudio {
            sentChunkCount = 0
        }
        try await flushBufferedAudio()
        isReady = true
        continuation.yield(.connected(configuration.sessionID))
        receiveTask = Task { [weak self] in await self?.receiveLoop() }
    }

    private func flushBufferedAudio() async throws {
        while sentChunkCount < bufferedChunks.count {
            let chunk = bufferedChunks[sentChunkCount]
            try await send(
                AudioAppend(type: "input_audio_buffer.append", audio: chunk.pcm16.base64EncodedString()))
            sentChunkCount += 1
        }
    }

    private func sendSessionUpdate(_ configuration: TranscriptionConfiguration) async throws {
        let update = SessionUpdate(
            type: "session.update",
            session: .init(
                type: "transcription",
                audio: .init(
                    input: .init(
                        format: .init(type: "audio/pcm", rate: 24_000),
                        transcription: .init(
                            model: Self.transcriptionModel,
                            language: configuration.language == "auto" ? nil : configuration.language,
                            delay: configuration.delay.rawValue
                        ),
                        noiseReduction: .init(type: Self.noiseReductionType),
                        turnDetection: nil
                    )
                )
            )
        )
        try await send(update)
    }

    private func send<T: Encodable>(_ value: T) async throws {
        guard let socket else { throw CadenceError.offline }
        let data = try JSONEncoder().encode(value)
        guard let text = String(data: data, encoding: .utf8) else {
            throw CadenceError.transcriptionFailed(code: "ENCODE")
        }
        try await socket.send(.string(text))
    }

    private func receiveLoop() async {
        guard let socket, let sessionID = configuration?.sessionID else { return }
        do {
            while !Task.isCancelled {
                let message = try await socket.receive()
                let data: Data
                switch message {
                case .string(let text): data = Data(text.utf8)
                case .data(let value): data = value
                @unknown default: continue
                }
                if let event = Self.parseEvent(data, sessionID: sessionID) {
                    switch event {
                    case .final(_, let itemID, let text):
                        guard !deliveredFinal else { continue }
                        if text.trimmed.isEmpty {
                            fallbackItemID = itemID
                            fallbackTask?.cancel()
                            fallbackTask = nil
                            scheduleNoisySpeechFallback(after: .zero)
                        } else {
                            hasFinal = true
                            deliveredFinal = true
                            fallbackTask?.cancel()
                            fallbackTask = nil
                            continuation.yield(event)
                        }
                    case .failed where didCommit:
                        fallbackTask?.cancel()
                        fallbackTask = nil
                        scheduleNoisySpeechFallback(after: .zero)
                    default:
                        continuation.yield(event)
                    }
                }
            }
        } catch {
            guard !Task.isCancelled else { return }
            if didCommit, !deliveredFinal {
                fallbackTask?.cancel()
                fallbackTask = nil
                scheduleNoisySpeechFallback(after: .zero)
                return
            }
            beginReconnectIfAllowed()
        }
    }

    private func scheduleNoisySpeechFallback(after delay: Duration) {
        guard fallbackTask == nil, !deliveredFinal, didCommit, configuration != nil else { return }
        fallbackTask = Task { [weak self] in
            do {
                try await Task.sleep(for: delay)
            } catch {
                return
            }
            await self?.runNoisySpeechFallback()
        }
    }

    private func runNoisySpeechFallback() async {
        guard !deliveredFinal, didCommit, let configuration else { return }
        let chunks = bufferedChunks
        let itemID = fallbackItemID ?? "noisy-speech-fallback"
        continuation.yield(.recovering(configuration.sessionID))
        do {
            let text = try await noisySpeechFallback.transcribe(
                chunks: chunks, language: configuration.language)
            guard
                !Task.isCancelled, !deliveredFinal,
                self.configuration?.sessionID == configuration.sessionID
            else { return }
            hasFinal = true
            deliveredFinal = true
            fallbackTask = nil
            continuation.yield(.final(configuration.sessionID, itemID: itemID, text: text))
        } catch let error as CadenceError {
            failFallback(error, configuration: configuration)
        } catch {
            failFallback(.providerUnavailable, configuration: configuration)
        }
    }

    private func failFallback(
        _ error: CadenceError, configuration: TranscriptionConfiguration
    ) {
        guard
            !Task.isCancelled, !deliveredFinal,
            self.configuration?.sessionID == configuration.sessionID
        else { return }
        deliveredFinal = true
        fallbackTask = nil
        continuation.yield(.failed(configuration.sessionID, error))
    }

    private func beginReconnectIfAllowed() {
        guard !didCommit, !hasFinal, !isReconnecting, let configuration else {
            if let sessionID = configuration?.sessionID {
                continuation.yield(.failed(sessionID, .transcriptionFailed(code: "SOCKET")))
            }
            return
        }
        isReady = false
        isReconnecting = true
        reconnectTask = Task { [weak self] in await self?.reconnect(configuration: configuration) }
    }

    private func reconnect(configuration: TranscriptionConfiguration) async {
        defer { isReconnecting = false }
        for delay in Self.reconnectDelays {
            do {
                try await Task.sleep(for: delay)
                guard !Task.isCancelled, !didCommit, !hasFinal else { return }
                try await connect(configuration: configuration, replayAudio: true)
                return
            } catch is CancellationError {
                return
            } catch {
                continue
            }
        }
        continuation.yield(.failed(configuration.sessionID, .transcriptionFailed(code: "RECONNECT")))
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

    enum CodingKeys: String, CodingKey {
        case type, delta, transcript, error, item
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
                    let language: String?
                    let delay: String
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
