import CoreGraphics
import Foundation

@MainActor
final class GlobalShortcutMonitor {
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var gestureState = PushToTalkGestureState()
    private let onPushStart: () -> Void
    private let onPushStop: () -> Void
    private let pushBinding: PushToTalkBinding

    init(
        onPushStart: @escaping () -> Void,
        onPushStop: @escaping () -> Void,
        pushBinding: PushToTalkBinding = .function
    ) {
        self.onPushStart = onPushStart
        self.onPushStop = onPushStop
        self.pushBinding = pushBinding
    }

    func start() {
        guard eventTap == nil else { return }
        let mask =
            (CGEventMask(1) << CGEventType.flagsChanged.rawValue)
            | (CGEventMask(1) << CGEventType.keyDown.rawValue)
        guard
            let eventTap = CGEvent.tapCreate(
                tap: .cgSessionEventTap,
                place: .headInsertEventTap,
                options: .listenOnly,
                eventsOfInterest: mask,
                callback: shortcutEventCallback,
                userInfo: Unmanaged.passUnretained(self).toOpaque()),
            let runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, eventTap, 0)
        else { return }

        self.eventTap = eventTap
        self.runLoopSource = runLoopSource
        CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        CGEvent.tapEnable(tap: eventTap, enable: true)
    }

    func stop() {
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        }
        if let eventTap {
            CGEvent.tapEnable(tap: eventTap, enable: false)
            CFMachPortInvalidate(eventTap)
        }
        runLoopSource = nil
        eventTap = nil
    }

    fileprivate func handle(type: CGEventType, flags: CGEventFlags, keyCode: Int64) {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let eventTap { CGEvent.tapEnable(tap: eventTap, enable: true) }
            return
        }
        if type == .keyDown {
            if keyCode == 53 { onPushStop() }
            return
        }
        guard type == .flagsChanged else { return }
        let isDown = ShortcutModifierState.isDown(for: pushBinding, flags: flags)
        switch gestureState.flagsChanged(isDown: isDown) {
        case .start: onPushStart()
        case .stop: onPushStop()
        case .none: break
        }
    }

}

private func shortcutEventCallback(
    _: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let userInfo else { return Unmanaged.passUnretained(event) }
    let monitor = Unmanaged<GlobalShortcutMonitor>.fromOpaque(userInfo).takeUnretainedValue()
    let flags = event.flags
    let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
    MainActor.assumeIsolated {
        monitor.handle(type: type, flags: flags, keyCode: keyCode)
    }
    return Unmanaged.passUnretained(event)
}
