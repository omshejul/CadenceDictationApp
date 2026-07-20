import AppKit
import Foundation

@MainActor
final class GlobalShortcutMonitor {
    private var globalFlagsMonitor: Any?
    private var localFlagsMonitor: Any?
    private var globalKeyMonitor: Any?
    private var localKeyMonitor: Any?
    private var functionDown = false
    private let onPushStart: () -> Void
    private let onPushStop: () -> Void
    private let onHandsFree: () -> Void

    init(
        onPushStart: @escaping () -> Void, onPushStop: @escaping () -> Void, onHandsFree: @escaping () -> Void
    ) {
        self.onPushStart = onPushStart
        self.onPushStop = onPushStop
        self.onHandsFree = onHandsFree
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
        let down = event.modifierFlags.contains(.function)
        guard down != functionDown else { return }
        functionDown = down
        down ? onPushStart() : onPushStop()
    }

    private func key(_ event: NSEvent) {
        if event.keyCode == 49, event.modifierFlags.contains(.function), !event.isARepeat { onHandsFree() }
        if event.keyCode == 53 { onPushStop() }
    }
}
