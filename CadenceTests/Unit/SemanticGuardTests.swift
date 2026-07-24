import XCTest

@testable import Cadence

final class SemanticGuardTests: XCTestCase {
    func testFR004PreservesCriticalEntitiesAndNegation() {
        let original = "do not email om@example.com about $42 on 2026-07-20"
        let protected = SemanticGuard.protect(original)
        let candidate = protected.text.replacingOccurrences(of: "do not email", with: "Do not email") + "."
        let restored = SemanticGuard.validateAndRestore(
            candidate: candidate,
            original: original,
            protected: protected,
            mode: .balanced
        )
        XCTAssertEqual(restored, "Do not email om@example.com about $42 on 2026-07-20.")
    }

    func testFR004RejectsLostNegation() {
        let original = "do not publish this"
        let protected = SemanticGuard.protect(original)
        XCTAssertNil(
            SemanticGuard.validateAndRestore(
                candidate: "publish this",
                original: original,
                protected: protected,
                mode: .balanced
            )
        )
    }

    func testFR004FallbackIsDeterministic() {
        XCTAssertEqual(SemanticGuard.localFallback("  hello   cadence  "), "Hello cadence.")
    }

    func testFR004AllowsContextualRecognitionRepair() {
        let original =
            "Shoulder also I'll add that because many times it's not tasting in the application"
        let protected = SemanticGuard.protect(original)
        let restored = SemanticGuard.validateAndRestore(
            candidate: "Should we also add that because many times it's not pasting in the application?",
            original: original,
            protected: protected,
            mode: .balanced
        )
        XCTAssertEqual(
            restored,
            "Should we also add that because many times it's not pasting in the application?"
        )
    }

    func testRejectsEnglishTranscriptTranslatedIntoRomanizedHindi() {
        let original =
            "Will this convert or work for all types of agreements, or only what we have selected?"
        let protected = SemanticGuard.protect(original)

        XCTAssertNil(
            SemanticGuard.validateAndRestore(
                candidate:
                    "Kya koi nishchit soochi hai jise hum ek samjhaute mein jaanchte hain, ya yahan kuchh bhi ho sakta hai?",
                original: original,
                protected: protected,
                mode: .balanced
            )
        )
    }

    func testOverlappingEntityPatternsPreferTheCompleteEntity() {
        let original = "Visit https://example.com/v1/2026 and pay $42."
        let protected = SemanticGuard.protect(original)

        XCTAssertEqual(protected.replacements.values.filter { $0.hasPrefix("https://") }.count, 1)
        XCTAssertFalse(protected.replacements.values.contains("2026"))
        XCTAssertEqual(
            SemanticGuard.validateAndRestore(
                candidate: protected.text,
                original: original,
                protected: protected,
                mode: .balanced),
            original)
    }

    func testDuplicateEntitiesReceiveIndependentCollisionSafeTokens() {
        let original = "Keep ⟦CADENCE_0⟧, $42, and $42."
        let protected = SemanticGuard.protect(original)

        XCTAssertEqual(protected.replacements.values.filter { $0 == "$42" }.count, 2)
        XCTAssertFalse(protected.replacements.keys.contains("⟦CADENCE_0⟧"))
        XCTAssertEqual(
            SemanticGuard.validateAndRestore(
                candidate: protected.text,
                original: original,
                protected: protected,
                mode: .balanced),
            original)
    }
}
