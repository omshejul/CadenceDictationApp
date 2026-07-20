import Foundation

struct SessionID: Hashable, Sendable, Codable {
    let rawValue: UUID

    init(_ rawValue: UUID = UUID()) {
        self.rawValue = rawValue
    }
}

struct AudioLevel: Equatable, Sendable {
    let rms: Float
    let peak: Float
}

struct AudioChunk: Equatable, Sendable {
    let sessionID: SessionID
    let sequence: Int
    let pcm16: Data
    let sampleRate: Int

    init(sessionID: SessionID, sequence: Int, pcm16: Data, sampleRate: Int = 24_000) {
        self.sessionID = sessionID
        self.sequence = sequence
        self.pcm16 = pcm16
        self.sampleRate = sampleRate
    }
}

enum CleanupMode: String, CaseIterable, Codable, Sendable {
    case literal
    case balanced
    case polished
}

enum TranscriptionDelay: String, CaseIterable, Codable, Sendable {
    case low
    case medium
    case high
}

struct TranscriptionConfiguration: Equatable, Sendable {
    let sessionID: SessionID
    let language: String
    let delay: TranscriptionDelay
}

enum TranscriptionEvent: Equatable, Sendable {
    case connected(SessionID)
    case itemCreated(SessionID, itemID: String, previousItemID: String?)
    case partial(SessionID, itemID: String, text: String)
    case final(SessionID, itemID: String, text: String)
    case failed(SessionID, CadenceError)
}

enum AppCategory: String, CaseIterable, Codable, Sendable {
    case personalMessaging
    case workMessaging
    case email
    case longForm
    case aiPrompting
    case codeTerminal
    case other

    var title: String {
        switch self {
        case .personalMessaging: "Personal messaging"
        case .workMessaging: "Work messaging"
        case .email: "Email"
        case .longForm: "Long-form writing"
        case .aiPrompting: "AI prompting"
        case .codeTerminal: "Code and terminal"
        case .other: "Other"
        }
    }
}

struct TextRange: Equatable, Codable, Sendable {
    let location: Int
    let length: Int
}

struct FocusSnapshot: Equatable, Sendable {
    let processID: Int32?
    let bundleID: String?
    let appName: String?
    let elementIdentifier: String?
    let role: String?
    let subrole: String?
    let selection: TextRange?
    let beforeCursor: String
    let afterCursor: String
    let nearbyTextHash: String?
    let clipboardChangeCount: Int
    let isSecure: Bool
    let category: AppCategory

    static let unavailable = FocusSnapshot(
        processID: nil,
        bundleID: nil,
        appName: nil,
        elementIdentifier: nil,
        role: nil,
        subrole: nil,
        selection: nil,
        beforeCursor: "",
        afterCursor: "",
        nearbyTextHash: nil,
        clipboardChangeCount: 0,
        isSecure: false,
        category: .other
    )
}

struct CleanupStyle: Equatable, Sendable, Codable {
    var tone: String
    var customRules: [String]

    static let neutral = CleanupStyle(tone: "neutral", customRules: [])
}

struct CleanupRequest: Equatable, Sendable {
    let sessionID: SessionID
    let mode: CleanupMode
    let transcript: String
    let language: String
    let appCategory: AppCategory
    var bundleID: String? = nil
    let beforeCursor: String
    let afterCursor: String
    let style: CleanupStyle
}

struct CleanupResult: Equatable, Sendable {
    let text: String
    let usedFallback: Bool
    let promptVersion: String
}

enum InsertionStrategy: String, Codable, Sendable {
    case accessibility
    case paste
    case clipboardRecovery
}

struct InsertionRequest: Equatable, Sendable {
    let insertionID: UUID
    let sessionID: SessionID
    let text: String
    let originalFocus: FocusSnapshot
    let allowsSelectionReplacement: Bool
}

struct InsertionResult: Equatable, Sendable {
    let confirmed: Bool
    let strategy: InsertionStrategy
    let recoveryReason: RecoveryReason?
}

enum RecoveryReason: String, Equatable, Codable, Sendable {
    case focusChanged
    case noEditableTarget
    case secureField
    case accessibilityDenied
    case insertionUnconfirmed
    case networkFailure
    case cancelledAfterCompletion
}

enum RetentionPolicy: String, CaseIterable, Codable, Sendable {
    case keep
    case twentyFourHours
    case never
}

struct DictationSession: Identifiable, Equatable, Codable, Sendable {
    let id: UUID
    let createdAt: Date
    var completedAt: Date?
    var durationSeconds: Double
    var language: String
    var appCategory: AppCategory
    var bundleID: String?
    var rawText: String?
    var finalText: String?
    var insertionStrategy: InsertionStrategy?
    var status: String
    var errorCode: String?
    var endToInsertMilliseconds: Int?

    var wordCount: Int {
        (finalText ?? rawText ?? "").split(whereSeparator: { $0.isWhitespace }).count
    }
}

struct HistoryQuery: Equatable, Sendable {
    var text: String
    var limit: Int

    static let recent = HistoryQuery(text: "", limit: 100)
}

struct RecoveryItem: Identifiable, Equatable, Codable, Sendable {
    let id: UUID
    let sessionID: SessionID
    let text: String
    let createdAt: Date
    let expiresAt: Date
    var retryCount: Int
    let reason: RecoveryReason
}

struct DictionaryEntry: Identifiable, Equatable, Codable, Sendable {
    let id: UUID
    var spokenForm: String
    var output: String
    var isEnabled: Bool
}

struct Snippet: Identifiable, Equatable, Codable, Sendable {
    let id: UUID
    var trigger: String
    var expansion: String
    var isEnabled: Bool
}

struct StyleProfile: Identifiable, Equatable, Codable, Sendable {
    let id: UUID
    var category: AppCategory
    var bundleID: String? = nil
    var tone: String
    var punctuation: String
    var customInstructions: String
}

struct TransformPreset: Identifiable, Equatable, Codable, Sendable {
    let id: UUID
    var name: String
    var instruction: String
    var isEnabled: Bool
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

    init(_ value: String) {
        storage = value
    }

    var debugDescription: String { "<redacted>" }

    func withValue<T: Sendable>(_ body: @Sendable (String) throws -> T) rethrows -> T {
        try body(storage)
    }
}
