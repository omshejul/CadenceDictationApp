import AVFoundation
import CoreAudio
import XCTest

@testable import Cadence

final class AudioConversionTests: XCTestCase {
    func testBluetoothOutputDoesNotEnableFullDuplexVoiceProcessing() {
        XCTAssertFalse(
            AVAudioCaptureService.shouldUseVoiceProcessing(
                outputTransportType: kAudioDeviceTransportTypeBluetooth))
        XCTAssertFalse(
            AVAudioCaptureService.shouldUseVoiceProcessing(
                outputTransportType: kAudioDeviceTransportTypeBluetoothLE))
        XCTAssertTrue(
            AVAudioCaptureService.shouldUseVoiceProcessing(
                outputTransportType: kAudioDeviceTransportTypeBuiltIn))
        XCTAssertTrue(AVAudioCaptureService.shouldUseVoiceProcessing(outputTransportType: nil))
    }

    func testFR003DownsamplesStereo48kHzWithoutUndersizedOutputBuffer() throws {
        let format = try XCTUnwrap(
            AVAudioFormat(
                commonFormat: .pcmFormatFloat32, sampleRate: 48_000, channels: 2,
                interleaved: false))
        let input = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 1_200))
        input.frameLength = 1_200
        for channel in 0..<Int(format.channelCount) {
            let samples = try XCTUnwrap(input.floatChannelData?[channel])
            for frame in 0..<Int(input.frameLength) {
                samples[frame] = sin(Float(frame) * 0.04)
            }
        }

        let data = try XCTUnwrap(PCM24kConverter.convert(input))

        XCTAssertFalse(data.isEmpty)
        XCTAssertEqual(data.count % MemoryLayout<Int16>.size, 0)
        XCTAssertTrue((1_192...1_208).contains(data.count))
    }

    func testHighAccuracyTranscriberWrapsPCMAs24kHzMonoWave() {
        let pcm = Data([0x34, 0x12, 0x78, 0x56])

        let wave = OpenAIHighAccuracyTranscriber.waveData(pcm16: pcm)

        XCTAssertEqual(String(data: wave[0..<4], encoding: .ascii), "RIFF")
        XCTAssertEqual(String(data: wave[8..<12], encoding: .ascii), "WAVE")
        XCTAssertEqual(Array(wave[22..<24]), [1, 0])
        XCTAssertEqual(Array(wave[24..<28]), [0xC0, 0x5D, 0, 0])
        XCTAssertEqual(Array(wave[40..<44]), [4, 0, 0, 0])
        XCTAssertEqual(Data(wave[44...]), pcm)
    }

    func testHighAccuracyTranscriberRequestsDeterministicBatchTranscription() throws {
        let boundary = "test-boundary"
        let body = OpenAIHighAccuracyTranscriber.multipartBody(
            wave: Data("wave-data".utf8), language: "en", boundary: boundary)
        let text = try XCTUnwrap(String(data: body, encoding: .utf8))

        XCTAssertTrue(text.contains("gpt-4o-transcribe"))
        XCTAssertTrue(text.contains("response_format\"\r\n\r\njson"))
        XCTAssertTrue(text.contains("temperature\"\r\n\r\n0"))
        XCTAssertTrue(text.contains("language\"\r\n\r\nen"))
        XCTAssertFalse(text.contains("chunking_strategy"))
        XCTAssertFalse(text.contains("prompt"))
        XCTAssertTrue(text.contains("Content-Type: audio/wav"))
        XCTAssertTrue(text.hasSuffix("--\(boundary)--\r\n"))
    }

    func testHighAccuracyTranscriberAllowsLanguageAutoDetection() throws {
        let body = OpenAIHighAccuracyTranscriber.multipartBody(
            wave: Data(), language: "auto", boundary: "test-boundary")
        let text = try XCTUnwrap(String(data: body, encoding: .utf8))

        XCTAssertFalse(text.contains("name=\"language\""))
    }

    func testSilentAudioCannotBecomeAHallucinatedTranscript() {
        let evidence = AudioSignalEvidence.analyze(pcm16: Data(repeating: 0, count: 48_000))

        XCTAssertFalse(evidence.hasAudibleSignal)
        XCTAssertFalse(TranscriptEvidenceFilter.accepts("hello", evidence: evidence))
        XCTAssertFalse(TranscriptEvidenceFilter.accepts("open the app", evidence: evidence))
    }

    func testShortTranscriptRequiresSpeechLikeAudioDynamics() {
        var samples = [Int16](repeating: 0, count: 24_000)
        for index in 4_800..<7_200 {
            samples[index] = Int16(sin(Double(index) * 0.08) * 12_000)
        }
        for index in 12_000..<16_800 {
            samples[index] = Int16(sin(Double(index) * 0.05) * 8_000)
        }
        let pcm = samples.withUnsafeBytes { Data($0) }
        let evidence = AudioSignalEvidence.analyze(pcm16: pcm)

        XCTAssertTrue(evidence.hasSpeechLikeDynamics)
        XCTAssertTrue(TranscriptEvidenceFilter.accepts("hello", evidence: evidence))
    }

}
