import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var model: AppModel

    private var usage: UsageSummary { UsageSummary(sessions: model.history) }

    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            VStack(alignment: .leading, spacing: 20) {
                shortcutCard
                HistoryPanel()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            UsageCard(summary: usage)
                .frame(width: 220)
        }
        .task { await model.refreshAll() }
    }

    private var shortcutCard: some View {
        VStack(spacing: 12) {
            HStack(spacing: 18) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Start dictating")
                        .font(.title2.weight(.semibold))
                    HStack(spacing: 10) {
                        Text(model.pushToTalkBinding.title)
                            .font(.system(.body, design: .rounded, weight: .semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(.white, in: RoundedRectangle(cornerRadius: 8))
                            .overlay {
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(CadenceTheme.hairline)
                            }
                        Text("Hold, speak, then release to paste")
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer(minLength: 12)

                VStack(alignment: .trailing, spacing: 9) {
                    Button(dictationActionTitle, systemImage: dictationIcon) {
                        model.performDictationAction()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)

                    Label(model.statusMessage, systemImage: statusIcon)
                        .font(.caption)
                        .foregroundStyle(statusColor)
                        .lineLimit(1)
                        .accessibilityLabel("Dictation status: \(model.statusMessage)")
                }
            }

            if let recovery = model.recoveryItems.first {
                Divider()
                HStack(spacing: 8) {
                    Label("Paste needs attention", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Spacer()
                    Button("Retry") { model.retryRecovery(recovery) }
                        .buttonStyle(.link)
                }
                .font(.caption)
            }
        }
        .padding(20)
        .background(CadenceTheme.controlSurface, in: RoundedRectangle(cornerRadius: 16))
        .accessibilityIdentifier("dictationShortcut")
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

    private var statusColor: Color {
        switch model.dictationState {
        case .fatalFailure, .recoverableFailure, .noSpeech: .orange
        case .succeeded: .green
        default: .gray
        }
    }

    private var dictationIcon: String {
        if model.dictationState.isListening { return "stop.fill" }
        if model.dictationState.isActive { return "xmark" }
        return "mic.fill"
    }

    private var dictationActionTitle: String {
        if model.dictationState.isListening { return "Stop" }
        if model.dictationState.isActive { return "Cancel" }
        return "Start"
    }
}

struct UsageSummary: Equatable {
    let totalWords: Int
    let averageWordsPerMinute: Int
    let activeDays: Int

    init(sessions: [DictationSession], calendar: Calendar = .current) {
        let spokenSessions = sessions.filter { $0.wordCount > 0 }
        totalWords = spokenSessions.reduce(0) { $0 + $1.wordCount }
        let duration = spokenSessions.reduce(0) { $0 + max($1.durationSeconds, 0) }
        averageWordsPerMinute =
            duration > 0
            ? Int((Double(totalWords) * 60 / duration).rounded())
            : 0
        activeDays = Set(spokenSessions.map { calendar.startOfDay(for: $0.createdAt) }).count
    }
}

private struct UsageCard: View {
    let summary: UsageSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Usage")
                .font(.headline)
                .padding(.bottom, 22)

            UsageStat(value: summary.totalWords.formatted(), label: "total words")
            UsageStat(value: summary.averageWordsPerMinute.formatted(), label: "wpm")
            UsageStat(value: summary.activeDays.formatted(), label: summary.activeDays == 1 ? "day" : "days")

            Spacer()
        }
        .padding(20)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .background(CadenceTheme.controlSurface, in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("usageSummary")
    }
}

private struct UsageStat: View {
    let value: String
    let label: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Text(value)
                .font(.system(size: 28, weight: .medium, design: .rounded))
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.bottom, 18)
    }
}
