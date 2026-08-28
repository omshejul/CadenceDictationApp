import Foundation
import XCTest

@testable import Cadence

final class APICostTests: XCTestCase {
    func testPricingUsesProviderBillingUnitsWithoutFloatingPointTokenMath() {
        XCTAssertEqual(OpenAIAPIPricing.liveTranscription(seconds: 12), 3_400_000_000)
        XCTAssertEqual(OpenAIAPIPricing.committedTranscription(seconds: 12), 900_000_000)
        XCTAssertEqual(
            OpenAIAPIPricing.gpt56Luna(
                inputTokens: 100, cachedInputTokens: 20, outputTokens: 10,
                serviceTier: "default"),
            142_000_000)
        XCTAssertEqual(
            OpenAIAPIPricing.gpt56Luna(
                inputTokens: 100, cachedInputTokens: 20, outputTokens: 10,
                serviceTier: "flex"),
            71_000_000)
        XCTAssertEqual(
            OpenAIAPIPricing.gpt56Luna(
                inputTokens: 100, cachedInputTokens: 20, outputTokens: 10,
                serviceTier: "priority"),
            284_000_000)
        XCTAssertEqual(
            APICostSummary(totalPicodollars: 5_000_000_000, callCount: 1).formattedUSD,
            "$0.01")
    }

    func testRealtimeCompletedEventParsesDurationUsage() throws {
        let data = Data(
            #"""
            {
              "type": "conversation.item.input_audio_transcription.completed",
              "item_id": "a",
              "transcript": "Test",
              "usage": {"type": "duration", "seconds": 12.5}
            }
            """#.utf8)

        let usage = try XCTUnwrap(OpenAIRealtimeTranscriber.parseUsage(data))

        XCTAssertEqual(usage.type, "duration")
        XCTAssertEqual(usage.seconds, 12.5)
        XCTAssertEqual(
            OpenAIAPIPricing.transcription(model: "gpt-live-transcribe", usage: usage),
            3_541_666_667)
        XCTAssertEqual(
            OpenAIAPIPricing.transcription(model: "gpt-transcribe", usage: usage),
            937_500_000)
    }

    func testResponsesUsageSeparatesCachedInputAtReturnedServiceTier() throws {
        let data = Data(
            #"""
            {
              "model": "gpt-5.6-luna",
              "service_tier": "default",
              "output": [],
              "usage": {
                "input_tokens": 100,
                "input_tokens_details": {"cached_tokens": 20},
                "output_tokens": 10,
                "total_tokens": 110
              }
            }
            """#.utf8)

        let response = try JSONDecoder().decode(ResponsesResponse.self, from: data)
        let usage = try XCTUnwrap(response.usage)
        let cost = OpenAIAPIPricing.gpt56Luna(
            inputTokens: usage.inputTokens,
            cachedInputTokens: usage.inputTokensDetails?.cachedTokens ?? 0,
            outputTokens: usage.outputTokens,
            serviceTier: response.serviceTier)

        XCTAssertEqual(cost, 142_000_000)
    }

    func testLedgerPersistsEveryRecordedCallAndExactTotal() async throws {
        let suite = "APICostTests.\(UUID().uuidString)"
        try XCTUnwrap(UserDefaults(suiteName: suite)).removePersistentDomain(forName: suite)
        let ledger = APICostLedger(suiteName: suite)

        await ledger.record(
            APICostRecord(model: "gpt-live-transcribe", operation: "live", costPicodollars: 3_400_000_000))
        await ledger.record(
            APICostRecord(model: "gpt-5.6-luna", operation: "format", costPicodollars: 142_000_000))

        let reloaded = APICostLedger(suiteName: suite)
        let summary = await reloaded.summary()
        XCTAssertEqual(summary.totalPicodollars, 3_542_000_000)
        XCTAssertEqual(summary.callCount, 2)
        XCTAssertEqual(summary.formattedUSD, "$0.00")

        await reloaded.reset()
        let resetSummary = await reloaded.summary()
        XCTAssertEqual(resetSummary, .zero)
        try XCTUnwrap(UserDefaults(suiteName: suite)).removePersistentDomain(forName: suite)
    }
}
