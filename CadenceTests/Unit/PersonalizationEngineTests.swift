import XCTest

@testable import Cadence

final class PersonalizationEngineTests: XCTestCase {
    func testFR011DictionaryMatchesWholePhraseCaseInsensitively() {
        let snapshot = PersonalizationSnapshot(
            dictionary: [
                DictionaryEntry(id: UUID(), spokenForm: "open ai", output: "OpenAI", isEnabled: true)
            ]
        )
        XCTAssertEqual(
            PersonalizationEngine.apply("OPEN AI is useful", snapshot: snapshot), "OpenAI is useful")
        XCTAssertEqual(PersonalizationEngine.apply("open airway", snapshot: snapshot), "open airway")
    }

    func testFR012SnippetUsesLongestTriggerAndVariables() {
        let snapshot = PersonalizationSnapshot(
            snippets: [
                Snippet(id: UUID(), trigger: "sign off", expansion: "Short", isEnabled: true),
                Snippet(
                    id: UUID(), trigger: "work sign off", expansion: "Regards\n{clipboard}", isEnabled: true),
            ]
        )
        XCTAssertEqual(
            PersonalizationEngine.apply("work sign off", snapshot: snapshot, clipboard: "Om"),
            "Regards\nOm"
        )
    }
}
