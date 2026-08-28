import Foundation

struct SessionID: Hashable, Sendable, Codable {
    let rawValue: UUID
    init(_ rawValue: UUID = UUID()) { self.rawValue = rawValue }
}

struct AudioLevel: Equatable, Sendable {
    let rms: Float
}

struct RecordingMetrics: Equatable, Sendable {
    let chunks: Int
    let bytes: Int
}

struct RecordingLogEntry: Identifiable, Equatable, Codable, Sendable {
    let id: UUID
    let sessionID: UUID?
    let timestamp: Date
    let state: String
    let audioChunks: Int
    let audioBytes: Int
}

struct APICostRecord: Equatable, Sendable {
    let model: String
    let operation: String
    let costPicodollars: Int64
}

struct APICostSummary: Equatable, Codable, Sendable {
    var totalPicodollars: Int64
    var callCount: Int

    static let zero = APICostSummary(totalPicodollars: 0, callCount: 0)

    var formattedUSD: String {
        var cents = totalPicodollars / 10_000_000_000
        if totalPicodollars % 10_000_000_000 >= 5_000_000_000 { cents += 1 }
        return String(format: "$%lld.%02lld", cents / 100, cents % 100)
    }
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

struct AudioCaptureCheckpoint: Equatable, Sendable {
    let sessionID: SessionID
    let finalSequence: Int
}

enum CleanupMode: String, CaseIterable, Codable, Sendable {
    case literal, balanced, polished
}

enum TranscriptionDelay: String, CaseIterable, Codable, Sendable {
    case minimal, low, medium, high, xhigh
}

struct TranscriptionConfiguration: Equatable, Sendable {
    let sessionID: SessionID
    let language: String
    let delay: TranscriptionDelay
}

enum TranscriptionEvent: Equatable, Sendable {
    case connected(SessionID)
    case finalTranscriptionStarted(SessionID)
    case itemCreated(SessionID, itemID: String, previousItemID: String?)
    case partial(SessionID, itemID: String, text: String)
    case final(SessionID, itemID: String, text: String)
    case failed(SessionID, CadenceError)
}

enum AppCategory: String, CaseIterable, Codable, Sendable {
    case personalMessaging, workMessaging, email, longForm, aiPrompting, codeTerminal, other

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
    let elementIdentifier: String?
    let selection: TextRange?
    let beforeCursor: String
    let afterCursor: String
    let isSecure: Bool
    let category: AppCategory

    static let unavailable = FocusSnapshot(
        processID: nil, bundleID: nil, elementIdentifier: nil, selection: nil,
        beforeCursor: "", afterCursor: "", isSecure: false, category: .other)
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
    case accessibility, paste, clipboardRecovery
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
    case focusChanged, noEditableTarget, secureField, accessibilityDenied, insertionUnconfirmed
    case networkFailure, cancelledAfterCompletion
}

enum RetentionPolicy: String, CaseIterable, Codable, Sendable {
    case keep, twentyFourHours, never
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
        (finalText ?? rawText ?? "").split(whereSeparator: \.isWhitespace).count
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

struct SensitiveValue: Sendable, CustomDebugStringConvertible {
    private let storage: String
    init(_ value: String) { storage = value }
    var debugDescription: String { "<redacted>" }

    func withValue<T: Sendable>(_ body: @Sendable (String) throws -> T) rethrows -> T {
        try body(storage)
    }
}
