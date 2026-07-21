import AppKit
import Combine
import SwiftUI

@MainActor
final class CapsuleController: NSObject {
    private let panel: NSPanel
    private var visibility: AnyCancellable?
    private var anchorScreenFrame: CGRect?

    init(model: AppModel) {
        panel = NSPanel(
            contentRect: NSRect(
                x: 0,
                y: 0,
                width: CapsuleContentLayout.minimumPanelWidth,
                height: 30),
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
            rootView: CapsuleView { [weak self] size in
                DispatchQueue.main.async { [weak self] in self?.resize(to: size) }
            }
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
        guard let screenFrame = anchorScreenFrame ?? currentScreenFrame else { return }
        panel.setFrame(
            CapsuleLayout.centeredFrame(
                panelSize: panel.frame.size,
                screenFrame: screenFrame),
            display: panel.isVisible)
    }

    private func show(_ visible: Bool) {
        if visible {
            if !panel.isVisible { anchorScreenFrame = currentScreenFrame }
            recenter()
            panel.orderFrontRegardless()
        } else {
            panel.orderOut(nil)
            anchorScreenFrame = nil
        }
    }

    private func resize(to measuredSize: CGSize) {
        guard measuredSize.width > 0, measuredSize.height > 0 else { return }
        let size = CGSize(
            width: min(
                CapsuleContentLayout.maximumPanelWidth,
                max(CapsuleContentLayout.minimumPanelWidth, ceil(measuredSize.width))),
            height: max(30, ceil(measuredSize.height)))
        guard panel.contentLayoutRect.size != size else { return }
        guard let screenFrame = anchorScreenFrame ?? currentScreenFrame else { return }
        panel.setFrame(
            CapsuleLayout.centeredFrame(panelSize: size, screenFrame: screenFrame),
            display: panel.isVisible)
    }

    private var currentScreenFrame: CGRect? {
        (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame
    }
}

enum CapsuleLayout {
    static func centeredFrame(
        panelSize: CGSize,
        screenFrame: CGRect,
        bottomInset: CGFloat = 24
    ) -> CGRect {
        CGRect(
            origin: centeredOrigin(
                panelSize: panelSize, screenFrame: screenFrame, bottomInset: bottomInset),
            size: panelSize)
    }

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
