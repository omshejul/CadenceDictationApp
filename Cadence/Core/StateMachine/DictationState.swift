import Foundation

enum DictationState: Equatable, Sendable {
    case idle
    case preparing(SessionID)
    case listening(SessionID, startedAt: ContinuousClock.Instant)
    case committing(SessionID)
    case cleaning(SessionID, raw: String)
    case inserting(SessionID, final: String)
    case succeeded(SessionID, wordCount: Int)
    case recoverableFailure(SessionID, RecoveryReason)
    case fatalFailure(SessionID?, CadenceError)

    var sessionID: SessionID? {
        switch self {
        case .idle: nil
        case .preparing(let id), .listening(let id, _), .committing(let id), .cleaning(let id, _),
            .inserting(let id, _), .succeeded(let id, _), .recoverableFailure(let id, _):
            id
        case .fatalFailure(let id, _): id
        }
    }
}
