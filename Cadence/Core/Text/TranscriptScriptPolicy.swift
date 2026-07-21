import Foundation

enum TranscriptScriptPolicy {
    static func latinized(_ text: String) -> String {
        guard containsDevanagari(text) else { return text }
        return
            text
            .applyingTransform(.toLatin, reverse: false)?
            .applyingTransform(.stripDiacritics, reverse: false) ?? text
    }

    static func containsDevanagari(_ text: String) -> Bool {
        text.unicodeScalars.contains {
            (0x0900...0x097F).contains($0.value) || (0xA8E0...0xA8FF).contains($0.value)
        }
    }
}
