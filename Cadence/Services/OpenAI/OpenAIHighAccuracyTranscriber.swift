import Foundation

struct OpenAIHighAccuracyTranscriber: Sendable {
    static let model = "gpt-4o-transcribe"
    static let timeout: TimeInterval = 10
    static let temperature = "0"
    static let autoLanguagePrompt =
        "Transcribe in the language being spoken. Do not translate or switch languages. Use Latin letters for Hindi or Urdu."
    static let englishPrompt =
        "The speaker is speaking English. Transcribe in English using Latin letters. Do not translate or switch languages."
    static let romanizedHindiPrompt =
        "Hindi ko sirf Latin aksharon mein likhen. Devanagari ka istemal na karen."

    private let credentialStore: any CredentialStoring
    private let session: URLSession
    private let endpoint: URL?
    private let costRecorder: any APICostRecording

    init(
        credentialStore: any CredentialStoring,
        session: URLSession = .shared,
        endpoint: URL? = URL(string: "https://api.openai.com/v1/audio/transcriptions"),
        costRecorder: any APICostRecording = NullAPICostRecorder()
    ) {
        self.credentialStore = credentialStore
        self.session = session
        self.endpoint = endpoint
        self.costRecorder = costRecorder
    }

    func transcribe(chunks: [AudioChunk], language: String) async throws -> String {
        guard let credential = try await credentialStore.loadAPIKey() else {
            throw CadenceError.missingCredential
        }
        let pcm = chunks.sorted { $0.sequence < $1.sequence }.reduce(into: Data()) {
            $0.append($1.pcm16)
        }
        guard !pcm.isEmpty else { return "" }
        let evidence = AudioSignalEvidence.analyze(pcm16: pcm)
        guard evidence.hasAudibleSignal else { return "" }
        guard let endpoint else { throw CadenceError.providerUnavailable }

        let boundary = "CadenceBoundary\(UUID().uuidString)"
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = Self.timeout
        request.setValue("Bearer \(credential.withValue { $0 })", forHTTPHeaderField: "Authorization")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = Self.multipartBody(
            wave: Self.waveData(pcm16: pcm), language: language, boundary: boundary)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw CadenceError.offline }
        switch http.statusCode {
        case 200..<300:
            let response = try JSONDecoder().decode(Response.self, from: data)
            if let usage = response.usage,
                let cost = OpenAIAPIPricing.transcription(model: Self.model, usage: usage)
            {
                await costRecorder.record(
                    APICostRecord(
                        model: Self.model, operation: "final transcription",
                        costPicodollars: cost))
            }
            let text = TranscriptionLanguagePolicy.normalize(response.text)
            return TranscriptEvidenceFilter.accepts(text, evidence: evidence) ? text : ""
        case 401:
            throw CadenceError.invalidCredential
        case 403:
            throw CadenceError.insufficientProviderAccess
        case 429:
            throw CadenceError.rateLimited
        case 500...599:
            throw CadenceError.providerUnavailable
        default:
            throw CadenceError.transcriptionFailed(code: "ACCURACY-HTTP-\(http.statusCode)")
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
        body.appendFormField(name: "response_format", value: "json", boundary: boundary)
        body.appendFormField(name: "temperature", value: temperature, boundary: boundary)
        if language != "auto" {
            body.appendFormField(name: "language", value: language, boundary: boundary)
        }
        if let prompt = transcriptionPrompt(language: language) {
            body.appendFormField(name: "prompt", value: prompt, boundary: boundary)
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

    static func transcriptionPrompt(language: String) -> String? {
        switch language {
        case "auto": autoLanguagePrompt
        case "en": englishPrompt
        case "hi": romanizedHindiPrompt
        default: nil
        }
    }
}

struct AudioSignalEvidence: Equatable, Sendable {
    let peakDBFS: Double
    let dynamicRangeDB: Double
    let activeFrameCount: Int

    var hasAudibleSignal: Bool { peakDBFS > -58 }
    var hasSpeechLikeDynamics: Bool { activeFrameCount >= 4 && dynamicRangeDB >= 5 }

    static func analyze(pcm16: Data, frameSamples: Int = 480) -> AudioSignalEvidence {
        guard pcm16.count >= 2, frameSamples > 0 else {
            return AudioSignalEvidence(peakDBFS: -96, dynamicRangeDB: 0, activeFrameCount: 0)
        }
        var frames: [Double] = []
        pcm16.withUnsafeBytes { bytes in
            let sampleCount = bytes.count / MemoryLayout<Int16>.size
            for start in stride(from: 0, to: sampleCount, by: frameSamples) {
                let end = min(start + frameSamples, sampleCount)
                guard end > start else { continue }
                var sum = 0.0
                for index in start..<end {
                    let sample = bytes.loadUnaligned(
                        fromByteOffset: index * MemoryLayout<Int16>.size, as: Int16.self)
                    let normalized = Double(Int16(littleEndian: sample)) / Double(Int16.max)
                    sum += normalized * normalized
                }
                let rms = sqrt(sum / Double(end - start))
                frames.append(max(-96, 20 * log10(max(rms, 0.000_015_85))))
            }
        }
        guard !frames.isEmpty else {
            return AudioSignalEvidence(peakDBFS: -96, dynamicRangeDB: 0, activeFrameCount: 0)
        }
        let sorted = frames.sorted()
        let floor = sorted[max(0, Int(Double(sorted.count - 1) * 0.2))]
        let high = sorted[max(0, Int(Double(sorted.count - 1) * 0.9))]
        let threshold = max(-48, floor + 6)
        return AudioSignalEvidence(
            peakDBFS: sorted.last ?? -96,
            dynamicRangeDB: max(0, high - floor),
            activeFrameCount: frames.count { $0 >= threshold })
    }
}

enum TranscriptEvidenceFilter {
    static func accepts(_ transcript: String, evidence: AudioSignalEvidence) -> Bool {
        let words = transcript.split(whereSeparator: { $0.isWhitespace || $0.isPunctuation })
        guard !words.isEmpty, evidence.hasAudibleSignal else { return false }
        let normalized = words.joined(separator: " ").lowercased()
        let knownHallucinations = ["hello", "open the app", "microphone not working", "context"]
        if knownHallucinations.contains(normalized) { return evidence.hasSpeechLikeDynamics }
        return true
    }
}

extension OpenAIHighAccuracyTranscriber {
    fileprivate struct Response: Decodable {
        let text: String
        let usage: OpenAITranscriptionUsage?
    }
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
