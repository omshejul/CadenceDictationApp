import XCTest

@testable import Cadence

final class TranscriptCompletenessReconcilerTests: XCTestCase {
    func testFR003PreservesPreviewWhenAuthoritativeResultIsTruncated() {
        let result = TranscriptCompletenessReconciler.reconcile(
            authoritative: "This is the first sentence.",
            preview: "This is the first sentence. This is the second sentence.")

        XCTAssertEqual(result, "This is the first sentence. This is the second sentence.")
    }

    func testFR003PreservesLongerPreviewAcrossMinorRecognitionDifference() {
        let result = TranscriptCompletenessReconciler.reconcile(
            authoritative: "We need to fix this timing issue.",
            preview: "We need to fix the timing issue. It drops the ending.")

        XCTAssertEqual(result, "We need to fix the timing issue. It drops the ending.")
    }

    func testFR003KeepsAuthoritativeResultWhenItIsMoreComplete() {
        let result = TranscriptCompletenessReconciler.reconcile(
            authoritative: "This is the complete corrected sentence.",
            preview: "This is the complete sentence.")

        XCTAssertEqual(result, "This is the complete corrected sentence.")
    }

    func testFR003UsesPreviewWhenAuthoritativeResultIsEmpty() {
        let result = TranscriptCompletenessReconciler.reconcile(
            authoritative: "",
            preview: "The complete live transcript remains available.")

        XCTAssertEqual(result, "The complete live transcript remains available.")
    }

    func testFR003DoesNotMergeUnrelatedPreviewText() {
        let result = TranscriptCompletenessReconciler.reconcile(
            authoritative: "Use the selected microphone.",
            preview: "Open a completely different application and continue writing.")

        XCTAssertEqual(result, "Use the selected microphone.")
    }

    func testFR003DoesNotTreatAPartialWordAsAMatchingPrefix() {
        let result = TranscriptCompletenessReconciler.reconcile(
            authoritative: "The",
            preview: "There is unrelated preview text.")

        XCTAssertEqual(result, "The")
    }
}
