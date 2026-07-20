import XCTest

@testable import Cadence

final class CommandModeCoordinatorTests: XCTestCase {
    func testFR015SelectionRequiresProposalBeforeExplicitAccept() async throws {
        let focus = FocusSnapshot(
            processID: 42, bundleID: "com.apple.TextEdit", appName: "TextEdit",
            elementIdentifier: "editor", role: "AXTextArea", subrole: nil,
            selection: TextRange(location: 0, length: 11), beforeCursor: "", afterCursor: "",
            nearbyTextHash: nil, clipboardChangeCount: 0, isSecure: false, category: .longForm
        )
        let inserter = CommandInserter()
        let coordinator = CommandModeCoordinator(
            selectionReader: CommandSelection(snapshot: SelectionSnapshot(focus: focus, text: "hello world")),
            contextReader: CommandContext(focus: focus),
            transformer: CommandTransformer(result: "Hello, world."), inserter: inserter
        )
        let preset = TransformPreset(
            id: UUID(), name: "Polish", instruction: "Polish without changing meaning", isEnabled: true)
        let proposal = try await coordinator.prepare(preset: preset, language: "en")
        XCTAssertEqual(proposal.original, "hello world")
        XCTAssertEqual(proposal.transformed, "Hello, world.")
        let countBeforeAccept = await inserter.count
        XCTAssertEqual(countBeforeAccept, 0)

        let result = await coordinator.accept(proposal)
        XCTAssertTrue(result.confirmed)
        let request = await inserter.lastRequest
        let countAfterAccept = await inserter.count
        XCTAssertEqual(countAfterAccept, 1)
        XCTAssertTrue(request?.allowsSelectionReplacement == true)
        XCTAssertEqual(request?.originalFocus, focus)
    }

    func testFR015CursorGenerationInsertsWithoutSelectionReplacement() async throws {
        let focus = FocusSnapshot(
            processID: 42, bundleID: "com.apple.TextEdit", appName: "TextEdit",
            elementIdentifier: "editor", role: "AXTextArea", subrole: nil,
            selection: TextRange(location: 4, length: 0), beforeCursor: "Dear", afterCursor: "",
            nearbyTextHash: nil, clipboardChangeCount: 0, isSecure: false, category: .email
        )
        let transformer = CountingCommandTransformer()
        let inserter = CommandInserter()
        let coordinator = CommandModeCoordinator(
            selectionReader: CommandSelection(snapshot: nil), contextReader: CommandContext(focus: focus),
            transformer: transformer, inserter: inserter
        )
        let proposal = try await coordinator.prepare(
            preset: TransformPreset(
                id: UUID(), name: "Professional", instruction: "Write a greeting", isEnabled: true),
            language: "en"
        )
        XCTAssertEqual(proposal.original, "")
        let lastInput = await transformer.lastInput
        XCTAssertEqual(lastInput, "")
        _ = await coordinator.accept(proposal)
        let request = await inserter.lastRequest
        XCTAssertEqual(request?.allowsSelectionReplacement, false)
    }

    func testFR015RejectsOversizedSelectionWithoutCallingModel() async {
        let transformer = CountingCommandTransformer()
        let focus = FocusSnapshot(
            processID: 42, bundleID: "com.apple.TextEdit", appName: "TextEdit",
            elementIdentifier: "editor", role: "AXTextArea", subrole: nil,
            selection: TextRange(location: 0, length: 10_001), beforeCursor: "", afterCursor: "",
            nearbyTextHash: nil, clipboardChangeCount: 0, isSecure: false, category: .longForm
        )
        let coordinator = CommandModeCoordinator(
            selectionReader: CommandSelection(snapshot: nil), contextReader: CommandContext(focus: focus),
            transformer: transformer,
            inserter: CommandInserter()
        )
        do {
            _ = try await coordinator.prepare(
                preset: TransformPreset(id: UUID(), name: "Concise", instruction: "Shorten", isEnabled: true),
                language: "en"
            )
            XCTFail("Expected missing-selection failure")
        } catch {}
        let transformCount = await transformer.count
        XCTAssertEqual(transformCount, 0)
    }
}

private actor CommandSelection: SelectionReading {
    let snapshot: SelectionSnapshot?
    init(snapshot: SelectionSnapshot?) { self.snapshot = snapshot }
    func selectedText(maximumLength: Int) async -> SelectionSnapshot? {
        guard let snapshot, snapshot.text.count <= maximumLength else { return nil }
        return snapshot
    }
}

private actor CommandTransformer: TextTransforming {
    let result: String
    init(result: String) { self.result = result }
    func transform(_ request: TransformRequest) async throws -> TransformResult {
        _ = request
        return TransformResult(text: result, model: "fake")
    }
}

private actor CountingCommandTransformer: TextTransforming {
    private(set) var count = 0
    private(set) var lastInput: String?
    func transform(_ request: TransformRequest) async throws -> TransformResult {
        count += 1
        lastInput = request.input
        return TransformResult(text: "Generated", model: "fake")
    }
}

private actor CommandContext: ContextReading {
    let focus: FocusSnapshot
    init(focus: FocusSnapshot) { self.focus = focus }
    func snapshot() async -> FocusSnapshot { focus }
}

private actor CommandInserter: TextInserting {
    private(set) var count = 0
    private(set) var lastRequest: InsertionRequest?
    func insert(_ request: InsertionRequest) async -> InsertionResult {
        count += 1
        lastRequest = request
        return InsertionResult(confirmed: true, strategy: .accessibility, recoveryReason: nil)
    }
}
