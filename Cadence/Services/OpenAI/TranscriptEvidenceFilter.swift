import Foundation

struct AudioSignalEvidence: Equatable, Sendable {
    let peakDBFS: Double
    let dynamicRangeDB: Double
    let activeFrameCount: Int

    var hasAudibleSignal: Bool { peakDBFS > -58 }
    var hasSpeechLikeDynamics: Bool { activeFrameCount >= 4 && dynamicRangeDB >= 5 }

    static func analyze(pcm16: Data, frameSamples: Int = 480) -> AudioSignalEvidence {
        guard pcm16.count >= 2, frameSamples > 0 else {
            return AudioSignalEvidence(peakDBFS: -96, dynamicRangeDB: 0, activeFrameCount: 0)
        }
        var frames: [Double] = []
        pcm16.withUnsafeBytes { bytes in
            let sampleCount = bytes.count / MemoryLayout<Int16>.size
            for start in stride(from: 0, to: sampleCount, by: frameSamples) {
                let end = min(start + frameSamples, sampleCount)
                guard end > start else { continue }
                var sum = 0.0
                for index in start..<end {
                    let sample = bytes.loadUnaligned(
                        fromByteOffset: index * MemoryLayout<Int16>.size, as: Int16.self)
                    let normalized = Double(Int16(littleEndian: sample)) / Double(Int16.max)
                    sum += normalized * normalized
                }
                let rms = sqrt(sum / Double(end - start))
                frames.append(max(-96, 20 * log10(max(rms, 0.000_015_85))))
            }
        }
        guard !frames.isEmpty else {
            return AudioSignalEvidence(peakDBFS: -96, dynamicRangeDB: 0, activeFrameCount: 0)
        }
        let sorted = frames.sorted()
        let floor = sorted[max(0, Int(Double(sorted.count - 1) * 0.2))]
        let high = sorted[max(0, Int(Double(sorted.count - 1) * 0.9))]
        let threshold = max(-48, floor + 6)
        return AudioSignalEvidence(
            peakDBFS: sorted.last ?? -96,
            dynamicRangeDB: max(0, high - floor),
            activeFrameCount: frames.count { $0 >= threshold })
    }
}

enum TranscriptEvidenceFilter {
    static func accepts(_ transcript: String, evidence: AudioSignalEvidence) -> Bool {
        let words = transcript.split(whereSeparator: { $0.isWhitespace || $0.isPunctuation })
        guard !words.isEmpty, evidence.hasAudibleSignal else { return false }
        let normalized = words.joined(separator: " ").lowercased()
        let knownHallucinations = ["hello", "open the app", "microphone not working", "context"]
        return !knownHallucinations.contains(normalized)
    }
}
