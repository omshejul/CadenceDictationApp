import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var capsule: CapsuleController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        _ = notification

        #if DEBUG
            let arguments = ProcessInfo.processInfo.arguments
            if let index = arguments.firstIndex(of: "--ui-testing-insertion"),
                arguments.indices.contains(index + 1)
            {
                Task {
                    await AccessibilityInsertionSmoke.run(
                        marker: String(arguments[index + 1].prefix(200)),
                        forcePasteFallback: arguments.contains("--ui-testing-targeted-paste"))
                }
            }
        #endif

        NotificationCenter.default.addObserver(
            forName: .cadenceOpenScratchpad, object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated {
                NSApplication.shared.activate(ignoringOtherApps: true)
                NSApplication.shared.windows.first { $0.canBecomeMain && !($0 is NSPanel) }?
                    .makeKeyAndOrderFront(nil)
            }
        }
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.capsule?.restorePosition() }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        _ = sender
        return false
    }

    func configure(model: AppModel) {
        if capsule == nil { capsule = CapsuleController(model: model) }
    }
}
