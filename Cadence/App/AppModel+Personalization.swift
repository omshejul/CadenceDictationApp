import Foundation

extension AppModel {
    var dictionarySuggestions: [DictionarySuggestion] {
        DictionarySuggestionEngine.suggestions(
            observations: personalization.correctionObservations,
            existingDictionary: personalization.dictionary)
    }

    func savePersonalization(_ update: (inout PersonalizationSnapshot) -> Void) {
        var value = personalization
        update(&value)
        personalization = value
        Task {
            do {
                try await personalizationStore.update(value)
                configureShortcutMonitor()
                statusMessage = "Saved"
            } catch {
                personalization = await personalizationStore.load()
                statusMessage = "Could not save because an entry conflicts."
            }
        }
    }

    func recordCorrection(spokenForm: String, desiredOutput: String) {
        let spoken = spokenForm.trimmed
        let output = desiredOutput.trimmed
        guard !spoken.isEmpty, !output.isEmpty, spoken != output else {
            statusMessage = "A correction needs different spoken and desired text."
            return
        }
        savePersonalization { snapshot in
            snapshot.correctionObservations.append(
                CorrectionObservation(
                    id: UUID(), spokenForm: spoken, desiredOutput: output, createdAt: Date()))
            if snapshot.correctionObservations.count > 2_000 {
                snapshot.correctionObservations.removeFirst(snapshot.correctionObservations.count - 2_000)
            }
        }
        statusMessage = "Correction recorded locally. Repeated corrections become suggestions."
    }

    func acceptDictionarySuggestion(_ suggestion: DictionarySuggestion) {
        savePersonalization { snapshot in
            snapshot.dictionary.append(
                DictionaryEntry(
                    id: UUID(), spokenForm: suggestion.spokenForm,
                    output: suggestion.desiredOutput, isEnabled: true))
            snapshot.correctionObservations.removeAll {
                DictionarySuggestionEngine.matches($0, suggestion)
            }
        }
    }

    func dismissDictionarySuggestion(_ suggestion: DictionarySuggestion) {
        savePersonalization { snapshot in
            snapshot.correctionObservations.removeAll {
                DictionarySuggestionEngine.matches($0, suggestion)
            }
        }
    }
}
