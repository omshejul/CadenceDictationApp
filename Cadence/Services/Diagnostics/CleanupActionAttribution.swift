import Foundation

enum CleanupActionCategory: String, CaseIterable, Sendable {
    case fillerRemoval
    case repetitionRemoval
    case formatting
    case dictionary
    case snippets

    var title: String {
        switch self {
        case .fillerRemoval: "Filler removal"
        case .repetitionRemoval: "Repetition removal"
        case .formatting: "Formatting"
        case .dictionary: "Dictionary"
        case .snippets: "Snippets"
        }
    }
}

enum CleanupActionAttribution {
    private static let fillerPhrases = [
        ["you", "know"], ["i", "mean"], ["kind", "of"], ["sort", "of"],
        ["um"], ["uh"], ["erm"], ["hmm"],
    ]

    static func counts(
        sessions: [DictationSession],
        personalization: PersonalizationSnapshot
    ) -> [CleanupActionCategory: Int] {
        var result = Dictionary(uniqueKeysWithValues: CleanupActionCategory.allCases.map { ($0, 0) })
        let dictionary = personalization.dictionary.filter(\.isEnabled)
        let snippets = personalization.snippets.filter(\.isEnabled)

        for session in sessions {
            guard let raw = session.rawText, let final = session.finalText else { continue }
            let rawTokens = tokens(raw)
            let finalTokens = tokens(final)

            result[.fillerRemoval, default: 0] += fillerPhrases.reduce(0) { count, phrase in
                count
                    + max(
                        occurrences(of: phrase, in: rawTokens) - occurrences(of: phrase, in: finalTokens), 0)
            }
            result[.repetitionRemoval, default: 0] += max(
                adjacentRepetitions(in: rawTokens) - adjacentRepetitions(in: finalTokens), 0)
            if formattingChanged(from: raw, to: final, rawTokens: rawTokens, finalTokens: finalTokens) {
                result[.formatting, default: 0] += 1
            }
            for entry in dictionary {
                result[.dictionary, default: 0] += replacementCount(
                    source: entry.spokenForm,
                    output: entry.output,
                    rawTokens: rawTokens,
                    finalTokens: finalTokens)
            }
            for snippet in snippets {
                result[.snippets, default: 0] += replacementCount(
                    source: snippet.trigger,
                    output: snippet.expansion,
                    rawTokens: rawTokens,
                    finalTokens: finalTokens)
            }
        }
        return result
    }

    private static func replacementCount(
        source: String,
        output: String,
        rawTokens: [String],
        finalTokens: [String]
    ) -> Int {
        let sourceTokens = tokens(source)
        let outputTokens = tokens(output)
        guard !sourceTokens.isEmpty, !outputTokens.isEmpty else { return 0 }
        let removedSources = max(
            occurrences(of: sourceTokens, in: rawTokens) - occurrences(of: sourceTokens, in: finalTokens), 0)
        let addedOutputs = max(
            occurrences(of: outputTokens, in: finalTokens) - occurrences(of: outputTokens, in: rawTokens), 0)
        return min(removedSources, addedOutputs)
    }

    private static func adjacentRepetitions(in values: [String]) -> Int {
        zip(values, values.dropFirst()).reduce(0) { $0 + ($1.0 == $1.1 ? 1 : 0) }
    }

    private static func formattingChanged(
        from raw: String,
        to final: String,
        rawTokens: [String],
        finalTokens: [String]
    ) -> Bool {
        guard raw != final else { return false }
        if rawTokens == finalTokens { return true }
        let formattingCharacters = CharacterSet.punctuationCharacters
            .union(.newlines)
        return raw.unicodeScalars.filter(formattingCharacters.contains)
            != final.unicodeScalars.filter(formattingCharacters.contains)
    }

    private static func tokens(_ value: String) -> [String] {
        value.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    private static func occurrences(of phrase: [String], in values: [String]) -> Int {
        guard !phrase.isEmpty, values.count >= phrase.count else { return 0 }
        return (0...(values.count - phrase.count)).reduce(0) { count, index in
            count + (Array(values[index..<(index + phrase.count)]) == phrase ? 1 : 0)
        }
    }
}
