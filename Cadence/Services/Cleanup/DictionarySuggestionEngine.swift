import Foundation

enum DictionarySuggestionEngine {
    static let requiredObservationCount = 3

    static func suggestions(
        observations: [CorrectionObservation],
        existingDictionary: [DictionaryEntry]
    ) -> [DictionarySuggestion] {
        let existing = Set(existingDictionary.map { normalize($0.spokenForm) })
        let groups = Dictionary(grouping: observations) {
            Pair(spokenForm: normalize($0.spokenForm), desiredOutput: normalize($0.desiredOutput))
        }
        return groups.compactMap { pair, values in
            guard values.count >= requiredObservationCount, !existing.contains(pair.spokenForm),
                let newest = values.max(by: { $0.createdAt < $1.createdAt })
            else { return nil }
            return DictionarySuggestion(
                spokenForm: newest.spokenForm.trimmed,
                desiredOutput: newest.desiredOutput.trimmed,
                observationCount: values.count)
        }
        .sorted {
            if $0.observationCount != $1.observationCount {
                return $0.observationCount > $1.observationCount
            }
            return $0.spokenForm.localizedCaseInsensitiveCompare($1.spokenForm) == .orderedAscending
        }
    }

    static func matches(_ observation: CorrectionObservation, _ suggestion: DictionarySuggestion)
        -> Bool
    {
        normalize(observation.spokenForm) == normalize(suggestion.spokenForm)
            && normalize(observation.desiredOutput) == normalize(suggestion.desiredOutput)
    }

    private static func normalize(_ value: String) -> String {
        value.trimmed.lowercased()
    }

    private struct Pair: Hashable {
        let spokenForm: String
        let desiredOutput: String
    }
}
