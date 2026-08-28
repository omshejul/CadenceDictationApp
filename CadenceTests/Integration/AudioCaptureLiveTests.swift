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
            _ = await service.stop()
            chunkTask.cancel()

            guard let chunk = await box.value else { return }
            XCTAssertEqual(chunk.sessionID, sessionID)
            XCTAssertEqual(chunk.sampleRate, 24_000)
            XCTAssertFalse(chunk.pcm16.isEmpty)
            XCTAssertEqual(chunk.pcm16.count % MemoryLayout<Int16>.size, 0)
        #endif
    }

    func testAuthorizedMicrophoneProducesChunksAcrossConsecutiveSessions() async throws {
        #if !CADENCE_LIVE_AUDIO_TESTS
            throw XCTSkip("Run with make test-live to exercise consecutive microphone sessions.")
        #else
            guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
                throw XCTSkip(
                    "Grant microphone access to the Cadence test host, then rerun make test-live.")
            }
            let service = AVAudioCaptureService()
            let receivedSession = LiveAudioSessionBox()
            let chunkTask = Task {
                for try await chunk in service.chunks {
                    await receivedSession.receive(chunk.sessionID)
                }
            }

            for sessionNumber in 1...5 {
                let sessionID = SessionID()
                try await service.start(sessionID: sessionID, deviceID: nil)
                for _ in 0..<100 {
                    if await receivedSession.contains(sessionID) { break }
                    try await Task.sleep(for: .milliseconds(20))
                }
                let received = await receivedSession.contains(sessionID)
                _ = await service.stop()
                XCTAssertTrue(received, "No microphone chunk for session \(sessionNumber)")
            }
            chunkTask.cancel()
        #endif
    }
}

private actor LiveAudioChunkBox {
    private(set) var value: AudioChunk?

    func store(_ chunk: AudioChunk) {
        value = chunk
    }
}

private actor LiveAudioSessionBox {
    private var sessionIDs: Set<SessionID> = []

    func receive(_ sessionID: SessionID) {
        sessionIDs.insert(sessionID)
    }

    func contains(_ sessionID: SessionID) -> Bool { sessionIDs.contains(sessionID) }
}
