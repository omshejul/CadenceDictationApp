import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var replacementKey = ""
    @State private var keyStatus = "Saved keys are never shown."
    @State private var showRetentionConfirmation = false
    @State private var pendingRetention = RetentionPolicy.keep
    @State private var showReplacementKey = false
    @State private var showResetConfirmation = false

    var body: some View {
        Form {
            Section("General") {
                Toggle(
                    "Launch Cadence at login",
                    isOn: Binding(
                        get: { model.launchAtLogin },
                        set: { model.setLaunchAtLogin($0) }))
                Text("Cadence remains a menu-bar app and opens the Hub only when requested.")
                    .foregroundStyle(.secondary)
            }
            Section("Dictation") {
                Picker(
                    "Push-to-talk",
                    selection: Binding(
                        get: { model.pushToTalkBinding },
                        set: { model.selectPushToTalk($0) })
                ) {
                    ForEach(PushToTalkBinding.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Text(
                    model.shortcutMessage.isEmpty
                        ? "Hands-free: \(model.pushToTalkBinding.handsFreeTitle). Command Mode: Control + Option + Command + T. Scratchpad: Control + Option + Command + S."
                        : model.shortcutMessage
                )
                .foregroundStyle(.secondary)
                Picker("Microphone", selection: $model.selectedAudioDeviceID) {
                    Text("System Default").tag(String?.none)
                    ForEach(model.audioDevices) { device in
                        Text(device.name).tag(Optional(device.id))
                    }
                }
                HStack {
                    Button("Refresh Microphones") { model.refreshAudioDevices() }
                    Text("Selection is applied to the next dictation.").foregroundStyle(.secondary)
                }
                Picker("Language", selection: $model.selectedLanguage) {
                    Text("Auto-detect").tag("auto")
                    Text("English").tag("en")
                    Text("Hindi").tag("hi")
                    Text("Spanish").tag("es")
                    Text("French").tag("fr")
                    Text("German").tag("de")
                }
                Text(
                    "Auto-detect is convenient for mixed use; choosing a language is usually more accurate for short or noisy dictation."
                )
                .foregroundStyle(.secondary)
                Picker("Cleanup", selection: $model.cleanupMode) {
                    ForEach(CleanupMode.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                }
                Toggle("Context awareness", isOn: $model.contextEnabled)
            }
            Section("OpenAI API key") {
                if showReplacementKey {
                    TextField("Replacement key", text: $replacementKey)
                } else {
                    SecureField("Replacement key", text: $replacementKey)
                }
                HStack {
                    Toggle("Show", isOn: $showReplacementKey).toggleStyle(.button)
                    Button("Validate and Replace") { validate() }.disabled(replacementKey.trimmed.isEmpty)
                    Button("Remove", role: .destructive) {
                        Task {
                            try? await model.removeKey()
                            keyStatus = "Key removed"
                        }
                    }
                    Text(keyStatus).foregroundStyle(.secondary)
                }
            }
            Section("Data and Privacy") {
                Picker(
                    "History retention",
                    selection: Binding(
                        get: { model.retentionPolicy },
                        set: { value in
                            if value == .keep {
                                model.applyRetention(value)
                            } else {
                                pendingRetention = value
                                showRetentionConfirmation = true
                            }
                        })
                ) {
                    Text("Keep until deleted").tag(RetentionPolicy.keep)
                    Text("Delete after 24 hours").tag(RetentionPolicy.twentyFourHours)
                    Text("Never keep history").tag(RetentionPolicy.never)
                }
                Text(
                    "Telemetry is off. Cadence never includes transcripts, context, clipboard content, snippets, or dictionary values in diagnostics."
                )
                .foregroundStyle(.secondary)
            }
            Section("Permissions") {
                LabeledContent(
                    "Microphone", value: PermissionCenter.hasMicrophoneAccess ? "Allowed" : "Needs attention")
                LabeledContent(
                    "Accessibility",
                    value: PermissionCenter.hasAccessibilityAccess ? "Allowed" : "Needs attention")
                Button("Open Accessibility Settings") { PermissionCenter.requestAccessibilityPrompt() }
            }
            Section("Advanced") {
                Button("Export Redacted Diagnostics…") { model.exportDiagnostics() }
                Button("Repair Local Database") { model.repairLocalData() }
                Button("Reset Local Content…", role: .destructive) { showResetConfirmation = true }
                Text(
                    "The report contains compatibility and count metadata only. It excludes transcripts, context, clipboard data, filenames, window titles, API keys, and personalization values."
                )
                .foregroundStyle(.secondary)
                if !model.utilityMessage.isEmpty {
                    Text(model.utilityMessage).foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .confirmationDialog("Change retention?", isPresented: $showRetentionConfirmation) {
            Button("Apply and delete affected local history", role: .destructive) {
                model.applyRetention(pendingRetention)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                "A stricter policy immediately deletes local transcript content outside the new retention window."
            )
        }
        .confirmationDialog("Reset all local content?", isPresented: $showResetConfirmation) {
            Button("Delete Local Content", role: .destructive) { model.resetLocalContent() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                "This deletes history, Recovery, dictionary, and snippets, and restores styles, transforms, and Scratchpad defaults. Your Keychain API key is kept."
            )
        }
    }

    private func validate() {
        Task {
            do {
                try await model.validateAndSaveKey(replacementKey)
                replacementKey = ""
                keyStatus = "Key saved"
            } catch let error as CadenceError { keyStatus = error.recoverySuggestion } catch {
                keyStatus = "Validation failed"
            }
        }
    }
}
