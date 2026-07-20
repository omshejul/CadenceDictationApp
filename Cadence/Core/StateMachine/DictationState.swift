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
}
