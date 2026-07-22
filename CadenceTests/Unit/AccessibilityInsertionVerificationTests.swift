import XCTest

@testable import Cadence

final class AccessibilityInsertionVerificationTests: XCTestCase {
    func testInsertsAtCollapsedRange() {
        XCTAssertEqual(
            AccessibilityInsertionVerification.expectedValue(
                beforeValue: "hello world", insertionRange: TextRange(location: 5, length: 0),
                insertedText: ", beautiful"),
            "hello, beautiful world")
    }

    func testReplacesSelectedRange() {
        XCTAssertEqual(
            AccessibilityInsertionVerification.expectedValue(
                beforeValue: "hello world", insertionRange: TextRange(location: 6, length: 5),
                insertedText: "Cadence"),
            "hello Cadence")
    }

    func testUsesAccessibilityUTF16Offsets() {
        XCTAssertEqual(
            AccessibilityInsertionVerification.expectedValue(
                beforeValue: "A😀B", insertionRange: TextRange(location: 3, length: 0),
                insertedText: "!"),
            "A😀!B")
    }

    func testRejectsInvalidRange() {
        XCTAssertNil(
            AccessibilityInsertionVerification.expectedValue(
                beforeValue: "short", insertionRange: TextRange(location: 6, length: 0),
                insertedText: "!"))
    }

    func testContextUsesAccessibilityUTF16OffsetsWithUnicodeScalarLimits() {
        let context = AccessibilityTextContext.surroundingText(
            in: "A😀BC", selection: TextRange(location: 3, length: 1),
            beforeLimit: 1, afterLimit: 1)

        XCTAssertEqual(
            context,
            AccessibilityTextContext.SurroundingText(before: "😀", after: "C"))
    }

    func testContextRejectsARangeInsideASurrogatePair() {
        XCTAssertNil(
            AccessibilityTextContext.surroundingText(
                in: "A😀B", selection: TextRange(location: 2, length: 0)))
    }

    func testPasteConfirmationRequiresAnObservedValueChangeContainingTheText() {
        XCTAssertTrue(
            AccessibilityInsertionVerification.pasteWasObserved(
                beforeValue: "Do anything", afterValue: "hello cadence",
                pastedText: "hello cadence"))
        XCTAssertFalse(
            AccessibilityInsertionVerification.pasteWasObserved(
                beforeValue: nil, afterValue: nil, pastedText: "hello cadence"))
        XCTAssertFalse(
            AccessibilityInsertionVerification.pasteWasObserved(
                beforeValue: "Do anything", afterValue: "Do anything",
                pastedText: "hello cadence"))
        XCTAssertFalse(
            AccessibilityInsertionVerification.pasteWasObserved(
                beforeValue: "Do anything", afterValue: "different text",
                pastedText: "hello cadence"))
    }

    func testPasteUsesACompleteCommandVKeyboardChord() {
        XCTAssertEqual(
            PasteKeyboardChord.steps,
            [
                KeyboardChordStep(keyCode: 55, isKeyDown: true, flags: .maskCommand),
                KeyboardChordStep(keyCode: 9, isKeyDown: true, flags: .maskCommand),
                KeyboardChordStep(keyCode: 9, isKeyDown: false, flags: .maskCommand),
                KeyboardChordStep(keyCode: 55, isKeyDown: false, flags: []),
            ])
    }

    func testRestoresOriginalFocusWhenCadenceTemporarilyOwnsFocus() async {
        let target = focus(processID: 42, bundleID: "com.openai.codex", element: "editor")
        let cadence = focus(processID: 7, bundleID: "com.omshejul.cadence", element: "capsule")
        let context = SequencedInsertionContext([cadence, target])
        let recorder = InsertionFocusRecorder()
        let inserter = AccessibilityTextInserter(
            contextReader: context,
            forcesPasteFallback: true,
            ownProcessID: 7,
            accessibilityTrusted: { true },
            applicationActivator: { processID in
                await recorder.recordActivation(processID)
                return true
            },
            pasteOverride: { text, processID in
                await recorder.recordPaste(text: text, processID: processID)
                return true
            })

        let result = await inserter.insert(
            InsertionRequest(
                insertionID: UUID(), sessionID: SessionID(), text: "restored text",
                originalFocus: target, allowsSelectionReplacement: false))

        XCTAssertEqual(
            result,
            InsertionResult(confirmed: true, strategy: .paste, recoveryReason: nil))
        let recorded = await recorder.values()
        XCTAssertEqual(recorded.activations, [42])
        XCTAssertEqual(recorded.pastes, ["restored text|42"])
    }

    func testDoesNotStealFocusBackFromAnotherExternalApplication() async {
        let target = focus(processID: 42, bundleID: "com.openai.codex", element: "editor")
        let other = focus(processID: 99, bundleID: "com.apple.TextEdit", element: "document")
        let context = SequencedInsertionContext([other])
        let recorder = InsertionFocusRecorder()
        let inserter = AccessibilityTextInserter(
            contextReader: context,
            forcesPasteFallback: true,
            ownProcessID: 7,
            accessibilityTrusted: { true },
            applicationActivator: { processID in
                await recorder.recordActivation(processID)
                return true
            },
            pasteOverride: { _, _ in true })

        let result = await inserter.insert(
            InsertionRequest(
                insertionID: UUID(), sessionID: SessionID(), text: "do not paste",
                originalFocus: target, allowsSelectionReplacement: false))

        XCTAssertEqual(result.recoveryReason, .focusChanged)
        let recorded = await recorder.values()
        XCTAssertTrue(recorded.activations.isEmpty)
        XCTAssertTrue(recorded.pastes.isEmpty)
    }

    func testUsesProcessFallbackWhenTheInitialFocusedElementWasUnavailable() async {
        let initial = FocusSnapshot(
            processID: 42, bundleID: "com.openai.codex", elementIdentifier: nil,
            selection: nil, beforeCursor: "", afterCursor: "", isSecure: false,
            category: .aiPrompting)
        let restored = focus(processID: 42, bundleID: "com.openai.codex", element: "editor")
        let context = SequencedInsertionContext([restored])
        let recorder = InsertionFocusRecorder()
        let inserter = AccessibilityTextInserter(
            contextReader: context,
            forcesPasteFallback: true,
            ownProcessID: 7,
            accessibilityTrusted: { true },
            applicationActivator: { _ in false },
            pasteOverride: { text, processID in
                await recorder.recordPaste(text: text, processID: processID)
                return true
            })

        let result = await inserter.insert(
            InsertionRequest(
                insertionID: UUID(), sessionID: SessionID(), text: "fallback text",
                originalFocus: initial, allowsSelectionReplacement: false))

        XCTAssertTrue(result.confirmed)
        XCTAssertEqual(result.strategy, .paste)
        let recorded = await recorder.values()
        XCTAssertEqual(recorded.pastes, ["fallback text|42"])
    }

    func testMissingAccessibilityFailsBeforeAttemptingPaste() async {
        let target = focus(processID: 42, bundleID: "com.openai.codex", element: "editor")
        let recorder = InsertionFocusRecorder()
        let inserter = AccessibilityTextInserter(
            contextReader: SequencedInsertionContext([target]),
            forcesPasteFallback: true,
            ownProcessID: 7,
            accessibilityTrusted: { false },
            pasteOverride: { text, processID in
                await recorder.recordPaste(text: text, processID: processID)
                return true
            })

        let result = await inserter.insert(
            InsertionRequest(
                insertionID: UUID(), sessionID: SessionID(), text: "safe text",
                originalFocus: target, allowsSelectionReplacement: false))

        XCTAssertFalse(result.confirmed)
        XCTAssertEqual(result.recoveryReason, .accessibilityDenied)
        let recorded = await recorder.values()
        XCTAssertTrue(recorded.pastes.isEmpty)
    }

    private func focus(
        processID: Int32, bundleID: String, element: String
    ) -> FocusSnapshot {
        FocusSnapshot(
            processID: processID, bundleID: bundleID, elementIdentifier: element,
            selection: TextRange(location: 0, length: 0), beforeCursor: "", afterCursor: "",
            isSecure: false, category: .other)
    }
}

private actor SequencedInsertionContext: ContextReading {
    private let snapshots: [FocusSnapshot]
    private var index = 0

    init(_ snapshots: [FocusSnapshot]) { self.snapshots = snapshots }

    func snapshot() -> FocusSnapshot {
        guard !snapshots.isEmpty else { return .unavailable }
        let value = snapshots[min(index, snapshots.count - 1)]
        index += 1
        return value
    }
}

private actor InsertionFocusRecorder {
    private var activations: [Int32] = []
    private var pastes: [String] = []

    func recordActivation(_ processID: Int32) { activations.append(processID) }

    func recordPaste(text: String, processID: Int32?) {
        pastes.append("\(text)|\(processID.map(String.init) ?? "nil")")
    }

    func values() -> (activations: [Int32], pastes: [String]) {
        (activations, pastes)
    }
}
