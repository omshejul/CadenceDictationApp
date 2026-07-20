import AppKit
import Foundation

enum PersonalizationEngine {
    static func apply(
        _ text: String,
        snapshot: PersonalizationSnapshot,
        now: Date = Date(),
        clipboard: String = "",
        cursor: String = "",
        appCategory: AppCategory? = nil
    ) -> String {
        var output = text
        let snippets = snapshot.snippets.filter(\.isEnabled).sorted {
            $0.trigger.count == $1.trigger.count
                ? $0.trigger.localizedCaseInsensitiveCompare($1.trigger) == .orderedAscending
                : $0.trigger.count > $1.trigger.count
        }
        for snippet in snippets {
            if SecretLikeDetector.containsSecretLikeValue(snippet.expansion) {
                guard let appCategory, snippet.approvedSecretCategories.contains(appCategory) else {
                    continue
                }
            }
            var expansion = snippet.expansion
            let formatter = DateFormatter()
            formatter.locale = Locale.current
            formatter.dateStyle = .medium
            formatter.timeStyle = .none
            expansion = expansion.replacingOccurrences(of: "{date}", with: formatter.string(from: now))
            formatter.dateStyle = .none
            formatter.timeStyle = .short
            expansion = expansion.replacingOccurrences(of: "{time}", with: formatter.string(from: now))
            expansion = expansion.replacingOccurrences(of: "{clipboard}", with: clipboard)
            expansion = expansion.replacingOccurrences(of: "{cursor}", with: cursor)
            output = replaceWholePhrase(snippet.trigger, with: expansion, in: output)
        }
        for entry in snapshot.dictionary.filter(\.isEnabled) {
            output = replaceWholePhrase(entry.spokenForm, with: entry.output, in: output)
        }
        return output
    }

    private static func replaceWholePhrase(_ phrase: String, with replacement: String, in input: String)
        -> String
    {
        guard input.range(of: phrase, options: .caseInsensitive) != nil else { return input }
        let pattern =
            #"(?i)(?<![\p{L}\p{N}_])"# + NSRegularExpression.escapedPattern(for: phrase)
            + #"(?![\p{L}\p{N}_])"#
        guard let expression = try? NSRegularExpression(pattern: pattern) else { return input }
        return expression.stringByReplacingMatches(
            in: input,
            range: NSRange(input.startIndex..., in: input),
            withTemplate: NSRegularExpression.escapedTemplate(for: replacement)
        )
    }
}

actor PersonalizedCleanup: CleaningUp {
    private let base: any CleaningUp
    private let store: PersonalizationStore

    init(base: any CleaningUp, store: PersonalizationStore) {
        self.base = base
        self.store = store
    }

    func clean(_ request: CleanupRequest) async throws -> CleanupResult {
        let snapshot = await store.load()
        let profile =
            snapshot.styles.first {
                $0.bundleID != nil && $0.bundleID == request.bundleID
            } ?? snapshot.styles.first { $0.bundleID == nil && $0.category == request.appCategory }
        let styledRequest = CleanupRequest(
            sessionID: request.sessionID,
            mode: request.appCategory == .codeTerminal ? .literal : request.mode,
            transcript: request.transcript,
            language: request.language,
            appCategory: request.appCategory,
            bundleID: request.bundleID,
            beforeCursor: request.beforeCursor,
            afterCursor: request.afterCursor,
            style: profile.map {
                CleanupStyle(
                    tone: $0.tone,
                    customRules: [$0.punctuation, $0.customInstructions].filter { !$0.isEmpty }
                )
            } ?? request.style
        )
        let result = try await base.clean(styledRequest)
        let clipboard = await MainActor.run { NSPasteboard.general.string(forType: .string) ?? "" }
        return CleanupResult(
            text: PersonalizationEngine.apply(
                result.text,
                snapshot: snapshot,
                clipboard: clipboard,
                appCategory: request.appCategory
            ),
            usedFallback: result.usedFallback,
            promptVersion: result.promptVersion
        )
    }
}
