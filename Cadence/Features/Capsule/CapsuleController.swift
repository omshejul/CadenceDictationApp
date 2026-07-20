import AppKit
import Combine
import SwiftUI

@MainActor
final class CapsuleController: NSObject, NSWindowDelegate {
    private let panel: NSPanel
    private var visibility: AnyCancellable?
    private var savePositionWorkItem: DispatchWorkItem?
    private var isMovingProgrammatically = false

    init(model: AppModel) {
        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 76, height: 30),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false)
        super.init()

        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true
        panel.delegate = self

        let content = NSHostingView(
            rootView: CapsuleView { [weak self] in self?.resize(to: $0) }
                .environmentObject(model)
                .preferredColorScheme(.light))
        content.sizingOptions = []
        content.frame = NSRect(origin: .zero, size: panel.contentLayoutRect.size)
        content.autoresizingMask = [.width, .height]
        panel.contentView = content
        restorePosition()

        visibility = model.$dictationState.sink { [weak self] state in
            MainActor.assumeIsolated { self?.show(state != .idle) }
        }
    }

    func restorePosition() {
        guard let screen = NSScreen.main else { return }
        let placement =
            CapsulePlacementStore.load(arrangementKey: arrangementKey)
            ?? CapsulePlacement(edge: .bottom, fraction: 0.5)
        move(to: placement.origin(panelSize: panel.frame.size, screenFrame: screen.visibleFrame))
    }

    func windowDidMove(_ notification: Notification) {
        guard !isMovingProgrammatically, notification.object as? NSPanel === panel else { return }
        savePositionWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.savePosition() }
        }
        savePositionWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: workItem)
    }

    private func show(_ visible: Bool) {
        visible ? panel.orderFrontRegardless() : panel.orderOut(nil)
    }

    private func resize(to measuredSize: CGSize) {
        guard measuredSize.width > 0, measuredSize.height > 0, let screen = currentScreen else { return }
        let size = CGSize(
            width: min(520, max(52, ceil(measuredSize.width))),
            height: max(30, ceil(measuredSize.height)))
        guard panel.contentLayoutRect.size != size else { return }
        let center = CGPoint(x: panel.frame.midX, y: panel.frame.midY)
        isMovingProgrammatically = true
        panel.setContentSize(size)
        let frame = panel.frame
        let visible = screen.visibleFrame
        panel.setFrameOrigin(
            CGPoint(
                x: min(max(center.x - frame.width / 2, visible.minX), visible.maxX - frame.width),
                y: min(max(center.y - frame.height / 2, visible.minY), visible.maxY - frame.height)))
        isMovingProgrammatically = false
    }

    private func savePosition() {
        guard let screen = currentScreen else { return }
        let placement = CapsulePlacement.capture(panelFrame: panel.frame, screenFrame: screen.visibleFrame)
        CapsulePlacementStore.save(placement, arrangementKey: arrangementKey)
        move(to: placement.origin(panelSize: panel.frame.size, screenFrame: screen.visibleFrame))
    }

    private func move(to origin: CGPoint) {
        isMovingProgrammatically = true
        panel.setFrameOrigin(origin)
        isMovingProgrammatically = false
    }

    private var currentScreen: NSScreen? {
        let center = CGPoint(x: panel.frame.midX, y: panel.frame.midY)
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
