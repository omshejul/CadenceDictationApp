import AppKit
import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            SectionHeader(
                title: "Home",
                subtitle: "Speak anywhere. Your completed words always have a safe destination.")
            HStack(spacing: 16) {
                Button(
                    model.dictationState.isListening ? "Stop Dictation" : "Start Dictation",
                    systemImage: model.dictationState.isListening ? "stop.fill" : "mic.fill"
                ) {
                    model.dictationState.isListening ? model.stopDictation() : model.startDictation()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                Button("Cancel", systemImage: "xmark") { model.cancelDictation() }
                    .disabled(model.dictationState == .idle)
            }
            Label(model.statusMessage, systemImage: statusIcon)
                .font(.headline)
                .accessibilityLabel("Dictation status: \(model.statusMessage)")
            Divider()
            HStack(spacing: 28) {
                metric("Today", value: wordsToday)
                metric("Recovered", value: model.recoveryItems.count)
                metric("History", value: model.history.count)
            }
            Divider()
            Text("Recovery").font(.title2.weight(.semibold))
            if model.recoveryItems.isEmpty {
                ContentUnavailableView(
                    "No words need recovery", systemImage: "checkmark.shield",
                    description: Text("If an app rejects an insertion, the completed text appears here."))
            } else {
                ForEach(model.recoveryItems) { item in
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.text).lineLimit(2).textSelection(.enabled)
                            Text(item.reason.rawValue).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Copy") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(item.text, forType: .string)
                        }
                        Button("Retry") { model.retryRecovery(item) }
                        Button("Delete", role: .destructive) { model.deleteRecovery(item.id) }
                    }
                    .padding(.vertical, 6)
                }
            }
            Spacer()
        }
    }

    private var wordsToday: Int {
        model.history.filter { Calendar.current.isDateInToday($0.createdAt) }.reduce(0) { $0 + $1.wordCount }
    }
    private var statusIcon: String {
        switch model.dictationState {
        case .fatalFailure: "xmark.octagon"
        case .recoverableFailure: "exclamationmark.triangle"
        case .succeeded: "checkmark.circle"
        default: "waveform"
        }
    }
    private func metric(_ title: String, value: Int) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value.formatted()).font(.system(size: 28, weight: .semibold, design: .rounded))
            Text(title).foregroundStyle(.secondary)
        }
    }
}
