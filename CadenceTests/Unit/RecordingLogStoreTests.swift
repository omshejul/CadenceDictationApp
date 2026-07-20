import XCTest

@testable import Cadence

final class RecordingLogStoreTests: XCTestCase {
    func testRecordingMetadataPersistsWithoutAudioContent() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "CadenceTests.\(UUID().uuidString)"))
        let entry = RecordingLogEntry(
            id: UUID(), sessionID: UUID(), timestamp: Date(), state: "Listening",
            audioChunks: 4, audioBytes: 9_600)

        RecordingLogStore.save([entry], defaults: defaults)

        XCTAssertEqual(RecordingLogStore.load(defaults: defaults), [entry])
        RecordingLogStore.clear(defaults: defaults)
        XCTAssertTrue(RecordingLogStore.load(defaults: defaults).isEmpty)
    }
}
