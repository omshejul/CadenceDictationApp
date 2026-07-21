import Foundation

enum OpenAIAPIPricing {
    // Prices captured from OpenAI's standard rate card on 2026-07-21.
    // One picodollar is 10^-12 USD, keeping sub-cent calls additive without floating-point drift.
    static let realtimeWhisperPicodollarsPerMinute: Int64 = 17_000_000_000
    static let gpt4oTranscribePicodollarsPerMinute: Int64 = 6_000_000_000

    static func realtimeWhisper(seconds: Double) -> Int64 {
        guard seconds > 0 else { return 0 }
        return Int64(
            (seconds * Double(realtimeWhisperPicodollarsPerMinute) / 60).rounded())
    }

    static func transcription(model: String, usage: OpenAITranscriptionUsage) -> Int64? {
        if usage.type == "duration", let seconds = usage.seconds {
            let rate =
                model == "gpt-realtime-whisper"
                ? realtimeWhisperPicodollarsPerMinute : gpt4oTranscribePicodollarsPerMinute
            return Int64((seconds * Double(rate) / 60).rounded())
        }
        guard usage.type == "tokens" else { return nil }
        return gpt4oTranscribe(
            textInputTokens: usage.inputTokenDetails?.textTokens ?? 0,
            audioInputTokens: usage.inputTokenDetails?.audioTokens ?? 0,
            outputTokens: usage.outputTokens ?? 0)
    }

    static func gpt4oTranscribe(
        textInputTokens: Int, audioInputTokens: Int, outputTokens: Int
    ) -> Int64 {
        Int64(max(textInputTokens, 0)) * 2_500_000
            + Int64(max(audioInputTokens, 0)) * 6_000_000
            + Int64(max(outputTokens, 0)) * 10_000_000
    }

    static func gpt56Terra(
        inputTokens: Int, cachedInputTokens: Int, outputTokens: Int,
        serviceTier: String?
    ) -> Int64 {
        let rates: (input: Int64, cached: Int64, output: Int64) =
            switch serviceTier {
            case "flex": (1_250_000, 125_000, 7_500_000)
            case "priority": (5_000_000, 500_000, 30_000_000)
            default: (2_500_000, 250_000, 15_000_000)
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
