import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var capsule: NSPanel?
    private var placementWorkItem: DispatchWorkItem?
    private var isAdjustingCapsule = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        _ = notification
        NSApplication.shared.activate(ignoringOtherApps: true)
        #if DEBUG
            let arguments = ProcessInfo.processInfo.arguments
            if let flagIndex = arguments.firstIndex(of: "--ui-testing-insertion"),
                arguments.indices.contains(flagIndex + 1)
            {
                let marker = String(arguments[flagIndex + 1].prefix(200))
                Task { await runAccessibilityInsertionSmoke(marker: marker) }
            }
        #endif
        NotificationCenter.default.addObserver(
            forName: .cadenceOpenScratchpad, object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated {
                NSApplication.shared.activate(ignoringOtherApps: true)
                NSApplication.shared.windows.first(where: { $0.canBecomeMain && !($0 is NSPanel) })?
                    .makeKeyAndOrderFront(nil)
            }
        }
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.restoreCapsulePosition() }
        }
    }

    #if DEBUG
        private func runAccessibilityInsertionSmoke(marker: String) async {
            guard !marker.isEmpty else { return }
            let context = AccessibilityContextReader()
            let inserter = AccessibilityTextInserter(contextReader: context)
            recordInsertionSmoke(
                "scheduled accessibility=\(PermissionCenter.hasAccessibilityAccess)")
            NSLog(
                "Cadence insertion smoke scheduled; accessibility=%@",
                PermissionCenter.hasAccessibilityAccess.description)
            var lastFocusDescription = ""
            for _ in 0..<50 {
                let focus = await context.snapshot()
                let focusDescription =
                    "\(focus.bundleID ?? "none")|\(focus.role ?? "none")|\(focus.selection != nil)"
                if focusDescription != lastFocusDescription {
                    recordInsertionSmoke("focus=\(focusDescription)")
                    NSLog("Cadence insertion smoke focus=%@", focusDescription)
                    lastFocusDescription = focusDescription
                }
                if focus.bundleID == "com.apple.TextEdit", focus.selection != nil {
                    let result = await inserter.insert(
                        InsertionRequest(
                            insertionID: UUID(), sessionID: SessionID(UUID()), text: marker,
                            originalFocus: focus, allowsSelectionReplacement: false
                        ))
                    NSLog(
                        "Cadence insertion smoke result confirmed=%@ strategy=%@ reason=%@",
                        result.confirmed.description, result.strategy.rawValue,
                        result.recoveryReason?.rawValue ?? "none")
                    try? await Task.sleep(for: .milliseconds(100))
                    let postInsertionFocus = await context.snapshot()
                    let markerObserved =
                        postInsertionFocus.beforeCursor.contains(marker)
                        || postInsertionFocus.afterCursor.contains(marker)
                    recordInsertionSmoke(
                        "result confirmed=\(result.confirmed) strategy=\(result.strategy.rawValue) reason=\(result.recoveryReason?.rawValue ?? "none") markerObserved=\(markerObserved)"
                    )
                    return
                }
                try? await Task.sleep(for: .milliseconds(200))
            }
            recordInsertionSmoke(
                "no focused TextEdit document accessibility=\(PermissionCenter.hasAccessibilityAccess) lastFocus=\(lastFocusDescription)"
            )
            NSLog("Cadence insertion smoke did not find a focused TextEdit document")
        }

        private func recordInsertionSmoke(_ value: String) {
            let url = URL(fileURLWithPath: "/tmp/CadenceInsertionSmoke.txt")
            try? value.write(to: url, atomically: true, encoding: .utf8)
        }
    #endif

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
        panel.delegate = self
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
        let placement =
            CapsulePlacementStore.load(arrangementKey: arrangementKey)
            ?? CapsulePlacement(edge: .bottom, fraction: 0.5)
        setOrigin(placement.origin(panelSize: panel.frame.size, screenFrame: screen.visibleFrame), for: panel)
    }

    func windowDidMove(_ notification: Notification) {
        guard !isAdjustingCapsule, notification.object as? NSPanel === capsule else { return }
        placementWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.snapAndSaveCapsulePosition() }
        }
        placementWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: item)
    }

    private func snapAndSaveCapsulePosition() {
        guard let panel = capsule, let screen = screen(containing: panel.frame) else { return }
        let placement = CapsulePlacement.capture(panelFrame: panel.frame, screenFrame: screen.visibleFrame)
        CapsulePlacementStore.save(placement, arrangementKey: arrangementKey)
        setOrigin(placement.origin(panelSize: panel.frame.size, screenFrame: screen.visibleFrame), for: panel)
    }

    private func restoreCapsulePosition() {
        guard let panel = capsule else { return }
        position(panel)
    }

    private func setOrigin(_ origin: CGPoint, for panel: NSPanel) {
        isAdjustingCapsule = true
        panel.setFrameOrigin(origin)
        isAdjustingCapsule = false
    }

    private func screen(containing frame: CGRect) -> NSScreen? {
        let center = CGPoint(x: frame.midX, y: frame.midY)
        return NSScreen.screens.first { $0.frame.contains(center) } ?? NSScreen.main
    }

    private var arrangementKey: String {
        NSScreen.screens.map { screen in
            let frame = screen.frame
            let id =
                (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?
                .stringValue ?? "unknown"
            return "\(id):\(Int(frame.minX)),\(Int(frame.minY)),\(Int(frame.width)),\(Int(frame.height))"
        }
        .sorted().joined(separator: "|")
    }
}
