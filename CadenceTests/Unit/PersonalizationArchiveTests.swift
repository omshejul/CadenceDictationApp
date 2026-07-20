import XCTest

@testable import Cadence

final class PersonalizationArchiveTests: XCTestCase {
    func testFR012ArchiveRoundTripsDictionaryAndSnippets() throws {
        let snapshot = PersonalizationSnapshot(
            dictionary: [
                DictionaryEntry(id: UUID(), spokenForm: "open ai", output: "OpenAI", isEnabled: true)
            ],
            snippets: [Snippet(id: UUID(), trigger: "sign off", expansion: "Regards", isEnabled: true)]
        )

        let archive = try PersonalizationArchiveService.decode(
            PersonalizationArchiveService.encode(snapshot))

        XCTAssertEqual(archive.schemaVersion, 1)
        XCTAssertEqual(archive.dictionary, snapshot.dictionary)
        XCTAssertEqual(archive.snippets, snapshot.snippets)
    }

    func testFR011AndFR012ImportSkipsCaseInsensitiveAndCrossTypeCollisions() {
        let existing = PersonalizationSnapshot(
            dictionary: [
                DictionaryEntry(id: UUID(), spokenForm: "Open AI", output: "OpenAI", isEnabled: true)
            ]
        )
        let archive = PersonalizationArchive(
            schemaVersion: 1,
            dictionary: [
                DictionaryEntry(id: UUID(), spokenForm: " open ai ", output: "duplicate", isEnabled: true),
                DictionaryEntry(id: UUID(), spokenForm: "Kubernetes", output: "Kubernetes", isEnabled: true),
                DictionaryEntry(id: UUID(), spokenForm: "kubernetes", output: "duplicate", isEnabled: true),
            ],
            snippets: [
                Snippet(id: UUID(), trigger: "KUBERNETES", expansion: "collision", isEnabled: true),
                Snippet(id: UUID(), trigger: "sign off", expansion: "Regards", isEnabled: true),
            ]
        )

        let merged = PersonalizationArchiveService.merging(archive, into: existing)

        XCTAssertEqual(merged.dictionary.map(\.spokenForm), ["Open AI", "Kubernetes"])
        XCTAssertEqual(merged.snippets.map(\.trigger), ["sign off"])
    }

    func testFR012ImportRejectsUnsupportedSchemaAndOversizedSnippet() throws {
        let unsupported = PersonalizationArchive(schemaVersion: 2, dictionary: [], snippets: [])
        XCTAssertThrowsError(try PersonalizationArchiveService.decode(JSONEncoder().encode(unsupported)))

        let oversized = PersonalizationArchive(
            schemaVersion: 1,
            dictionary: [],
            snippets: [
                Snippet(
                    id: UUID(), trigger: "large", expansion: String(repeating: "x", count: 4_001),
                    isEnabled: true)
            ]
        )
        XCTAssertThrowsError(try PersonalizationArchiveService.decode(JSONEncoder().encode(oversized)))
    }

    func testFR012LegacySnippetDecodesWithNoSecretCategoryApprovals() throws {
        let id = UUID()
        let data = Data(
            #"{"id":"\#(id.uuidString)","trigger":"token","expansion":"secret=value123","isEnabled":true}"#
                .utf8)
        let snippet = try JSONDecoder().decode(Snippet.self, from: data)

        XCTAssertEqual(snippet.id, id)
        XCTAssertTrue(snippet.approvedSecretCategories.isEmpty)
    }

    func testPersonalizationSnapshotDecodesLegacyFileWithoutCorrectionObservations() throws {
        let snapshot = try JSONDecoder().decode(
            PersonalizationSnapshot.self,
            from: Data(#"{"dictionary":[],"snippets":[],"styles":[],"transforms":[],"scratchpads":[]}"#.utf8)
        )

        XCTAssertTrue(snapshot.correctionObservations.isEmpty)
    }
}
