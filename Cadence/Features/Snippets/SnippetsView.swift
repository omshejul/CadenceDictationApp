import SwiftUI

struct SnippetsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var trigger = ""
    @State private var expansion = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "Snippets",
                subtitle: "Expand a whole spoken phrase. Variables: {date}, {time}, {clipboard}, {cursor}.")
            HStack(alignment: .top) {
                TextField("Spoken trigger", text: $trigger)
                TextEditor(text: $expansion).frame(height: 64).border(.separator)
                Button("Add") { add() }.disabled(
                    trigger.trimmed.isEmpty || expansion.isEmpty || expansion.count > 4_000)
            }
            Text("\(expansion.count) / 4,000").font(.caption).foregroundStyle(.secondary)
            List(model.personalization.snippets) { snippet in
                HStack {
                    Text(snippet.trigger).fontWeight(.medium)
                    Image(systemName: "arrow.right")
                    Text(snippet.expansion).lineLimit(2)
                    Spacer()
                    Button("Duplicate") {
                        model.savePersonalization {
                            $0.snippets.append(
                                Snippet(
                                    id: UUID(), trigger: snippet.trigger + " copy",
                                    expansion: snippet.expansion, isEnabled: snippet.isEnabled))
                        }
                    }
                    Button("Delete", role: .destructive) {
                        model.savePersonalization { $0.snippets.removeAll { $0.id == snippet.id } }
                    }
                }
            }
            .overlay {
                if model.personalization.snippets.isEmpty {
                    ContentUnavailableView("No snippets yet", systemImage: "text.badge.plus")
                }
            }
        }
    }

    private func add() {
        model.savePersonalization {
            $0.snippets.append(
                Snippet(id: UUID(), trigger: trigger.trimmed, expansion: expansion, isEnabled: true))
        }
        trigger = ""
        expansion = ""
    }
}
