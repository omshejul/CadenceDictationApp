import SwiftUI

struct DictionaryView: View {
    @EnvironmentObject private var model: AppModel
    @State private var spoken = ""
    @State private var output = ""
    @State private var search = ""
    @State private var sortAscending = true

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "Dictionary",
                subtitle: "Teach Cadence names and technical terms. Matching ignores case.")
            if !model.dictionarySuggestions.isEmpty {
                GroupBox("Suggested from repeated corrections") {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(model.dictionarySuggestions) { suggestion in
                            HStack {
                                Text(suggestion.spokenForm)
                                Image(systemName: "arrow.right")
                                Text(suggestion.desiredOutput).fontWeight(.medium)
                                Text("\(suggestion.observationCount) corrections")
                                    .font(.caption).foregroundStyle(.secondary)
                                Spacer()
                                Button("Add") { model.acceptDictionarySuggestion(suggestion) }
                                    .buttonStyle(.borderedProminent)
                                Button("Dismiss") { model.dismissDictionarySuggestion(suggestion) }
                            }
                        }
                    }
                }
            }
            HStack {
                TextField("Spoken form", text: $spoken)
                TextField("Desired output", text: $output)
                Button("Add") { add() }.disabled(spoken.trimmed.isEmpty || output.trimmed.isEmpty)
            }
            HStack {
                Button("Import…") { model.importPersonalization() }
                Button("Export…") { model.exportPersonalization() }
                Text("Archives include both dictionary entries and snippets.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                TextField("Search dictionary", text: $search).textFieldStyle(.roundedBorder)
                Picker("Sort", selection: $sortAscending) {
                    Text("A–Z").tag(true)
                    Text("Z–A").tag(false)
                }
                .frame(width: 120)
            }
            List(filtered) { entry in
                HStack {
                    Toggle("", isOn: binding(entry)).labelsHidden()
                    TextField("Spoken form", text: textBinding(entry, \.spokenForm))
                    Image(systemName: "arrow.right")
                    TextField("Desired output", text: textBinding(entry, \.output)).fontWeight(.medium)
                    Spacer()
                    Button("Delete", systemImage: "trash", role: .destructive) { remove(entry.id) }
                        .labelStyle(.iconOnly)
                }
            }
            .overlay {
                if filtered.isEmpty {
                    ContentUnavailableView("No matching terms", systemImage: "text.book.closed")
                }
            }
        }
    }

    private var filtered: [DictionaryEntry] {
        model.personalization.dictionary.filter {
            search.isEmpty || $0.spokenForm.localizedCaseInsensitiveContains(search)
                || $0.output.localizedCaseInsensitiveContains(search)
        }
        .sorted {
            let order = $0.spokenForm.localizedCaseInsensitiveCompare($1.spokenForm)
            return sortAscending ? order == .orderedAscending : order == .orderedDescending
        }
    }
    private func add() {
        model.savePersonalization {
            $0.dictionary.append(
                DictionaryEntry(
                    id: UUID(), spokenForm: spoken.trimmed, output: output.trimmed, isEnabled: true))
        }
        spoken = ""
        output = ""
    }
    private func remove(_ id: UUID) { model.savePersonalization { $0.dictionary.removeAll { $0.id == id } } }
    private func binding(_ entry: DictionaryEntry) -> Binding<Bool> {
        Binding(
            get: { entry.isEnabled },
            set: { value in
                model.savePersonalization { snapshot in
                    if let index = snapshot.dictionary.firstIndex(where: { $0.id == entry.id }) {
                        snapshot.dictionary[index].isEnabled = value
                    }
                }
            })
    }
    private func textBinding(
        _ entry: DictionaryEntry, _ keyPath: WritableKeyPath<DictionaryEntry, String>
    ) -> Binding<String> {
        Binding(
            get: { entry[keyPath: keyPath] },
            set: { value in
                model.savePersonalization { snapshot in
                    if let index = snapshot.dictionary.firstIndex(where: { $0.id == entry.id }) {
                        snapshot.dictionary[index][keyPath: keyPath] = String(value.prefix(1_000))
                    }
                }
            })
    }
}
