import Foundation

extension AppModel {
    func prepareDefaultTransform() {
        guard let preset = personalization.transforms.first(where: \.isEnabled) else {
            transformMessage = "Enable a transform first."
            return
        }
        prepareTransform(preset)
    }

    func prepareTransform(_ preset: TransformPreset) {
        guard !isTransforming else { return }
        isTransforming = true
        transformMessage = "Transforming selected text"
        Task {
            let focus = await contextReader.snapshot()
            guard preset.allows(bundleID: focus.bundleID) else {
                transformMessage = "This transform is not allowed in the focused application."
                isTransforming = false
                return
            }
            do {
                transformProposal = try await commandMode.prepare(
                    preset: preset, language: selectedLanguage)
                transformMessage = "Review the change before accepting."
            } catch let error as CadenceError {
                transformMessage =
                    "\(error.code): Use an editable, non-secure field with at most 10,000 selected characters."
            } catch {
                transformMessage = "Transform failed. The selected text was not changed."
            }
            isTransforming = false
        }
    }

    func acceptTransform() {
        guard let proposal = transformProposal else { return }
        Task {
            let result = await commandMode.accept(proposal)
            if result.confirmed {
                transformMessage = "Transform inserted. Revert uses the destination app's Undo."
                transformProposal = nil
            } else {
                transformMessage =
                    "Focus changed or insertion was unconfirmed. The original text was not replaced."
            }
        }
    }

    func dismissTransform() {
        transformProposal = nil
        transformMessage = "Transform cancelled. The original text was not changed."
    }

    func revertLastTransform() {
        SystemUndoService.undo()
        transformMessage = "Sent Undo to the focused app."
    }
}
