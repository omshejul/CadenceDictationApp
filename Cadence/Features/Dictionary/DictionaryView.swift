import SwiftUI

struct DictionaryView: View {
    @EnvironmentObject private var model: AppModel
    @State private var spoken = ""
    @State private var output = ""
    @State private var search = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "Dictionary",
                subtitle: "Teach Cadence names and technical terms. Matching ignores case.")
            HStack {
                TextField("Spoken form", text: $spoken)
                TextField("Desired output", text: $output)
                Button("Add") { add() }.disabled(spoken.trimmed.isEmpty || output.trimmed.isEmpty)
            }
            TextField("Search dictionary", text: $search).textFieldStyle(.roundedBorder)
            List(filtered) { entry in
                HStack {
                    Toggle("", isOn: binding(entry)).labelsHidden()
                    Text(entry.spokenForm)
                    Image(systemName: "arrow.right")
                    Text(entry.output).fontWeight(.medium)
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
}

extension String { var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) } }
