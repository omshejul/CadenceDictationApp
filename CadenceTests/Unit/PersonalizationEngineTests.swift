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

    func testFR012SecretLikeSnippetRequiresPerCategoryApproval() {
        let snippet = Snippet(
            id: UUID(), trigger: "deploy token", expansion: "api_key=sk-abcdefghijklmnop",
            isEnabled: true, approvedSecretCategories: [.codeTerminal])
        let snapshot = PersonalizationSnapshot(snippets: [snippet])

        XCTAssertEqual(
            PersonalizationEngine.apply(
                "deploy token", snapshot: snapshot, appCategory: .workMessaging),
            "deploy token")
        XCTAssertEqual(
            PersonalizationEngine.apply(
                "deploy token", snapshot: snapshot, appCategory: .codeTerminal),
            "api_key=sk-abcdefghijklmnop")
    }

    func testFR012SecretDetectorCoversCredentialsAndAvoidsOrdinaryText() {
        let syntheticKey = "-----BEGIN " + "PRIVATE KEY-----\nabc\n-----END " + "PRIVATE KEY-----"
        XCTAssertTrue(SecretLikeDetector.containsSecretLikeValue("password=hunter-two"))
        XCTAssertTrue(SecretLikeDetector.containsSecretLikeValue(syntheticKey))
        XCTAssertTrue(SecretLikeDetector.containsSecretLikeValue("4111 1111 1111 1111"))
        XCTAssertFalse(SecretLikeDetector.containsSecretLikeValue("Please reset my password tomorrow."))
    }

    func testFR017AppOverrideWinsOverCategoryDefault() async throws {
        let store = PersonalizationStore(
            url: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        var snapshot = await store.load()
        snapshot.styles = [
            StyleProfile(
                id: UUID(), category: .email, tone: "Formal", punctuation: "Standard",
                customInstructions: "category"),
            StyleProfile(
                id: UUID(), category: .email, bundleID: "com.apple.mail", tone: "Warm",
                punctuation: "Light", customInstructions: "app"),
        ]
        try await store.update(snapshot)
        let base = CapturingCleaner()
        let cleanup = PersonalizedCleanup(base: base, store: store)

        _ = try await cleanup.clean(
            CleanupRequest(
                sessionID: SessionID(), mode: .balanced, transcript: "hello", language: "en",
                appCategory: .email, bundleID: "com.apple.mail", beforeCursor: "", afterCursor: "",
                style: .neutral))

        let style = await base.lastStyle
        XCTAssertEqual(style?.tone, "Warm")
        XCTAssertEqual(style?.customRules, ["Light", "app"])
    }
}

private actor CapturingCleaner: CleaningUp {
    private(set) var lastStyle: CleanupStyle?
    func clean(_ request: CleanupRequest) async throws -> CleanupResult {
        lastStyle = request.style
        return CleanupResult(text: request.transcript, usedFallback: false, promptVersion: "fake")
    }
}
