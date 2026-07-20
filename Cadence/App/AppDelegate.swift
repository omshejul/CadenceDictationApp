import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var capsule: NSPanel?

    func applicationDidFinishLaunching(_ notification: Notification) {
        _ = notification
        NSApplication.shared.activate(ignoringOtherApps: true)
        NotificationCenter.default.addObserver(
            forName: .cadenceOpenScratchpad, object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated {
                NSApplication.shared.activate(ignoringOtherApps: true)
                NSApplication.shared.windows.first(where: { $0.canBecomeMain && !($0 is NSPanel) })?
                    .makeKeyAndOrderFront(nil)
            }
        }
    }

    func configure(model: AppModel) {
        guard capsule == nil else { return }
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 220, height: 54),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true
        let hostingView = NSHostingView(rootView: CapsuleView().environmentObject(model))
        hostingView.sizingOptions = []
        hostingView.frame = NSRect(x: 0, y: 0, width: 220, height: 54)
        hostingView.autoresizingMask = [.width, .height]
        panel.contentView = hostingView
        position(panel)
        panel.orderFrontRegardless()
        capsule = panel
    }

    private func position(_ panel: NSPanel) {
        guard let screen = NSScreen.main else { return }
        let frame = screen.visibleFrame
        panel.setFrameOrigin(
            NSPoint(x: frame.midX - panel.frame.width / 2, y: frame.minY + 24)
        )
    }
}
