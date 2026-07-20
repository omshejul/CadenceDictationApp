import AppKit
import SwiftUI

struct HistoryView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "History")
            TextField("Search transcripts", text: $model.historySearch)
                .textFieldStyle(.roundedBorder)
                .onSubmit { model.searchHistory() }
                .accessibilityIdentifier("historySearch")
                .frame(maxWidth: 420)
            if model.history.isEmpty {
                ContentUnavailableView("No dictations yet", systemImage: "clock")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(model.history) { session in HistoryRow(session: session) }
                    .listStyle(.inset)
            }
        }
        .task { await model.refreshAll() }
    }
}

private struct HistoryRow: View {
    @EnvironmentObject private var model: AppModel
    let session: DictationSession

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(session.finalText ?? session.rawText ?? "No retained text")
                .lineLimit(4)
                .textSelection(.enabled)
            HStack(spacing: 10) {
                Text(session.createdAt, format: .dateTime.month().day().hour().minute())
                Text("\(session.wordCount) words")
                Spacer()
                Menu("Actions", systemImage: "ellipsis") {
                    Button("Copy") { copy() }
                    Button("Paste Again") { model.pasteAgain(session) }
                    Divider()
                    Button("Delete", role: .destructive) { model.deleteHistory(session.id) }
                }
                .labelStyle(.iconOnly)
                .menuStyle(.borderlessButton)
                .fixedSize()
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
    }

    private func copy() {
        guard let text = session.finalText ?? session.rawText else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
