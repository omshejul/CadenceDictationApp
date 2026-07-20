import AppKit
import SwiftUI

struct HistoryPanel: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Text("History")
                    .font(.title3.weight(.semibold))
                Spacer()
                TextField("Search history", text: $model.historySearch)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { model.searchHistory() }
                    .accessibilityIdentifier("historySearch")
                    .frame(width: 220)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)

            Divider()

            if model.history.isEmpty {
                ContentUnavailableView("No dictations yet", systemImage: "clock")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(model.history) { session in
                            HistoryRow(session: session)
                            if session.id != model.history.last?.id { Divider() }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.white, in: RoundedRectangle(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .stroke(CadenceTheme.hairline)
        }
    }
}

private struct HistoryRow: View {
    @EnvironmentObject private var model: AppModel
    let session: DictationSession

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(session.createdAt, format: .dateTime.hour().minute())
                if !Calendar.current.isDateInToday(session.createdAt) {
                    Text(session.createdAt, format: .dateTime.month(.abbreviated).day())
                        .font(.caption)
                }
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            .frame(width: 66, alignment: .leading)

            Text(session.finalText ?? session.rawText ?? "No retained text")
                .lineLimit(3)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)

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
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    private func copy() {
        guard let text = session.finalText ?? session.rawText else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
