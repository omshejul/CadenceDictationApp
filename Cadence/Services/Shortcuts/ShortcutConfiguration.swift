import AppKit
import Foundation

enum PushToTalkBinding: String, CaseIterable, Codable, Sendable {
    case function = "fn"
    case controlOption = "control-option"

    var title: String {
        switch self {
        case .function: "Fn"
        case .controlOption: "Control + Option"
        }
    }

    var handsFreeTitle: String { "\(title) + Space" }
}

enum ShortcutConflictDetector {
    static func conflict(
        for binding: PushToTalkBinding,
        voiceOverEnabled: Bool = NSWorkspace.shared.isVoiceOverEnabled
    ) -> String? {
        if binding == .controlOption, voiceOverEnabled {
            return "Control + Option is reserved by VoiceOver. Turn VoiceOver off or keep Fn."
        }
        return nil
    }
}

enum PushToTalkGestureAction: Equatable, Sendable {
    case none
    case start
    case stop
}

struct PushToTalkGestureState: Sendable {
    private(set) var isDown = false
    private var suppressRelease = false

    mutating func flagsChanged(isDown: Bool) -> PushToTalkGestureAction {
        guard isDown != self.isDown else { return .none }
        self.isDown = isDown
        if isDown {
            suppressRelease = false
            return .start
        }
        if suppressRelease {
            suppressRelease = false
            return .none
        }
        return .stop
    }

    mutating func handsFreeTriggered() {
        if isDown { suppressRelease = true }
    }
}
