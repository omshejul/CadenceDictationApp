import Foundation

enum TranscriptScriptPolicy {
    static func latinized(_ text: String) -> String {
        guard containsDevanagari(text) || containsArabic(text) else { return text }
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

    static func containsArabic(_ text: String) -> Bool {
        text.unicodeScalars.contains {
            (0x0600...0x06FF).contains($0.value)
                || (0x0750...0x077F).contains($0.value)
                || (0x08A0...0x08FF).contains($0.value)
                || (0xFB50...0xFDFF).contains($0.value)
                || (0xFE70...0xFEFF).contains($0.value)
        }
    }
}
