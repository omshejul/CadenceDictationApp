import XCTest

@testable import Cadence

final class AudioConversionTests: XCTestCase {
    func testBuiltInMicrophoneIsTheAutomaticPreference() {
        let devices = [
            AudioInputDevice(id: "external", name: "USB Microphone", isBuiltIn: false),
            AudioInputDevice(id: "built-in", name: "Mac Microphone", isBuiltIn: true),
        ]

        let preferred = AudioDeviceCatalog.preferredInputDevice(selectedID: nil, devices: devices)

        XCTAssertEqual(preferred?.id, "built-in")
    }

    func testExplicitExternalMicrophoneOverridesBuiltInPreference() {
        let devices = [
            AudioInputDevice(id: "built-in", name: "Mac Microphone", isBuiltIn: true),
            AudioInputDevice(id: "external", name: "USB Microphone", isBuiltIn: false),
        ]

        let preferred = AudioDeviceCatalog.preferredInputDevice(
            selectedID: "external", devices: devices)

        XCTAssertEqual(preferred?.id, "external")
    }

    func testMissingExternalMicrophoneFallsBackToBuiltIn() {
        let devices = [
            AudioInputDevice(id: "built-in", name: "Mac Microphone", isBuiltIn: true)
        ]

        let preferred = AudioDeviceCatalog.preferredInputDevice(
            selectedID: "disconnected", devices: devices)

        XCTAssertEqual(preferred?.id, "built-in")
    }

    func testDevanagariTranscriptIsConvertedToLatinLetters() {
        let result = TranscriptScriptPolicy.latinized("यह ठीक है")

        XCTAssertFalse(TranscriptScriptPolicy.containsDevanagari(result))
        XCTAssertTrue(result.range(of: #"^[A-Za-z ]+$"#, options: .regularExpression) != nil)
    }

    func testLatinTranscriptIsUnchanged() {
        XCTAssertEqual(
            TranscriptScriptPolicy.latinized("Yeh theek hai"),
            "Yeh theek hai")
    }

    func testArabicScriptTranscriptIsConvertedToLatinLetters() {
        let result = TranscriptScriptPolicy.latinized("کیا یہ کام کرے گا")

        XCTAssertFalse(TranscriptScriptPolicy.containsArabic(result))
    }

    func testArabicScriptIsNormalizedWithoutDiscardingTheTranscript() {
        let normalized = TranscriptionLanguagePolicy.normalize(
            "کیا یہ تمام معاہدوں کے لیے کام کرے گا")

        XCTAssertFalse(normalized.isEmpty)
        XCTAssertFalse(TranscriptScriptPolicy.containsArabic(normalized))
        XCTAssertEqual(
            TranscriptionLanguagePolicy.normalize(
                "Kya yeh tamam muahidon ke liye kaam kare ga"),
            "Kya yeh tamam muahidon ke liye kaam kare ga")
    }

    func testHindiLatinScriptIsUnchanged() {
        XCTAssertEqual(
            TranscriptionLanguagePolicy.normalize(
                "Kya yeh sabhi agreements ke liye kaam karega"),
            "Kya yeh sabhi agreements ke liye kaam karega")
    }

    func testSupportedLatinLanguagesAreAcceptedWithoutHeuristicGuessing() {
        let samples = [
            ("es", "¿Funcionará esto con todos los acuerdos?"),
            ("fr", "Est-ce que cela fonctionnera pour tous les accords ?"),
            ("de", "Funktioniert das für alle Vereinbarungen?"),
        ]

        for (_, text) in samples {
            XCTAssertEqual(TranscriptionLanguagePolicy.normalize(text), text)
        }
    }

    func testNormalizationNeverFailsForUnexpectedScripts() {
        let result = TranscriptionLanguagePolicy.normalize("کیا یہ کام کرے گا")

        XCTAssertFalse(result.isEmpty)
        XCTAssertFalse(TranscriptScriptPolicy.containsArabic(result))
    }

    func testSilentAudioCannotBecomeAHallucinatedTranscript() {
        let evidence = AudioSignalEvidence.analyze(pcm16: Data(repeating: 0, count: 48_000))

        XCTAssertFalse(evidence.hasAudibleSignal)
        XCTAssertFalse(TranscriptEvidenceFilter.accepts("hello", evidence: evidence))
        XCTAssertFalse(TranscriptEvidenceFilter.accepts("open the app", evidence: evidence))
    }

    func testKnownHallucinationIsRejectedEvenWhenBackgroundNoiseLooksSpeechLike() {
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
        XCTAssertFalse(TranscriptEvidenceFilter.accepts("hello", evidence: evidence))
        XCTAssertFalse(TranscriptEvidenceFilter.accepts("Context:", evidence: evidence))
    }

    func testOrdinaryShortTranscriptIsNotRejectedByNoiseHeuristic() {
        let weakEvidence = AudioSignalEvidence(
            peakDBFS: -30, dynamicRangeDB: 4.8, activeFrameCount: 2)

        XCTAssertTrue(TranscriptEvidenceFilter.accepts("send it now", evidence: weakEvidence))
        XCTAssertFalse(TranscriptEvidenceFilter.accepts("hello", evidence: weakEvidence))
        XCTAssertFalse(TranscriptEvidenceFilter.accepts("Context:", evidence: weakEvidence))
    }

}
