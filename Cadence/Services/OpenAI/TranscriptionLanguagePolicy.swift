import Foundation
import NaturalLanguage

enum TranscriptionLanguagePolicy {
    static func normalizedIfAccepted(_ text: String, requestedLanguage: String) -> String? {
        let trimmed = text.trimmed
        guard !trimmed.isEmpty else { return "" }

        if requestedLanguage != "auto" {
            if requestedLanguage == "hi" {
                guard !TranscriptScriptPolicy.containsArabic(trimmed) else { return nil }
            } else {
                guard !containsNonLatinLetter(trimmed) else { return nil }
            }
        }

        let normalized = TranscriptScriptPolicy.latinized(trimmed)
        guard requestedLanguage != "auto", requestedLanguage != "hi",
            wordCount(normalized) >= 5,
            let expected = expectedLanguage(for: requestedLanguage),
            let detected = confidentLanguage(of: normalized)
        else { return normalized }
        return detected == expected ? normalized : nil
    }

    static func acceptsPartial(_ text: String, requestedLanguage: String) -> Bool {
        guard requestedLanguage != "auto" else { return true }
        if requestedLanguage == "hi" {
            return !TranscriptScriptPolicy.containsArabic(text)
        }
        return !containsNonLatinLetter(text)
    }

    private static func expectedLanguage(for code: String) -> NLLanguage? {
        switch code {
        case "en": .english
        case "es": .spanish
        case "fr": .french
        case "de": .german
        default: nil
        }
    }

    private static func confidentLanguage(of text: String) -> NLLanguage? {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        guard let hypothesis = recognizer.languageHypotheses(withMaximum: 1).first,
            hypothesis.value >= 0.8
        else { return nil }
        return hypothesis.key
    }

    private static func containsNonLatinLetter(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            CharacterSet.letters.contains(scalar) && !isLatin(scalar.value)
        }
    }

    private static func isLatin(_ value: UInt32) -> Bool {
        (0x0041...0x007A).contains(value)
            || (0x00C0...0x024F).contains(value)
            || (0x1E00...0x1EFF).contains(value)
            || (0x2C60...0x2C7F).contains(value)
            || (0xA720...0xA7FF).contains(value)
            || (0xAB30...0xAB6F).contains(value)
    }

    private static func wordCount(_ text: String) -> Int {
        text.split { !$0.isLetter && !$0.isNumber }.count
    }
}
