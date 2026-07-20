import Foundation

struct DictionaryEntry: Identifiable, Equatable, Codable, Sendable {
    let id: UUID
    var spokenForm: String
    var output: String
    var isEnabled: Bool
}

struct CorrectionObservation: Identifiable, Equatable, Codable, Sendable {
    let id: UUID
    let spokenForm: String
    let desiredOutput: String
    let createdAt: Date
}

struct DictionarySuggestion: Identifiable, Equatable, Sendable {
    let spokenForm: String
    let desiredOutput: String
    let observationCount: Int
    var id: String { "\(spokenForm.lowercased())\u{1F}\(desiredOutput.lowercased())" }
}

struct Snippet: Identifiable, Equatable, Codable, Sendable {
    let id: UUID
    var trigger: String
    var expansion: String
    var isEnabled: Bool
    var approvedSecretCategories: Set<AppCategory>

    init(
        id: UUID,
        trigger: String,
        expansion: String,
        isEnabled: Bool,
        approvedSecretCategories: Set<AppCategory> = []
    ) {
        self.id = id
        self.trigger = trigger
        self.expansion = expansion
        self.isEnabled = isEnabled
        self.approvedSecretCategories = approvedSecretCategories
    }

    private enum CodingKeys: String, CodingKey {
        case id, trigger, expansion, isEnabled, approvedSecretCategories
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        trigger = try container.decode(String.self, forKey: .trigger)
        expansion = try container.decode(String.self, forKey: .expansion)
        isEnabled = try container.decode(Bool.self, forKey: .isEnabled)
        approvedSecretCategories =
            try container.decodeIfPresent(Set<AppCategory>.self, forKey: .approvedSecretCategories) ?? []
    }
}

struct StyleProfile: Identifiable, Equatable, Codable, Sendable {
    let id: UUID
    var category: AppCategory
    var bundleID: String? = nil
    var tone: String
    var punctuation: String
    var customInstructions: String
}
