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

    func testAdaptiveGainRaisesQuietSpeechWithoutClipping() {
        var enhancer = AdaptivePCMEnhancer()
        let input = pcmSine(amplitude: 0.01)

        let output = enhancer.process(input)

        XCTAssertGreaterThan(AdaptivePCMEnhancer.rms(output), AdaptivePCMEnhancer.rms(input) * 2)
        XCTAssertLessThanOrEqual(peak(output), 32_767)
    }

    func testAdaptiveGainDoesNotRaiseNearSilence() {
        var enhancer = AdaptivePCMEnhancer()
        let input = pcmSine(amplitude: 0.001)

        let output = enhancer.process(input)

        XCTAssertEqual(AdaptivePCMEnhancer.rms(output), AdaptivePCMEnhancer.rms(input), accuracy: 0.0001)
    }

    func testAdaptiveGainRecoversQuicklyForLoudInput() {
        var enhancer = AdaptivePCMEnhancer()
        _ = enhancer.process(pcmSine(amplitude: 0.01))

        let output = enhancer.process(pcmSine(amplitude: 0.85))

        XCTAssertLessThanOrEqual(peak(output), 32_767)
        XCTAssertGreaterThan(AdaptivePCMEnhancer.rms(output), 0.4)
    }

    private func pcmSine(amplitude: Float, sampleCount: Int = 1_200) -> Data {
        var bytes: [UInt8] = []
        bytes.reserveCapacity(sampleCount * 2)
        for index in 0..<sampleCount {
            let value = sin(Float(index) * 0.08) * amplitude
            let sample = Int16(clamping: Int((value * 32_767).rounded()))
            let bits = UInt16(bitPattern: sample)
            bytes.append(UInt8(truncatingIfNeeded: bits))
            bytes.append(UInt8(truncatingIfNeeded: bits >> 8))
        }
        return Data(bytes)
    }

    private func peak(_ data: Data) -> Int {
        let bytes = [UInt8](data)
        var result = 0
        for offset in stride(from: 0, to: bytes.count - 1, by: 2) {
            let bits = UInt16(bytes[offset]) | (UInt16(bytes[offset + 1]) << 8)
            result = max(result, abs(Int(Int16(bitPattern: bits))))
        }
        return result
    }
}
