import Foundation

enum DictationState: Equatable, Sendable {
    case idle
    case preparing(SessionID)
    case listening(SessionID, startedAt: ContinuousClock.Instant)
    case committing(SessionID)
    case recovering(SessionID)
    case cleaning(SessionID, raw: String)
    case inserting(SessionID, final: String)
    case noSpeech(SessionID)
    case succeeded(SessionID, wordCount: Int)
    case recoverableFailure(SessionID, RecoveryReason)
    case fatalFailure(SessionID?, CadenceError)

    var sessionID: SessionID? {
        switch self {
        case .idle: nil
        case .preparing(let id), .listening(let id, _), .committing(let id), .recovering(let id),
            .cleaning(let id, _), .inserting(let id, _), .noSpeech(let id), .succeeded(let id, _),
            .recoverableFailure(let id, _):
            id
        case .fatalFailure(let id, _): id
        }
    }

    var isActive: Bool {
        switch self {
        case .preparing, .listening, .committing, .recovering, .cleaning, .inserting: true
        default: false
        }
    }

    var isListening: Bool {
        if case .listening = self { true } else { false }
    }

    var isTerminal: Bool {
        switch self {
        case .noSpeech, .succeeded, .recoverableFailure, .fatalFailure: true
        default: false
        }
    }

    var statusText: String {
        switch self {
        case .idle: "Ready"
        case .preparing: "Starting microphone"
        case .listening: "Listening"
        case .committing: "Finishing transcript"
        case .recovering: "Recovering speech"
        case .cleaning: "Cleaning up"
        case .inserting: "Inserting"
        case .noSpeech: "No speech detected"
        case .succeeded(_, let count): "Inserted \(count) words"
        case .recoverableFailure(_, let reason):
            switch reason {
            case .accessibilityDenied: "Allow Accessibility access to paste automatically"
            case .focusChanged: "The target app changed · text copied"
            case .insertionUnconfirmed: "Could not confirm paste · text copied"
            default: "Your words are safe in Recovery"
            }
        case .fatalFailure(_, let error): "\(error.code): \(error.recoverySuggestion)"
        }
    }
}
