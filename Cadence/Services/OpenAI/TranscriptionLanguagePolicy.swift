import Foundation

enum TranscriptionLanguagePolicy {
    static func normalize(_ text: String) -> String {
        let trimmed = text.trimmed
        guard !trimmed.isEmpty else { return "" }
        return TranscriptScriptPolicy.latinized(trimmed)
    }
}
