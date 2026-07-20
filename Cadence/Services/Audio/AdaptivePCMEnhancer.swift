import Foundation

struct AdaptivePCMEnhancer: Sendable {
    static let targetRMS: Float = 0.10
    static let maximumGain: Float = 4
    static let silenceFloor: Float = 0.0025

    private(set) var currentGain: Float = 1

    mutating func reset() {
        currentGain = 1
    }

    mutating func process(_ pcm16: Data) -> Data {
        guard pcm16.count >= MemoryLayout<Int16>.size else { return pcm16 }
        var bytes = [UInt8](pcm16)
        let inputRMS = Self.rms(bytes)
        let desiredGain: Float
        if inputRMS < Self.silenceFloor {
            desiredGain = 1
        } else {
            desiredGain = min(Self.maximumGain, max(1, Self.targetRMS / inputRMS))
        }

        // Reduce gain quickly when the input gets loud, then recover smoothly so
        // background noise between words does not cause obvious pumping.
        let smoothing: Float = desiredGain < currentGain ? 0.85 : 0.60
        currentGain += (desiredGain - currentGain) * smoothing

        for offset in stride(from: 0, to: bytes.count - 1, by: 2) {
            let bits = UInt16(bytes[offset]) | (UInt16(bytes[offset + 1]) << 8)
            let sample = Float(Int16(bitPattern: bits)) / 32_768
            let limited = Self.softLimit(sample * currentGain)
            let quantized = Int16(clamping: Int((limited * 32_767).rounded()))
            let outputBits = UInt16(bitPattern: quantized)
            bytes[offset] = UInt8(truncatingIfNeeded: outputBits)
            bytes[offset + 1] = UInt8(truncatingIfNeeded: outputBits >> 8)
        }
        return Data(bytes)
    }

    static func rms(_ pcm16: Data) -> Float {
        rms([UInt8](pcm16))
    }

    private static func rms(_ bytes: [UInt8]) -> Float {
        let sampleCount = bytes.count / 2
        guard sampleCount > 0 else { return 0 }
        var sum: Double = 0
        for offset in stride(from: 0, to: sampleCount * 2, by: 2) {
            let bits = UInt16(bytes[offset]) | (UInt16(bytes[offset + 1]) << 8)
            let normalized = Double(Int16(bitPattern: bits)) / 32_768
            sum += normalized * normalized
        }
        return Float(sqrt(sum / Double(sampleCount)))
    }

    private static func softLimit(_ value: Float) -> Float {
        let magnitude = abs(value)
        guard magnitude > 0.90 else { return value }
        let compressed = 0.90 + 0.10 * (1 - exp(-(magnitude - 0.90) / 0.10))
        return copysign(min(compressed, 0.999), value)
    }
}
