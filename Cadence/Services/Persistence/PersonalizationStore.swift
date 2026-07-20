import Foundation

struct PersonalizationSnapshot: Codable, Sendable {
    var dictionary: [DictionaryEntry] = []
    var snippets: [Snippet] = []
    var styles: [StyleProfile] = []

    init(
        dictionary: [DictionaryEntry] = [],
        snippets: [Snippet] = [],
        styles: [StyleProfile] = []
    ) {
        self.dictionary = dictionary
        self.snippets = snippets
        self.styles = styles
    }

    private enum CodingKeys: String, CodingKey {
        case dictionary, snippets, styles
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        dictionary = try container.decodeIfPresent([DictionaryEntry].self, forKey: .dictionary) ?? []
        snippets = try container.decodeIfPresent([Snippet].self, forKey: .snippets) ?? []
        styles = try container.decodeIfPresent([StyleProfile].self, forKey: .styles) ?? []
    }
}

actor PersonalizationStore {
    private let url: URL
    private var snapshot: PersonalizationSnapshot

    init(url: URL? = nil) {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Cadence", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        self.url = url ?? base.appendingPathComponent("personalization.json")
        snapshot =
            (try? Data(contentsOf: self.url)).flatMap {
                try? JSONDecoder().decode(PersonalizationSnapshot.self, from: $0)
            }
            ?? Self.defaults
    }

    func load() -> PersonalizationSnapshot { snapshot }

    func update(_ value: PersonalizationSnapshot) throws {
        try validate(value)
        snapshot = value
        let data = try JSONEncoder().encode(value)
        try data.write(to: url, options: .atomic)
    }

    private func validate(_ value: PersonalizationSnapshot) throws {
        let dictionaryForms = value.dictionary.map {
            $0.spokenForm.trimmingCharacters(in: .whitespaces).lowercased()
        }
        guard !dictionaryForms.contains(""), Set(dictionaryForms).count == dictionaryForms.count else {
            throw CadenceError.persistenceFailed(code: "DICTIONARY-DUPLICATE")
        }
        let triggers = value.snippets.map { $0.trigger.trimmingCharacters(in: .whitespaces).lowercased() }
        let appOverrides = value.styles.compactMap { $0.bundleID?.trimmed.lowercased() }
        guard !triggers.contains(""), Set(triggers).count == triggers.count,
            value.dictionary.count <= 10_000, value.snippets.count <= 10_000,
            Set(dictionaryForms).isDisjoint(with: Set(triggers)),
            !appOverrides.contains(""), Set(appOverrides).count == appOverrides.count,
            value.snippets.allSatisfy({ $0.expansion.count <= 4_000 })
        else { throw CadenceError.persistenceFailed(code: "PERSONALIZATION-CONFLICT") }
    }

    static let defaults = PersonalizationSnapshot(
        dictionary: [],
        snippets: [],
        styles: AppCategory.allCases.map {
            StyleProfile(
                id: UUID(), category: $0, tone: "Neutral", punctuation: "Standard", customInstructions: "")
        }
    )
}
