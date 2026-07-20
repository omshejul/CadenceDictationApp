import AVFoundation
import XCTest

@testable import Cadence

final class AudioConversionTests: XCTestCase {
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

}
