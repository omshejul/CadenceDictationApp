import XCTest

@testable import Cadence

final class OpenAIContractTests: XCTestCase {
    func testFR004UsesContextualCleanupModelAndReasoning() {
        XCTAssertEqual(OpenAIResponsesCleaner.cleanupModel, "gpt-5.6-luna")
        XCTAssertEqual(OpenAIResponsesCleaner.cleanupReasoningEffort, "low")
        XCTAssertEqual(OpenAIResponsesCleaner.cleanupServiceTier, "default")
        XCTAssertEqual(PromptCatalog.cleanupVersion, "cleanup-v4")
        XCTAssertTrue(PromptCatalog.cleanup.contains("Correct probable homophones"))
        XCTAssertTrue(PromptCatalog.cleanup.contains("Nearby text may disambiguate vocabulary and intent"))
        XCTAssertTrue(PromptCatalog.cleanup.contains("Never translate"))
        XCTAssertFalse(
            PromptCatalog.cleanupInstructions(language: "en").contains(
                PromptCatalog.romanizedHindiInstruction))
        XCTAssertTrue(
            PromptCatalog.cleanupInstructions(language: "hi").contains(
                PromptCatalog.romanizedHindiInstruction))
    }

    @MainActor
    func testFR003UsesRealtimeTranscriptionIntentAndModelInTheirRequiredPositions() {
        XCTAssertEqual(AppModel.defaultLanguage, "auto")
        XCTAssertEqual(OpenAIRealtimeTranscriber.connectionIntent, "transcription")
        XCTAssertEqual(OpenAIRealtimeTranscriber.previewTranscriptionModel, "gpt-live-transcribe")
        XCTAssertEqual(OpenAIRealtimeTranscriber.finalTranscriptionModel, "gpt-transcribe")
        XCTAssertEqual(OpenAIRealtimeTranscriber.noiseReductionType, "far_field")
        XCTAssertEqual(OpenAIRealtimeTranscriber.sessionUpdateTimeout, .seconds(3))
        XCTAssertEqual(DictationCoordinator.transcriptionDelay, .minimal)
    }

    func testFR003RealtimeSessionUsesLanguageHintsAndMinimalDelay() throws {
        let data = try OpenAIRealtimeTranscriber.sessionUpdateData(
            configuration: TranscriptionConfiguration(
                sessionID: SessionID(), language: "en", delay: .minimal))
        let json = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any])
        let session = try XCTUnwrap(json["session"] as? [String: Any])
        let audio = try XCTUnwrap(session["audio"] as? [String: Any])
        let input = try XCTUnwrap(audio["input"] as? [String: Any])
        let transcription = try XCTUnwrap(input["transcription"] as? [String: Any])

        XCTAssertEqual(transcription["languages"] as? [String], ["en"])
        XCTAssertEqual(transcription["delay"] as? String, "minimal")
        XCTAssertNil(transcription["language"])
        XCTAssertNil(transcription["prompt"])
    }

    func testFR003RealtimeSessionAllowsAutomaticLanguageDetection() throws {
        let data = try OpenAIRealtimeTranscriber.sessionUpdateData(
            configuration: TranscriptionConfiguration(
                sessionID: SessionID(), language: "auto", delay: .minimal))
        let json = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any])
        let session = try XCTUnwrap(json["session"] as? [String: Any])
        let audio = try XCTUnwrap(session["audio"] as? [String: Any])
        let input = try XCTUnwrap(audio["input"] as? [String: Any])
        let transcription = try XCTUnwrap(input["transcription"] as? [String: Any])

        XCTAssertNil(transcription["languages"])
        XCTAssertNil(transcription["language"])
    }

    func testFR003ReconnectUsesRequiredExponentialSchedule() {
        XCTAssertEqual(
            OpenAIRealtimeTranscriber.reconnectDelays,
            [.milliseconds(500), .seconds(1), .seconds(2), .seconds(4)]
        )
    }

    func testFR003CommittedSessionSwitchesModelWithoutLiveOnlyDelaySetting() throws {
        let data = try OpenAIRealtimeTranscriber.sessionUpdateData(
            configuration: TranscriptionConfiguration(
                sessionID: SessionID(), language: "en", delay: .minimal),
            model: OpenAIRealtimeTranscriber.finalTranscriptionModel,
            delay: nil)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let session = try XCTUnwrap(json["session"] as? [String: Any])
        let audio = try XCTUnwrap(session["audio"] as? [String: Any])
        let input = try XCTUnwrap(audio["input"] as? [String: Any])
        let transcription = try XCTUnwrap(input["transcription"] as? [String: Any])

        XCTAssertEqual(transcription["model"] as? String, "gpt-transcribe")
        XCTAssertEqual(transcription["languages"] as? [String], ["en"])
        XCTAssertNil(transcription["delay"])
    }

    func testFR003ParsesDeltaAndCompletedEventsWithoutDuplication() throws {
        let uuid = try XCTUnwrap(UUID(uuidString: "00000000-0000-0000-0000-000000000001"))
        let id = SessionID(uuid)
        let delta = Data(
            #"{"type":"conversation.item.input_audio_transcription.delta","item_id":"a","delta":"Hel"}"#.utf8)
        let completed = Data(
            #"{"type":"conversation.item.input_audio_transcription.completed","item_id":"a","transcript":"Hello"}"#
                .utf8)
        XCTAssertEqual(
            OpenAIRealtimeTranscriber.parseEvent(delta, sessionID: id), .partial(id, itemID: "a", text: "Hel")
        )
        XCTAssertEqual(
            OpenAIRealtimeTranscriber.parseEvent(completed, sessionID: id),
            .final(id, itemID: "a", text: "Hello"))
    }

    func testFR003ParsesProviderItemOrderingMetadata() {
        let id = SessionID()
        let data = Data(
            #"{"type":"conversation.item.created","previous_item_id":"a","item":{"id":"b"}}"#.utf8)
        XCTAssertEqual(
            OpenAIRealtimeTranscriber.parseEvent(data, sessionID: id),
            .itemCreated(id, itemID: "b", previousItemID: "a"))
    }

    func testFR003TreatsEmptyAudioCommitAsQuietCancellation() {
        let id = SessionID()
        let data = Data(
            #"{"type":"error","error":{"code":"input_audio_buffer_commit_empty"}}"#.utf8)
        XCTAssertEqual(
            OpenAIRealtimeTranscriber.parseEvent(data, sessionID: id),
            .failed(id, .cancelled))
    }

    func testFR003RecognizesSessionUpdateAcknowledgement() {
        XCTAssertEqual(
            OpenAIRealtimeTranscriber.eventType(Data(#"{"type":"session.updated"}"#.utf8)),
            "session.updated")
    }

    func testFR004ParsesAllResponseOutputTextParts() throws {
        let data = Data(
            #"{"output":[{"type":"reasoning","content":[]},{"type":"message","content":[{"type":"output_text","text":"Hello "},{"type":"output_text","text":"world"}]}]}"#
                .utf8)
        let response = try JSONDecoder().decode(ResponsesResponse.self, from: data)
        let text = response.output.filter { $0.type == "message" }.flatMap(\.content).compactMap(\.text)
            .joined()
        XCTAssertEqual(text, "Hello world")
    }

    func testFR004RetryAfterIsBoundedAndHasDeterministicDefault() {
        XCTAssertEqual(OpenAIResponsesCleaner.retryDelay(headers: [:]), .milliseconds(250))
        XCTAssertEqual(OpenAIResponsesCleaner.retryDelay(headers: ["Retry-After": "2"]), .seconds(2))
        XCTAssertEqual(OpenAIResponsesCleaner.retryDelay(headers: ["retry-after": "20"]), .seconds(5))
    }
}
