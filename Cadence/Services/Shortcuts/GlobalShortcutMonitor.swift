import AppKit
import Foundation

@MainActor
final class GlobalShortcutMonitor {
    private var globalFlagsMonitor: Any?
    private var localFlagsMonitor: Any?
    private var globalKeyMonitor: Any?
    private var localKeyMonitor: Any?
    private var gestureState = PushToTalkGestureState()
    private let onPushStart: () -> Void
    private let onPushStop: () -> Void
    private let onHandsFree: () -> Void
    private let onCommandMode: () -> Void
    private let onTransform: (UUID) -> Void
    private let onScratchpad: () -> Void
    private let pushBinding: PushToTalkBinding
    private let transformBindings: [TransformShortcut: UUID]

    init(
        onPushStart: @escaping () -> Void,
        onPushStop: @escaping () -> Void,
        onHandsFree: @escaping () -> Void,
        onCommandMode: @escaping () -> Void,
        onTransform: @escaping (UUID) -> Void,
        onScratchpad: @escaping () -> Void,
        pushBinding: PushToTalkBinding = .function,
        transformBindings: [TransformShortcut: UUID] = [:]
    ) {
        self.onPushStart = onPushStart
        self.onPushStop = onPushStop
        self.onHandsFree = onHandsFree
        self.onCommandMode = onCommandMode
        self.onTransform = onTransform
        self.onScratchpad = onScratchpad
        self.pushBinding = pushBinding
        self.transformBindings = transformBindings
    }

    func start() {
        guard globalFlagsMonitor == nil else { return }
        globalFlagsMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] in
            self?.flags($0)
        }
        localFlagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            self?.flags(event)
            return event
        }
        globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] in
            self?.key($0)
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.key(event)
            return event
        }
    }

    func stop() {
        for monitor in [globalFlagsMonitor, localFlagsMonitor, globalKeyMonitor, localKeyMonitor].compactMap({
            $0
        }) {
            NSEvent.removeMonitor(monitor)
        }
        globalFlagsMonitor = nil
        localFlagsMonitor = nil
        globalKeyMonitor = nil
        localKeyMonitor = nil
    }

    private func flags(_ event: NSEvent) {
        let down: Bool
        switch pushBinding {
        case .function:
            down = event.modifierFlags.contains(.function)
        case .controlOption:
            let required: NSEvent.ModifierFlags = [.control, .option]
            down =
                event.modifierFlags.intersection(required) == required
                && !event.modifierFlags.contains(.command)
        }
        switch gestureState.flagsChanged(isDown: down) {
        case .start: onPushStart()
        case .stop: onPushStop()
        case .none: break
        }
    }

    private func key(_ event: NSEvent) {
        let handsFreeModifiersMatch: Bool
        switch pushBinding {
        case .function:
            handsFreeModifiersMatch = event.modifierFlags.contains(.function)
        case .controlOption:
            let required: NSEvent.ModifierFlags = [.control, .option]
            handsFreeModifiersMatch = event.modifierFlags.intersection(required) == required
        }
        if event.keyCode == 49, handsFreeModifiersMatch, !event.isARepeat {
            gestureState.handsFreeTriggered()
            onHandsFree()
        }
        let commandModifiers: NSEvent.ModifierFlags = [.command, .option, .control]
        if event.modifierFlags.intersection(commandModifiers) == commandModifiers,
            let shortcut = TransformShortcut.from(keyCode: event.keyCode),
            let transformID = transformBindings[shortcut], !event.isARepeat
        {
            onTransform(transformID)
            return
        }
        if event.keyCode == 17, event.modifierFlags.intersection(commandModifiers) == commandModifiers,
            !event.isARepeat
        {
            onCommandMode()
        }
        if event.keyCode == 1, event.modifierFlags.intersection(commandModifiers) == commandModifiers,
            !event.isARepeat
        {
            onScratchpad()
        }
        if event.keyCode == 53 { onPushStop() }
    }
}
