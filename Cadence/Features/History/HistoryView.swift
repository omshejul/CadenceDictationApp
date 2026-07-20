import AppKit
import SwiftUI

struct HistoryView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "History", subtitle: "Stored locally according to your retention setting.")
            TextField("Search transcripts", text: $model.historySearch)
                .textFieldStyle(.roundedBorder)
                .onSubmit { model.searchHistory() }
                .accessibilityIdentifier("historySearch")
            if model.history.isEmpty {
                ContentUnavailableView(
                    "No dictations yet", systemImage: "clock",
                    description: Text("Completed dictations appear here when history is enabled.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(model.history) { session in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(session.finalText ?? session.rawText ?? "No retained text").lineLimit(3)
                            .textSelection(.enabled)
                        HStack {
                            Text(session.createdAt, style: .date)
                            Text(session.createdAt, style: .time)
                            Text("\(session.wordCount) words")
                            Text(session.appCategory.title)
                            Spacer()
                            Button("Copy", systemImage: "doc.on.doc") { copy(session) }.labelStyle(.iconOnly)
                            Button("Delete", systemImage: "trash", role: .destructive) {
                                model.deleteHistory(session.id)
                            }.labelStyle(.iconOnly)
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                }
                .listStyle(.inset)
            }
        }
        .task { await model.refreshAll() }
    }

    private func copy(_ session: DictationSession) {
        guard let text = session.finalText ?? session.rawText else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
