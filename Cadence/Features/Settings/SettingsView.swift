import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var replacementKey = ""
    @State private var keyStatus = ""
    @State private var showRetentionConfirmation = false
    @State private var showHistoryDeletionConfirmation = false
    @State private var pendingRetention = RetentionPolicy.keep

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Settings")
                .font(.title2.weight(.semibold))
                .padding(.bottom, 10)
            Form {
                Section("Dictation") {
                    Picker(
                        "Shortcut",
                        selection: Binding(
                            get: { model.pushToTalkBinding },
                            set: { model.selectPushToTalk($0) })
                    ) {
                        ForEach(PushToTalkBinding.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    Picker("Microphone", selection: $model.selectedAudioDeviceID) {
                        Text(model.automaticMicrophoneLabel).tag(String?.none)
                        ForEach(model.audioDevices.filter { !$0.isBuiltIn }) { device in
                            Text(device.name).tag(Optional(device.id))
                        }
                    }
                    Picker("Language", selection: $model.selectedLanguage) {
                        Text("Auto-detect").tag("auto")
                        Text("English").tag("en")
                        Text("Hindi").tag("hi")
                        Text("Spanish").tag("es")
                        Text("French").tag("fr")
                        Text("German").tag("de")
                    }
                    Toggle("Post-process with Luna", isOn: $model.postProcessingEnabled)
                    Picker("Cleanup style", selection: $model.cleanupMode) {
                        ForEach(CleanupMode.allCases, id: \.self) {
                            Text($0.rawValue.capitalized).tag($0)
                        }
                    }
                    .disabled(!model.postProcessingEnabled)
                    if model.postProcessingEnabled {
                        Toggle("Use app context", isOn: $model.contextEnabled)
                    }
                }

                Section("OpenAI") {
                    SecureField("API key", text: $replacementKey)
                    HStack {
                        Button("Save Key") { validate() }.disabled(replacementKey.trimmed.isEmpty)
                        Button("Remove", role: .destructive) { removeKey() }
                        if !keyStatus.isEmpty { Text(keyStatus).foregroundStyle(.secondary) }
                    }
                }

                Section("App") {
                    Picker(
                        "History",
                        selection: Binding(
                            get: { model.retentionPolicy },
                            set: { requestRetention($0) })
                    ) {
                        Text("Keep until deleted").tag(RetentionPolicy.keep)
                        Text("Delete after 24 hours").tag(RetentionPolicy.twentyFourHours)
                        Text("Don't keep").tag(RetentionPolicy.never)
                    }
                    Button("Delete History and API Usage", role: .destructive) {
                        showHistoryDeletionConfirmation = true
                    }
                }

                Section("Permissions") {
                    LabeledContent(
                        "Microphone",
                        value: PermissionCenter.hasMicrophoneAccess ? "Allowed" : "Required")
                    LabeledContent(
                        "Accessibility",
                        value: PermissionCenter.hasAccessibilityAccess ? "Allowed" : "Required")
                    Button("Open Accessibility Settings") { PermissionCenter.openAccessibilitySettings() }
                }
            }
            .formStyle(.grouped)
        }
        .confirmationDialog("Change history retention?", isPresented: $showRetentionConfirmation) {
            Button("Apply", role: .destructive) { model.applyRetention(pendingRetention) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Existing transcript content outside the new retention window will be deleted.")
        }
        .alert("Delete history and API usage?", isPresented: $showHistoryDeletionConfirmation) {
            Button("Delete", role: .destructive) { model.deleteAllHistoryAndUsage() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                "This permanently deletes transcript history and resets the API cost total. Recovery is kept."
            )
        }
    }

    private func requestRetention(_ value: RetentionPolicy) {
        if value == .keep {
            model.applyRetention(value)
        } else {
            pendingRetention = value
            showRetentionConfirmation = true
        }
    }

    private func validate() {
        Task {
            do {
                try await model.validateAndSaveKey(replacementKey)
                replacementKey = ""
                keyStatus = "Saved"
            } catch let error as CadenceError {
                keyStatus = error.recoverySuggestion
            } catch {
                keyStatus = "Validation failed"
            }
        }
    }

    private func removeKey() {
        Task {
            try? await model.removeKey()
            keyStatus = "Removed"
        }
    }
}
