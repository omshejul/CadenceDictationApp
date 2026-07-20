import AppKit

@MainActor
enum SystemUndoService {
    static func undo() {
        guard let source = CGEventSource(stateID: .combinedSessionState),
            let down = CGEvent(keyboardEventSource: source, virtualKey: 6, keyDown: true),
            let up = CGEvent(keyboardEventSource: source, virtualKey: 6, keyDown: false)
        else { return }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }
}
