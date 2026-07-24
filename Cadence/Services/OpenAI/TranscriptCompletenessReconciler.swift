import Foundation

enum TranscriptCompletenessReconciler {
    static func reconcile(authoritative: String, preview: String) -> String {
        let authoritative = authoritative.trimmed
        let preview = preview.trimmed
        guard !preview.isEmpty else { return authoritative }
        guard !authoritative.isEmpty else { return preview }

        let authoritativeTokens = tokens(in: authoritative)
        let previewTokens = tokens(in: preview)
        guard previewTokens.count > authoritativeTokens.count else { return authoritative }

        if previewTokens.starts(with: authoritativeTokens) {
            return preview
        }

        guard authoritativeTokens.count >= 3 else { return authoritative }
        let previewPrefix = Array(previewTokens.prefix(authoritativeTokens.count))
        let matches = zip(authoritativeTokens, previewPrefix).count { $0 == $1 }
        let coverage = Double(matches) / Double(authoritativeTokens.count)
        return coverage >= 0.8 ? preview : authoritative
    }

    private static func tokens(in text: String) -> [String] {
        text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }
}
