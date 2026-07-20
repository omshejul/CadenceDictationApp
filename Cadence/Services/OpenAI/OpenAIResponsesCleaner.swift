import Foundation

actor OpenAIResponsesCleaner: CleaningUp {
    private let credentialStore: any CredentialStoring
    private let session: URLSession
    private let endpoint: URL?

    init(
        credentialStore: any CredentialStoring,
        session: URLSession = .shared,
        endpoint: URL? = URL(string: "https://api.openai.com/v1/responses")
    ) {
        self.credentialStore = credentialStore
        self.session = session
        self.endpoint = endpoint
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
                model: "gpt-5.6-terra",
                reasoning: .init(effort: "none"),
                store: false,
                maxOutputTokens: 8_192,
                instructions: PromptCatalog.cleanup,
                input: inputString
            )
        )
        do {
            let (data, response) = try await session.data(for: urlRequest)
            guard let http = response as? HTTPURLResponse else { return fallback(request.transcript) }
            switch http.statusCode {
            case 200..<300: break
            case 401: throw CadenceError.invalidCredential
            case 403: throw CadenceError.insufficientProviderAccess
            case 429: throw CadenceError.rateLimited
            case 500...599: throw CadenceError.providerUnavailable
            default: return fallback(request.transcript)
            }
            let decoded = try JSONDecoder().decode(ResponsesResponse.self, from: data)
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
    let store: Bool
    let maxOutputTokens: Int
    let instructions: String
    let input: String

    enum CodingKeys: String, CodingKey {
        case model, reasoning, store, instructions, input
        case maxOutputTokens = "max_output_tokens"
    }
}

struct ResponsesResponse: Decodable, Sendable {
    struct Output: Decodable, Sendable {
        struct Content: Decodable, Sendable {
            let type: String
            let text: String?
        }
        let type: String
        let content: [Content]
    }
    let output: [Output]
}
