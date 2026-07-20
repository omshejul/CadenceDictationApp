import XCTest

@testable import Cadence

final class DictionarySuggestionEngineTests: XCTestCase {
    func testFR011RequiresThreeMatchingCorrectionsAndNeverAutoAdds() {
        let observations = (0..<3).map { index in
            CorrectionObservation(
                id: UUID(), spokenForm: index == 1 ? " OPEN ai " : "open ai",
                desiredOutput: "OpenAI", createdAt: Date(timeIntervalSince1970: Double(index)))
        }

        XCTAssertTrue(
            DictionarySuggestionEngine.suggestions(
                observations: Array(observations.prefix(2)), existingDictionary: []
            ).isEmpty)
        let suggestions = DictionarySuggestionEngine.suggestions(
            observations: observations, existingDictionary: [])
        XCTAssertEqual(
            suggestions,
            [
                DictionarySuggestion(
                    spokenForm: "open ai", desiredOutput: "OpenAI", observationCount: 3)
            ])
    }

    func testFR011ExistingDictionarySuppressesSuggestion() {
        let observations = (0..<4).map { index in
            CorrectionObservation(
                id: UUID(), spokenForm: "open ai", desiredOutput: "OpenAI",
                createdAt: Date(timeIntervalSince1970: Double(index)))
        }
        let existing = [
            DictionaryEntry(id: UUID(), spokenForm: "Open AI", output: "OpenAI", isEnabled: true)
        ]

        XCTAssertTrue(
            DictionarySuggestionEngine.suggestions(
                observations: observations, existingDictionary: existing
            ).isEmpty)
    }
}
