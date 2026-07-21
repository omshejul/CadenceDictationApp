import SwiftUI

@main
struct CadenceApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()
    @StateObject private var hubNavigation = HubNavigation()

    var body: some Scene {
        Window("Cadence", id: "hub") {
            Group {
                if model.onboardingComplete { HubView() } else { OnboardingView() }
            }
            .environmentObject(model)
            .environmentObject(hubNavigation)
            .frame(minWidth: CadenceTheme.hubMinimum.width, minHeight: CadenceTheme.hubMinimum.height)
            .tint(CadenceTheme.accent)
            .preferredColorScheme(.light)
            .task { appDelegate.configure(model: model) }
        }
        .defaultSize(width: 980, height: 650)
        .windowStyle(.hiddenTitleBar)
        .commands { CadenceCommands(model: model, hubNavigation: hubNavigation) }

        MenuBarExtra("Cadence", image: "CadenceMenuBarIcon") {
            CadenceMenuView()
                .environmentObject(model)
                .environmentObject(hubNavigation)
        }
        .menuBarExtraStyle(.menu)

        Settings {
            SettingsView()
                .environmentObject(model)
                .frame(width: 620, height: 520)
                .preferredColorScheme(.light)
        }
    }
}

private struct CadenceMenuView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var hubNavigation: HubNavigation
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button(dictationActionTitle) { model.performDictationAction() }
        Button("Paste Last Transcript") {
            if let session = model.history.first { model.pasteAgain(session) }
        }
        .disabled(model.history.first?.finalText == nil)
        Picker("Microphone", selection: $model.selectedAudioDeviceID) {
            Text(model.automaticMicrophoneLabel).tag(String?.none)
            ForEach(model.audioDevices.filter { !$0.isBuiltIn }) { device in
                Text(device.name).tag(Optional(device.id))
            }
        }
        .disabled(model.dictationState.isActive)
        Divider()
        Button("Open Cadence") { openHub(section: .home) }
        Button("Settings") { openHub(section: .settings) }
        Divider()
        Button("Quit Cadence") { NSApplication.shared.terminate(nil) }
    }

    private var dictationActionTitle: String {
        if model.dictationState.isListening { return "Stop Dictation" }
        if model.dictationState.isActive { return "Cancel Dictation" }
        return "Start Dictation"
    }

    private func openHub(section: HubSection) {
        hubNavigation.section = section
        openWindow(id: "hub")
        NSApplication.shared.activate(ignoringOtherApps: true)
    }
}

private struct CadenceCommands: Commands {
    @ObservedObject var model: AppModel
    @ObservedObject var hubNavigation: HubNavigation

    var body: some Commands {
        CommandMenu("Navigate") {
            ForEach(HubSection.allCases) { section in
                Button(section.rawValue) {
                    hubNavigation.section = section
                }
                .keyboardShortcut(
                    KeyEquivalent(Character(String(section.shortcut))), modifiers: .command)
            }
        }
        CommandMenu("Dictation") {
            Button(dictationActionTitle) { model.performDictationAction() }
                .keyboardShortcut("d", modifiers: [.command, .shift])
            Button("Cancel Dictation") { model.cancelDictation() }
                .keyboardShortcut(.escape, modifiers: [])
                .disabled(!model.dictationState.isActive)
        }
    }

    private var dictationActionTitle: String {
        if model.dictationState.isListening { return "Stop Dictation" }
        if model.dictationState.isActive { return "Cancel Dictation" }
        return "Start Dictation"
    }
}
