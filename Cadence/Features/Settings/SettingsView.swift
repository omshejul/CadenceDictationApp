import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var replacementKey = ""
    @State private var keyStatus = "Saved keys are never shown."
    @State private var showRetentionConfirmation = false
    @State private var pendingRetention = RetentionPolicy.keep

    var body: some View {
        Form {
            Section("Dictation") {
                Picker("Language", selection: $model.selectedLanguage) {
                    Text("English").tag("en")
                    Text("Hindi").tag("hi")
                    Text("Spanish").tag("es")
                    Text("French").tag("fr")
                    Text("German").tag("de")
                }
                Picker("Cleanup", selection: $model.cleanupMode) {
                    ForEach(CleanupMode.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                }
                Toggle("Context awareness", isOn: $model.contextEnabled)
                Text("Hold Fn for push-to-talk. Fn+Space toggles hands-free.").foregroundStyle(.secondary)
            }
            Section("OpenAI API key") {
                SecureField("Replacement key", text: $replacementKey)
                HStack {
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
