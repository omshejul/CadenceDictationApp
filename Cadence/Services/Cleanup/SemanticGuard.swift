import Foundation

struct ProtectedText: Equatable, Sendable {
    let text: String
    let replacements: [String: String]
}

enum SemanticGuard {
    private static let patterns = [
        #"https?://[^\s]+"#,
        #"[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}"#,
        #"\b(?:[$€£₹]\s*)?\d[\d,.]*(?:%|\b)"#,
        #"\b\d{1,2}:\d{2}(?:\s*[AP]M)?\b"#,
        #"[`\"“][^`\"”]+[`\"”]"#,
        #"\b[A-Za-z_][A-Za-z0-9_]*\.(?:swift|js|ts|py|md|json|yml|yaml)\b"#,
    ]

    static func protect(_ input: String) -> ProtectedText {
        var matches: [(Range<String.Index>, String)] = []
        for pattern in patterns {
            guard let expression = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
            else {
                continue
            }
            let range = NSRange(input.startIndex..., in: input)
            for match in expression.matches(in: input, range: range) {
                guard let swiftRange = Range(match.range, in: input) else { continue }
                matches.append((swiftRange, String(input[swiftRange])))
            }
        }
        matches.sort { $0.0.lowerBound > $1.0.lowerBound }
        var protected = input
        var replacements: [String: String] = [:]
        for (index, match) in matches.enumerated() where !replacements.values.contains(match.1) {
            let token = "⟦C\(index)⟧"
            replacements[token] = match.1
            protected.replaceSubrange(match.0, with: token)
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

    private static func boundaryFormat(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
