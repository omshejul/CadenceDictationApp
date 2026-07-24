import Foundation

actor OpenAIResponsesCleaner: CleaningUp {
    static let cleanupModel = "gpt-5.6-luna"
    static let cleanupReasoningEffort = "low"
    static let cleanupServiceTier = "default"

    private let credentialStore: any CredentialStoring
    private let session: URLSession
    private let endpoint: URL?
    private let costRecorder: any APICostRecording

    init(
        credentialStore: any CredentialStoring,
        session: URLSession = .shared,
        endpoint: URL? = URL(string: "https://api.openai.com/v1/responses"),
        costRecorder: any APICostRecording = NullAPICostRecorder()
    ) {
        self.credentialStore = credentialStore
        self.session = session
        self.endpoint = endpoint
        self.costRecorder = costRecorder
    }

    func clean(_ request: CleanupRequest) async throws -> CleanupResult {
        let protected = SemanticGuard.protect(request.transcript)
        guard let credential = try await credentialStore.loadAPIKey() else {
            return fallback(request.transcript)
        }
        let input = CleanupPayload(
            mode: request.mode.rawValue,
            transcript: protected.text,
            language: request.language,
            appCategory: request.appCategory.rawValue,
            beforeCursor: String(request.beforeCursor.unicodeScalars.prefix(500)),
            afterCursor: String(request.afterCursor.unicodeScalars.prefix(200)),
            style: request.style,
            protectedTokens: protected.replacements.keys.sorted()
        )
        let encodedInput = try JSONEncoder().encode(input)
        guard let inputString = String(data: encodedInput, encoding: .utf8) else {
            return fallback(request.transcript)
        }
        let key = credential.withValue { $0 }
        guard let endpoint else { return fallback(request.transcript) }
        var urlRequest = URLRequest(url: endpoint)
        urlRequest.httpMethod = "POST"
        urlRequest.timeoutInterval = 10
        urlRequest.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.httpBody = try JSONEncoder().encode(
            ResponsesRequest(
                model: Self.cleanupModel,
                reasoning: .init(effort: Self.cleanupReasoningEffort),
                serviceTier: Self.cleanupServiceTier,
                store: false,
                maxOutputTokens: 8_192,
                instructions: PromptCatalog.cleanupInstructions(language: request.language),
                input: inputString
            )
        )
        do {
            let data = try await responseData(for: urlRequest)
            let decoded = try JSONDecoder().decode(ResponsesResponse.self, from: data)
            if let usage = decoded.usage {
                let cost = OpenAIAPIPricing.gpt56Luna(
                    inputTokens: usage.inputTokens,
                    cachedInputTokens: usage.inputTokensDetails?.cachedTokens ?? 0,
                    outputTokens: usage.outputTokens,
                    serviceTier: decoded.serviceTier)
                await costRecorder.record(
                    APICostRecord(
                        model: decoded.model ?? Self.cleanupModel, operation: "formatting",
                        costPicodollars: cost))
            }
            let candidate = decoded.output
                .filter { $0.type == "message" }
                .flatMap(\.content)
                .filter { $0.type == "output_text" }
                .compactMap(\.text)
                .joined()
            guard
                let safe = SemanticGuard.validateAndRestore(
                    candidate: candidate,
                    original: request.transcript,
                    protected: protected,
                    mode: request.mode
                )
            else { return fallback(request.transcript) }
            return CleanupResult(text: safe, usedFallback: false, promptVersion: PromptCatalog.cleanupVersion)
        } catch let error as CadenceError {
            throw error
        } catch {
            return fallback(request.transcript)
        }
    }

    private func responseData(for request: URLRequest) async throws -> Data {
        for attempt in 0...1 {
            do {
                let (data, response) = try await session.data(for: request)
                guard let http = response as? HTTPURLResponse else { throw CadenceError.offline }
                switch http.statusCode {
                case 200..<300:
                    return data
                case 401:
                    throw CadenceError.invalidCredential
                case 403:
                    throw CadenceError.insufficientProviderAccess
                case let status
                where attempt == 0
                    && (status == 408 || status == 409 || status == 429 || (500...599).contains(status)):
                    let delay = Self.retryDelay(headers: http.allHeaderFields)
                    try await Task.sleep(for: delay)
                    continue
                case 429:
                    throw CadenceError.rateLimited
                case 500...599:
                    throw CadenceError.providerUnavailable
                default:
                    throw CadenceError.cleanupFailed(code: "HTTP-\(http.statusCode)")
                }
            } catch let error as CadenceError {
                throw error
            } catch is CancellationError {
                throw CadenceError.cancelled
            } catch {
                if attempt == 0 {
                    try await Task.sleep(for: .milliseconds(250))
                    continue
                }
                throw CadenceError.offline
            }
        }
        throw CadenceError.providerUnavailable
    }

    static func retryDelay(headers: [AnyHashable: Any]) -> Duration {
        let raw = headers.first {
            String(describing: $0.key).caseInsensitiveCompare("Retry-After") == .orderedSame
        }
        .map { String(describing: $0.value) }
        if let raw, let seconds = Double(raw), seconds >= 0 {
            return .milliseconds(Int64(min(seconds, 5) * 1_000))
        }
        return .milliseconds(250)
    }

    private func fallback(_ text: String) -> CleanupResult {
        CleanupResult(
            text: SemanticGuard.localFallback(text),
            usedFallback: true,
            promptVersion: PromptCatalog.cleanupVersion
        )
    }
}

private struct CleanupPayload: Encodable {
    let mode: String
    let transcript: String
    let language: String
    let appCategory: String
    let beforeCursor: String
    let afterCursor: String
    let style: CleanupStyle
    let protectedTokens: [String]

    enum CodingKeys: String, CodingKey {
        case mode, transcript, language, style
        case appCategory = "app_category"
        case beforeCursor = "before_cursor"
        case afterCursor = "after_cursor"
        case protectedTokens = "protected_tokens"
    }
}

private struct ResponsesRequest: Encodable {
    struct Reasoning: Encodable { let effort: String }
    let model: String
    let reasoning: Reasoning
    let serviceTier: String
    let store: Bool
    let maxOutputTokens: Int
    let instructions: String
    let input: String

    enum CodingKeys: String, CodingKey {
        case model, reasoning, store, instructions, input
        case serviceTier = "service_tier"
        case maxOutputTokens = "max_output_tokens"
    }
}

struct ResponsesResponse: Decodable, Sendable {
    struct Usage: Decodable, Sendable {
        struct InputTokenDetails: Decodable, Sendable {
            let cachedTokens: Int

            enum CodingKeys: String, CodingKey { case cachedTokens = "cached_tokens" }
        }

        let inputTokens: Int
        let inputTokensDetails: InputTokenDetails?
        let outputTokens: Int

        enum CodingKeys: String, CodingKey {
            case inputTokens = "input_tokens"
            case inputTokensDetails = "input_tokens_details"
            case outputTokens = "output_tokens"
        }
    }

    struct Output: Decodable, Sendable {
        struct Content: Decodable, Sendable {
            let type: String
            let text: String?
        }
        let type: String
        let content: [Content]
    }
    let output: [Output]
    let model: String?
    let serviceTier: String?
    let usage: Usage?

    enum CodingKeys: String, CodingKey {
        case output, model, usage
        case serviceTier = "service_tier"
    }
}
