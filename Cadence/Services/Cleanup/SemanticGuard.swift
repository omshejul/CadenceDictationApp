import Foundation
import NaturalLanguage

struct ProtectedText: Equatable, Sendable {
    let text: String
    let replacements: [String: String]
}

enum SemanticGuard {
    private static let patterns = [
        #"https?://[^\s]+"#,
        #"[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}"#,
        #"\b\d{4}[-/]\d{1,2}[-/]\d{1,2}\b"#,
        #"(?<![\p{L}\p{N}_])(?:[$€£₹]\s*)?\d(?:[\d,]*\d)?(?:\.\d+)?%?(?![\p{L}\p{N}_])"#,
        #"\b\d{1,2}:\d{2}(?:\s*[AP]M)?\b"#,
        #"[`\"“][^`\"”]+[`\"”]"#,
        #"\b[A-Za-z_][A-Za-z0-9_]*\.(?:swift|js|ts|py|md|json|yml|yaml)\b"#,
    ]

    static func protect(_ input: String) -> ProtectedText {
        var matches: [NSRange] = []
        for pattern in patterns {
            guard let expression = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
            else {
                continue
            }
            let range = NSRange(input.startIndex..., in: input)
            for match in expression.matches(in: input, range: range) {
                matches.append(match.range)
            }
        }

        let nonoverlapping =
            matches
            .sorted {
                $0.length == $1.length ? $0.location < $1.location : $0.length > $1.length
            }
            .reduce(into: [NSRange]()) { accepted, candidate in
                guard !accepted.contains(where: { NSIntersectionRange($0, candidate).length > 0 })
                else { return }
                accepted.append(candidate)
            }
            .sorted { $0.location > $1.location }

        var protected = input
        var replacements: [String: String] = [:]
        var tokenPrefix = "⟦CADENCE"
        while input.contains(tokenPrefix) { tokenPrefix.append("_") }
        for (index, match) in nonoverlapping.enumerated() {
            guard let swiftRange = Range(match, in: input) else { continue }
            let token = "\(tokenPrefix)_\(index)⟧"
            replacements[token] = String(input[swiftRange])
            protected.replaceSubrange(swiftRange, with: token)
        }
        return ProtectedText(text: protected, replacements: replacements)
    }

    static func validateAndRestore(
        candidate: String,
        original: String,
        protected: ProtectedText,
        mode: CleanupMode
    ) -> String? {
        guard !original.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            !candidate.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            !candidate.contains("```")
        else { return nil }
        let lowered = candidate.lowercased()
        if lowered.hasPrefix("here is") || lowered.hasPrefix("here's") || lowered.hasPrefix("sure,") {
            return nil
        }
        var restored = candidate
        for (token, value) in protected.replacements {
            guard restored.components(separatedBy: token).count - 1 == 1 else { return nil }
            restored = restored.replacingOccurrences(of: token, with: value)
        }
        if mode == .balanced {
            let ratio = Double(restored.count) / Double(max(1, original.count))
            guard (0.45...2.0).contains(ratio) else { return nil }
        }
        let negations = ["not", "never", "no", "isn't", "wasn't", "don't", "didn't", "can't", "won't"]
        let originalNegations = Set(negations.filter { containsWord($0, in: original) })
        let restoredNegations = Set(negations.filter { containsWord($0, in: restored) })
        guard originalNegations == restoredNegations else { return nil }
        guard preservesLanguage(from: original, to: restored) else { return nil }
        return boundaryFormat(restored)
    }

    static func localFallback(_ input: String) -> String {
        let normalized =
            input
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = normalized.first else { return "" }
        var output = first.uppercased() + normalized.dropFirst()
        if let last = output.last, !".!?…".contains(last) { output.append(".") }
        return output
    }

    private static func containsWord(_ word: String, in text: String) -> Bool {
        text.range(
            of: #"(?i)(?<![\p{L}\p{N}_])"# + NSRegularExpression.escapedPattern(for: word)
                + #"(?![\p{L}\p{N}_])"#, options: .regularExpression) != nil
    }

    private static func preservesLanguage(from original: String, to candidate: String) -> Bool {
        guard wordCount(original) >= 5, wordCount(candidate) >= 5,
            let source = confidentLanguage(of: original),
            let output = confidentLanguage(of: candidate)
        else { return true }
        return source == output
    }

    private static func confidentLanguage(of text: String) -> NLLanguage? {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        guard let hypothesis = recognizer.languageHypotheses(withMaximum: 1).first,
            hypothesis.value >= 0.8
        else { return nil }
        return hypothesis.key
    }

    private static func wordCount(_ text: String) -> Int {
        text.split { !$0.isLetter && !$0.isNumber }.count
    }

    private static func boundaryFormat(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
