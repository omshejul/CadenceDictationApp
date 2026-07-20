import Foundation

enum TransformShortcut: String, CaseIterable, Codable, Sendable {
    case one = "control-option-command-1"
    case two = "control-option-command-2"
    case three = "control-option-command-3"
    case four = "control-option-command-4"
    case five = "control-option-command-5"
    case six = "control-option-command-6"
    case seven = "control-option-command-7"
    case eight = "control-option-command-8"

    var title: String { "Control + Option + Command + \(ordinal)" }
    var compactTitle: String { "⌃⌥⌘\(ordinal)" }

    var keyCode: UInt16 {
        switch self {
        case .one: 18
        case .two: 19
        case .three: 20
        case .four: 21
        case .five: 23
        case .six: 22
        case .seven: 26
        case .eight: 28
        }
    }

    static func from(keyCode: UInt16) -> TransformShortcut? {
        allCases.first { $0.keyCode == keyCode }
    }

    private var ordinal: Int { Self.allCases.firstIndex(of: self)! + 1 }
}

struct TransformPreset: Identifiable, Equatable, Codable, Sendable {
    let id: UUID
    var name: String
    var instruction: String
    var isEnabled: Bool
    var shortcut: TransformShortcut?
    var allowedBundleIDs: [String]
    var isBuiltIn: Bool

    init(
        id: UUID,
        name: String,
        instruction: String,
        isEnabled: Bool,
        shortcut: TransformShortcut? = nil,
        allowedBundleIDs: [String] = [],
        isBuiltIn: Bool = false
    ) {
        self.id = id
        self.name = name
        self.instruction = instruction
        self.isEnabled = isEnabled
        self.shortcut = shortcut
        self.allowedBundleIDs = allowedBundleIDs
        self.isBuiltIn = isBuiltIn
    }

    func allows(bundleID: String?) -> Bool {
        guard !allowedBundleIDs.isEmpty, let bundleID else { return allowedBundleIDs.isEmpty }
        return allowedBundleIDs.contains { $0.caseInsensitiveCompare(bundleID) == .orderedSame }
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, instruction, isEnabled, shortcut, allowedBundleIDs, isBuiltIn
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        instruction = try container.decode(String.self, forKey: .instruction)
        isEnabled = try container.decode(Bool.self, forKey: .isEnabled)
        shortcut = try container.decodeIfPresent(TransformShortcut.self, forKey: .shortcut)
        allowedBundleIDs = try container.decodeIfPresent([String].self, forKey: .allowedBundleIDs) ?? []
        isBuiltIn =
            try container.decodeIfPresent(Bool.self, forKey: .isBuiltIn)
            ?? Self.builtInNames.contains(name)
    }

    static let builtInNames: Set<String> = [
        "Polish", "Concise", "Friendly", "Professional", "Turn into bullets", "Prompt engineer",
        "Translate",
    ]
}

struct SelectionSnapshot: Equatable, Sendable {
    let focus: FocusSnapshot
    let text: String
}

struct TransformRequest: Equatable, Sendable {
    let id: UUID
    let name: String
    let instruction: String
    let input: String
    let language: String
}

struct TransformResult: Equatable, Sendable {
    let text: String
    let model: String
}

struct TransformProposal: Identifiable, Equatable, Sendable {
    let id: UUID
    let sessionID: SessionID
    let name: String
    let instruction: String
    let original: String
    let transformed: String
    let focus: FocusSnapshot
}

struct ScratchpadDocument: Identifiable, Equatable, Codable, Sendable {
    let id: UUID
    var title: String
    var content: String
    var updatedAt: Date
}

struct SensitiveValue: Sendable, CustomDebugStringConvertible {
    private let storage: String
    init(_ value: String) { storage = value }
    var debugDescription: String { "<redacted>" }

    func withValue<T: Sendable>(_ body: @Sendable (String) throws -> T) rethrows -> T {
        try body(storage)
    }
}
