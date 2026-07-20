import AppKit
import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject private var model: AppModel
    @State private var step = 0
    @State private var key = ""
    @State private var keyStatus = ""
    @State private var validating = false
    @State private var practiceText = ""
    @State private var showKey = false

    private let titles = [
        "Welcome", "Microphone", "Accessibility", "OpenAI key", "Shortcut", "Practice", "Ready",
    ]

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: symbol)
                .font(.system(size: 42, weight: .light))
                .foregroundStyle(CadenceTheme.accent)
                .accessibilityHidden(true)
            Text(titles[step]).font(.largeTitle.weight(.semibold))
            content.frame(maxWidth: 520)
            HStack {
                if step > 0 { Button("Back") { step -= 1 } }
                Spacer()
                if step < titles.count - 1 {
                    Button(step == 0 ? "Get Started" : "Continue") { advance() }
                        .buttonStyle(.borderedProminent)
                } else {
                    Button("Start Using Cadence") { model.completeOnboarding() }
                        .buttonStyle(.borderedProminent)
                }
            }
            .frame(maxWidth: 520)
            Spacer()
            Text("Step \(step + 1) of \(titles.count)").foregroundStyle(.secondary).font(.caption)
        }
        .padding(40)
    }

    @ViewBuilder private var content: some View {
        switch step {
        case 0:
            Text(
                "Speak naturally in any app. Cadence cleans up your words, inserts them safely, and keeps every completed thought recoverable."
            )
            .multilineTextAlignment(.center)
        case 1:
            VStack(spacing: 12) {
                Text("Microphone access is used only while you dictate. Audio is not retained by default.")
                PermissionRow(title: "Microphone", granted: PermissionCenter.hasMicrophoneAccess) {
                    Task { _ = await PermissionCenter.requestMicrophone() }
                }
                Picker("Microphone", selection: $model.selectedAudioDeviceID) {
                    Text("System Default").tag(String?.none)
                    ForEach(model.audioDevices) { Text($0.name).tag(Optional($0.id)) }
                }
                Button("Refresh Microphones") { model.refreshAudioDevices() }
            }
        case 2:
            VStack(spacing: 12) {
                Text(
                    "Accessibility lets Cadence read limited cursor context and type into the focused field. Secure fields are blocked."
                )
                PermissionRow(title: "Accessibility", granted: PermissionCenter.hasAccessibilityAccess) {
                    PermissionCenter.requestAccessibilityPrompt()
                }
            }
        case 3:
            VStack(alignment: .leading, spacing: 10) {
                Text("Paste your own OpenAI API key. It is validated and stored only in your Keychain.")
                if showKey {
                    TextField("API key", text: $key).textFieldStyle(.roundedBorder)
                        .accessibilityLabel("OpenAI API key")
                } else {
                    SecureField("API key", text: $key).textFieldStyle(.roundedBorder)
                        .accessibilityLabel("OpenAI API key")
                }
                HStack {
                    Toggle("Show", isOn: $showKey).toggleStyle(.button)
                    Button(validating ? "Validating…" : "Validate and Save") { validateKey() }
                        .disabled(validating || key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Text(keyStatus).foregroundStyle(keyStatus == "Key saved" ? .green : .secondary)
                }
            }
        case 4:
            VStack(spacing: 8) {
                Picker(
                    "Push-to-talk",
                    selection: Binding(
                        get: { model.pushToTalkBinding },
                        set: { model.selectPushToTalk($0) })
                ) {
                    ForEach(PushToTalkBinding.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Text(
                    "Hold \(model.pushToTalkBinding.title) to dictate. Press \(model.pushToTalkBinding.handsFreeTitle) for hands-free."
                )
                if !model.shortcutMessage.isEmpty {
                    Text(model.shortcutMessage).foregroundStyle(.secondary)
                }
            }
        case 5:
            VStack(spacing: 12) {
                Text("Try the complete pipeline here. Hold Fn, speak, then release.")
                TextEditor(text: $practiceText)
                    .frame(height: 100)
                    .border(.separator)
                    .accessibilityLabel("Practice dictation field")
                Text(
                    "Click the field, then use your push-to-talk shortcut. Raw and cleaned text will appear in History after insertion."
                )
                .foregroundStyle(.secondary)
            }
        default:
            VStack(spacing: 8) {
                Label("Hold Fn to dictate anywhere", systemImage: "mic")
                Label("Paste the last transcript from the menu bar", systemImage: "doc.on.clipboard")
                Label("Open History to recover or reuse words", systemImage: "clock.arrow.circlepath")
            }
        }
    }

    private var symbol: String {
        ["waveform", "mic", "accessibility", "key", "keyboard", "text.cursor", "checkmark.circle"][step]
    }

    private func advance() { step = min(step + 1, titles.count - 1) }

    private func validateKey() {
        validating = true
        keyStatus = ""
        Task {
            do {
                try await model.validateAndSaveKey(key)
                key = ""
                keyStatus = "Key saved"
            } catch let error as CadenceError {
                keyStatus = error.recoverySuggestion
            } catch {
                keyStatus = "Could not reach OpenAI."
            }
            validating = false
        }
    }
}

private struct PermissionRow: View {
    let title: String
    let granted: Bool
    let action: () -> Void

    var body: some View {
        HStack {
            Label(
                granted ? "\(title) allowed" : "\(title) needs permission",
                systemImage: granted ? "checkmark.circle.fill" : "exclamationmark.circle")
            Spacer()
            Button(granted ? "Check Again" : "Open Settings", action: action)
        }
        .padding(12)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
    }
}
