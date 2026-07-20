import Foundation

struct NoisySpeechFallbackTranscriber: Sendable {
    static let model = "gpt-4o-transcribe"
    static let foregroundPrompt =
        "Transcribe the closest foreground speaker. Ignore distant background conversations and café noise."

    private let credentialStore: any CredentialStoring
    private let session: URLSession
    private let endpoint: URL

    init(
        credentialStore: any CredentialStoring,
        session: URLSession = .shared,
        endpoint: URL = URL(string: "https://api.openai.com/v1/audio/transcriptions")!
    ) {
        self.credentialStore = credentialStore
        self.session = session
        self.endpoint = endpoint
    }

    func transcribe(chunks: [AudioChunk], language: String) async throws -> String {
        guard let credential = try await credentialStore.loadAPIKey() else {
            throw CadenceError.missingCredential
        }
        let pcm = chunks.sorted { $0.sequence < $1.sequence }.reduce(into: Data()) {
            $0.append($1.pcm16)
        }
        guard !pcm.isEmpty else { return "" }

        let boundary = "CadenceBoundary\(UUID().uuidString)"
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("Bearer \(credential.withValue { $0 })", forHTTPHeaderField: "Authorization")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = Self.multipartBody(
            wave: Self.waveData(pcm16: pcm), language: language, boundary: boundary)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw CadenceError.offline }
        switch http.statusCode {
        case 200..<300:
            return try JSONDecoder().decode(Response.self, from: data).text.trimmed
        case 401:
            throw CadenceError.invalidCredential
        case 403:
            throw CadenceError.insufficientProviderAccess
        case 429:
            throw CadenceError.rateLimited
        case 500...599:
            throw CadenceError.providerUnavailable
        default:
            throw CadenceError.transcriptionFailed(code: "FALLBACK-HTTP-\(http.statusCode)")
        }
    }

    static func waveData(pcm16: Data, sampleRate: UInt32 = 24_000) -> Data {
        let payloadSize = UInt32(clamping: pcm16.count)
        var wave = Data()
        wave.append(contentsOf: Data("RIFF".utf8))
        wave.appendLittleEndian(36 + payloadSize)
        wave.append(contentsOf: Data("WAVEfmt ".utf8))
        wave.appendLittleEndian(UInt32(16))
        wave.appendLittleEndian(UInt16(1))
        wave.appendLittleEndian(UInt16(1))
        wave.appendLittleEndian(sampleRate)
        wave.appendLittleEndian(sampleRate * 2)
        wave.appendLittleEndian(UInt16(2))
        wave.appendLittleEndian(UInt16(16))
        wave.append(contentsOf: Data("data".utf8))
        wave.appendLittleEndian(payloadSize)
        wave.append(pcm16.prefix(Int(payloadSize)))
        return wave
    }

    static func multipartBody(wave: Data, language: String, boundary: String) -> Data {
        var body = Data()
        body.appendFormField(name: "model", value: model, boundary: boundary)
        body.appendFormField(name: "chunking_strategy", value: "auto", boundary: boundary)
        if language != "auto" {
            body.appendFormField(name: "language", value: language, boundary: boundary)
            body.appendFormField(name: "prompt", value: foregroundPrompt, boundary: boundary)
        }
        body.append(contentsOf: Data("--\(boundary)\r\n".utf8))
        body.append(
            contentsOf: Data(
                "Content-Disposition: form-data; name=\"file\"; filename=\"cadence.wav\"\r\n".utf8))
        body.append(contentsOf: Data("Content-Type: audio/wav\r\n\r\n".utf8))
        body.append(wave)
        body.append(contentsOf: Data("\r\n--\(boundary)--\r\n".utf8))
        return body
    }
}

extension NoisySpeechFallbackTranscriber {
    fileprivate struct Response: Decodable { let text: String }
}

extension Data {
    fileprivate mutating func appendLittleEndian<T: FixedWidthInteger>(_ value: T) {
        var littleEndian = value.littleEndian
        Swift.withUnsafeBytes(of: &littleEndian) { append(contentsOf: $0) }
    }

    fileprivate mutating func appendFormField(name: String, value: String, boundary: String) {
        append(contentsOf: Data("--\(boundary)\r\n".utf8))
        append(contentsOf: Data("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n".utf8))
        append(contentsOf: Data("\(value)\r\n".utf8))
    }
}
