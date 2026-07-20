import SwiftUI

struct SnippetsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var trigger = ""
    @State private var expansion = ""
    @State private var search = ""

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
            if !trigger.trimmed.isEmpty, !expansion.isEmpty {
                GroupBox("Preview") {
                    Text(preview).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
                }
            }
            HStack {
                Button("Import…") { model.importPersonalization() }
                Button("Export…") { model.exportPersonalization() }
                Text("Archives include both snippets and dictionary entries.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            TextField("Search snippets", text: $search).textFieldStyle(.roundedBorder)
            List(filteredSnippets) { snippet in
                HStack {
                    Toggle("", isOn: enabledBinding(snippet)).labelsHidden()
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

    private var filteredSnippets: [Snippet] {
        model.personalization.snippets.filter {
            search.isEmpty || $0.trigger.localizedCaseInsensitiveContains(search)
                || $0.expansion.localizedCaseInsensitiveContains(search)
        }
        .sorted { $0.trigger.localizedCaseInsensitiveCompare($1.trigger) == .orderedAscending }
    }

    private var preview: String {
        PersonalizationEngine.apply(
            trigger.trimmed,
            snapshot: PersonalizationSnapshot(snippets: [
                Snippet(
                    id: UUID(), trigger: trigger.trimmed, expansion: expansion, isEnabled: true)
            ]),
            clipboard: "{clipboard}", cursor: "{cursor}")
    }

    private func enabledBinding(_ snippet: Snippet) -> Binding<Bool> {
        Binding(
            get: { snippet.isEnabled },
            set: { enabled in
                model.savePersonalization { snapshot in
                    if let index = snapshot.snippets.firstIndex(where: { $0.id == snippet.id }) {
                        snapshot.snippets[index].isEnabled = enabled
                    }
                }
            })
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
