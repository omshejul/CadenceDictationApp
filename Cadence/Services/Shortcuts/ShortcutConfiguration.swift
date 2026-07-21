import AppKit
import CoreGraphics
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

enum ShortcutModifierState {
    static func isDown(for binding: PushToTalkBinding, flags: CGEventFlags) -> Bool {
        switch binding {
        case .function:
            flags.contains(.maskSecondaryFn)
        case .controlOption:
            flags.contains(.maskControl)
                && flags.contains(.maskAlternate)
                && !flags.contains(.maskCommand)
        }
    }
}

struct PushToTalkGestureState: Sendable {
    private(set) var isDown = false

    mutating func flagsChanged(isDown: Bool) -> PushToTalkGestureAction {
        guard isDown != self.isDown else { return .none }
        self.isDown = isDown
        if isDown {
            return .start
        }
        return .stop
    }
}
