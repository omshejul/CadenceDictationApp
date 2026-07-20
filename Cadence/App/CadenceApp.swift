import SwiftUI

@main
struct CadenceApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()

    var body: some Scene {
        Window("Cadence", id: "hub") {
            Group {
                if model.onboardingComplete { HubView() } else { OnboardingView() }
            }
            .environmentObject(model)
            .frame(minWidth: CadenceTheme.hubMinimum.width, minHeight: CadenceTheme.hubMinimum.height)
            .tint(CadenceTheme.accent)
            .task { appDelegate.configure(model: model) }
        }
        .defaultSize(width: 980, height: 680)

        MenuBarExtra("Cadence", systemImage: model.dictationState.isListening ? "waveform" : "mic") {
            CadenceMenuView()
                .environmentObject(model)
        }
        .menuBarExtraStyle(.menu)

        Settings {
            SettingsView()
                .environmentObject(model)
                .frame(width: 620, height: 520)
        }
    }

}

private struct CadenceMenuView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button(model.dictationState.isListening ? "Stop Dictation" : "Start Dictation") {
            model.dictationState.isListening ? model.stopDictation() : model.startDictation()
        }
        .keyboardShortcut("d", modifiers: [.command, .shift])
        Button("Paste Last Transcript") {
            if let session = model.history.first { model.pasteAgain(session) }
        }
        .disabled(model.history.first?.finalText == nil)
        Divider()
        Button("Open Cadence") {
            NSApplication.shared.activate(ignoringOtherApps: true)
            openWindow(id: "hub")
        }
        SettingsLink { Text("Settings") }
        Button("Quit Cadence") { NSApplication.shared.terminate(nil) }
    }
}
