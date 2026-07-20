import AVFoundation
import XCTest

@testable import Cadence

final class AudioCaptureLiveTests: XCTestCase {
    func testAuthorizedMicrophoneProduces24kHzPCM() async throws {
        #if !CADENCE_LIVE_AUDIO_TESTS
            throw XCTSkip("Run with make test-live to exercise the authorized microphone.")
        #else
            guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
                throw XCTSkip(
                    "Grant microphone access to the Cadence test host, then rerun make test-live.")
            }
            let service = AVAudioCaptureService()
            let sessionID = SessionID()
            let received = expectation(description: "24 kHz microphone chunk")
            let box = LiveAudioChunkBox()
            let chunkTask = Task {
                var iterator = service.chunks.makeAsyncIterator()
                if let chunk = try? await iterator.next() {
                    await box.store(chunk)
                    received.fulfill()
                }
            }

            try await service.start(sessionID: sessionID, deviceID: nil)
            await fulfillment(of: [received], timeout: 5)
            await service.stop()
            chunkTask.cancel()

            guard let chunk = await box.value else { return }
            XCTAssertEqual(chunk.sessionID, sessionID)
            XCTAssertEqual(chunk.sampleRate, 24_000)
            XCTAssertFalse(chunk.pcm16.isEmpty)
            XCTAssertEqual(chunk.pcm16.count % MemoryLayout<Int16>.size, 0)
        #endif
    }
}

private actor LiveAudioChunkBox {
    private(set) var value: AudioChunk?

    func store(_ chunk: AudioChunk) {
        value = chunk
    }
}
