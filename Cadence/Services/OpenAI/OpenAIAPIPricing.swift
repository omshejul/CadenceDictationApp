import Foundation

enum OpenAIAPIPricing {
    // Prices captured from OpenAI's standard rate card on 2026-08-28.
    // One picodollar is 10^-12 USD, keeping sub-cent calls additive without floating-point drift.
    static let liveTranscriptionPicodollarsPerMinute: Int64 = 17_000_000_000
    static let committedTranscriptionPicodollarsPerMinute: Int64 = 4_500_000_000

    static func liveTranscription(seconds: Double) -> Int64 {
        guard seconds > 0 else { return 0 }
        return Int64(
            (seconds * Double(liveTranscriptionPicodollarsPerMinute) / 60).rounded())
    }

    static func committedTranscription(seconds: Double) -> Int64 {
        guard seconds > 0 else { return 0 }
        return Int64(
            (seconds * Double(committedTranscriptionPicodollarsPerMinute) / 60).rounded())
    }

    static func transcription(model: String, usage: OpenAITranscriptionUsage) -> Int64? {
        if usage.type == "duration", let seconds = usage.seconds {
            let rate: Int64
            switch model {
            case "gpt-live-transcribe": rate = liveTranscriptionPicodollarsPerMinute
            case "gpt-transcribe": rate = committedTranscriptionPicodollarsPerMinute
            default: return nil
            }
            return Int64(
                (seconds * Double(rate) / 60).rounded())
        }
        return nil
    }

    static func gpt56Luna(
        inputTokens: Int, cachedInputTokens: Int, outputTokens: Int,
        serviceTier: String?
    ) -> Int64 {
        let rates: (input: Int64, cached: Int64, output: Int64) =
            switch serviceTier {
            case "flex": (500_000, 50_000, 3_000_000)
            case "priority": (2_000_000, 200_000, 12_000_000)
            default: (1_000_000, 100_000, 6_000_000)
            }
        let cached = min(max(cachedInputTokens, 0), max(inputTokens, 0))
        let uncached = max(inputTokens - cached, 0)
        return Int64(uncached) * rates.input
            + Int64(cached) * rates.cached
            + Int64(max(outputTokens, 0)) * rates.output
    }
}

struct OpenAITranscriptionUsage: Decodable, Equatable, Sendable {
    struct InputTokenDetails: Decodable, Equatable, Sendable {
        let textTokens: Int?
        let audioTokens: Int?

        enum CodingKeys: String, CodingKey {
            case textTokens = "text_tokens"
            case audioTokens = "audio_tokens"
        }
    }

    let type: String
    let seconds: Double?
    let inputTokens: Int?
    let inputTokenDetails: InputTokenDetails?
    let outputTokens: Int?

    enum CodingKeys: String, CodingKey {
        case type, seconds
        case inputTokens = "input_tokens"
        case inputTokenDetails = "input_token_details"
        case outputTokens = "output_tokens"
    }
}
