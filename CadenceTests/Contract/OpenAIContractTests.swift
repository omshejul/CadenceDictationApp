import XCTest

@testable import Cadence

final class OpenAIContractTests: XCTestCase {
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

    func testFR004ParsesAllResponseOutputTextParts() throws {
        let data = Data(
            #"{"output":[{"type":"reasoning","content":[]},{"type":"message","content":[{"type":"output_text","text":"Hello "},{"type":"output_text","text":"world"}]}]}"#
                .utf8)
        let response = try JSONDecoder().decode(ResponsesResponse.self, from: data)
        let text = response.output.filter { $0.type == "message" }.flatMap(\.content).compactMap(\.text)
            .joined()
        XCTAssertEqual(text, "Hello world")
    }
}
