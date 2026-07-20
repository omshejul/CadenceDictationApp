import AppKit
import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            SectionHeader(title: "Dictate", subtitle: "Hold Fn, speak, then release to paste.")
            Button(dictationActionTitle, systemImage: dictationIcon) { model.performDictationAction() }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            Label(model.statusMessage, systemImage: statusIcon)
                .foregroundStyle(.secondary)
                .accessibilityLabel("Dictation status: \(model.statusMessage)")

            if let latest = model.history.first,
                let text = latest.finalText ?? latest.rawText
            {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Last transcript").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Text(text).lineLimit(4).textSelection(.enabled)
                    Button("Copy") { copy(text) }
                }
                .padding(14)
                .frame(maxWidth: 560, alignment: .leading)
                .background(CadenceTheme.controlSurface, in: RoundedRectangle(cornerRadius: 12))
            }

            if let recovery = model.recoveryItems.first {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Paste needs attention", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text(recovery.text).lineLimit(3).textSelection(.enabled)
                    HStack {
                        Button("Retry") { model.retryRecovery(recovery) }
                        Button("Copy") { copy(recovery.text) }
                    }
                }
                .padding(14)
                .frame(maxWidth: 560, alignment: .leading)
                .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
            }
            Spacer()
        }
    }

    private var statusIcon: String {
        switch model.dictationState {
        case .fatalFailure: "xmark.octagon"
        case .recoverableFailure: "exclamationmark.triangle"
        case .noSpeech: "waveform.slash"
        case .succeeded: "checkmark.circle"
        default: "waveform"
        }
    }
    private var dictationIcon: String {
        if model.dictationState.isListening { return "stop.fill" }
        if model.dictationState.isActive { return "xmark" }
        return "mic.fill"
    }
    private var dictationActionTitle: String {
        if model.dictationState.isListening { return "Stop Dictation" }
        if model.dictationState.isActive { return "Cancel Dictation" }
        return "Start Dictation"
    }
    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
