import Foundation

actor CommandModeCoordinator {
    private let selectionReader: any SelectionReading
    private let contextReader: any ContextReading
    private let transformer: any TextTransforming
    private let inserter: any TextInserting

    init(
        selectionReader: any SelectionReading,
        contextReader: any ContextReading,
        transformer: any TextTransforming,
        inserter: any TextInserting
    ) {
        self.selectionReader = selectionReader
        self.contextReader = contextReader
        self.transformer = transformer
        self.inserter = inserter
    }

    func prepare(preset: TransformPreset, language: String) async throws -> TransformProposal {
        let selection = await selectionReader.selectedText(maximumLength: 10_000)
        let focus: FocusSnapshot
        if let selection {
            focus = selection.focus
        } else {
            focus = await contextReader.snapshot()
        }
        if selection == nil, (focus.selection?.length ?? 0) > 0 {
            throw CadenceError.cleanupFailed(code: "SELECTION-TOO-LARGE")
        }
        guard !focus.isSecure, focus.processID != nil else {
            throw CadenceError.cleanupFailed(code: "NO-EDITABLE-TARGET")
        }
        let input = selection?.text ?? ""
        let id = UUID()
        let result = try await transformer.transform(
            TransformRequest(
                id: id, name: preset.name, instruction: preset.instruction,
                input: input, language: language
            )
        )
        return TransformProposal(
            id: id, sessionID: SessionID(), name: preset.name, instruction: preset.instruction,
            original: input, transformed: result.text, focus: focus
        )
    }

    func accept(_ proposal: TransformProposal) async -> InsertionResult {
        await inserter.insert(
            InsertionRequest(
                insertionID: proposal.id, sessionID: proposal.sessionID, text: proposal.transformed,
                originalFocus: proposal.focus, allowsSelectionReplacement: !proposal.original.isEmpty
            )
        )
    }
}
