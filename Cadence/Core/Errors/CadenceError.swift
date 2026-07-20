import Foundation

enum CadenceError: Error, Equatable, Sendable {
    case microphoneDenied
    case microphoneUnavailable
    case accessibilityDenied
    case missingCredential
    case invalidCredential
    case insufficientProviderAccess
    case rateLimited
    case offline
    case providerUnavailable
    case transcriptionFailed(code: String)
    case cleanupFailed(code: String)
    case persistenceFailed(code: String)
    case cancelled

    var code: String {
        switch self {
        case .microphoneDenied: "CAD-AUDIO-001"
        case .microphoneUnavailable: "CAD-AUDIO-002"
        case .accessibilityDenied: "CAD-AX-001"
        case .missingCredential: "CAD-AUTH-001"
        case .invalidCredential: "CAD-AUTH-002"
        case .insufficientProviderAccess: "CAD-AUTH-003"
        case .rateLimited: "CAD-NET-429"
        case .offline: "CAD-NET-001"
        case .providerUnavailable: "CAD-NET-503"
        case .transcriptionFailed(let code): "CAD-RT-\(code)"
        case .cleanupFailed(let code): "CAD-CLEAN-\(code)"
        case .persistenceFailed(let code): "CAD-DB-\(code)"
        case .cancelled: "CAD-SESSION-001"
        }
    }

    var recoverySuggestion: String {
        switch self {
        case .microphoneDenied: "Allow microphone access in System Settings, then retry."
        case .accessibilityDenied: "Allow Accessibility access, or copy the recovered text."
        case .missingCredential, .invalidCredential, .insufficientProviderAccess:
            "Update and validate the OpenAI API key in Settings."
        case .rateLimited: "Wait a moment and retry."
        case .offline: "Check the connection and retry."
        default: "Your completed words remain available in Recovery."
        }
    }
}
