import AppKit
import Combine
import SwiftUI

@MainActor
final class CapsuleController: NSObject {
    private let panel: NSPanel
    private var visibility: AnyCancellable?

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

        let content = NSHostingView(
            rootView: CapsuleView { [weak self] in self?.resize(to: $0) }
                .environmentObject(model)
                .preferredColorScheme(.light))
        content.sizingOptions = []
        content.frame = NSRect(origin: .zero, size: panel.contentLayoutRect.size)
        content.autoresizingMask = [.width, .height]
        panel.contentView = content
        recenter()

        visibility = model.$dictationState.sink { [weak self] state in
            MainActor.assumeIsolated { self?.show(state != .idle) }
        }
    }

    func recenter() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        panel.setFrameOrigin(
            CapsuleLayout.centeredOrigin(
                panelSize: panel.frame.size,
                screenFrame: screen.visibleFrame))
    }

    private func show(_ visible: Bool) {
        if visible {
            recenter()
            panel.orderFrontRegardless()
        } else {
            panel.orderOut(nil)
        }
    }

    private func resize(to measuredSize: CGSize) {
        guard measuredSize.width > 0, measuredSize.height > 0 else { return }
        let size = CGSize(
            width: min(460, max(52, ceil(measuredSize.width))),
            height: max(30, ceil(measuredSize.height)))
        guard panel.contentLayoutRect.size != size else { return }
        panel.setContentSize(size)
        recenter()
    }
}

enum CapsuleLayout {
    static func centeredOrigin(
        panelSize: CGSize,
        screenFrame: CGRect,
        bottomInset: CGFloat = 24
    ) -> CGPoint {
        CGPoint(
            x: screenFrame.midX - panelSize.width / 2,
            y: screenFrame.minY + bottomInset)
    }
}
