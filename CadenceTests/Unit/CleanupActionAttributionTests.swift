import XCTest

@testable import Cadence

final class CleanupActionAttributionTests: XCTestCase {
    func testFR019AttributesLocalCleanupActionsWithoutStoringNewContent() {
        let session = DictationSession(
            id: UUID(),
            createdAt: Date(),
            durationSeconds: 3,
            language: "en",
            appCategory: .email,
            rawText: "Um I I met open eye insert signature",
            finalText: "I met OpenAI. Kind regards Om",
            status: "inserted")
        var personalization = PersonalizationSnapshot()
        personalization.dictionary = [
            DictionaryEntry(id: UUID(), spokenForm: "open eye", output: "OpenAI", isEnabled: true)
        ]
        personalization.snippets = [
            Snippet(
                id: UUID(), trigger: "insert signature", expansion: "Kind regards Om",
                isEnabled: true)
        ]

        let counts = CleanupActionAttribution.counts(
            sessions: [session], personalization: personalization)

        XCTAssertEqual(counts[.fillerRemoval], 1)
        XCTAssertEqual(counts[.repetitionRemoval], 1)
        XCTAssertEqual(counts[.formatting], 1)
        XCTAssertEqual(counts[.dictionary], 1)
        XCTAssertEqual(counts[.snippets], 1)
    }

    func testFR019IgnoresSessionsWithoutBothTranscriptStages() {
        let session = DictationSession(
            id: UUID(), createdAt: Date(), durationSeconds: 1, language: "en",
            appCategory: .other, rawText: "um", status: "inserted")

        let counts = CleanupActionAttribution.counts(
            sessions: [session], personalization: PersonalizationSnapshot())

        XCTAssertTrue(counts.values.allSatisfy { $0 == 0 })
    }
}
