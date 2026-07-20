import SwiftUI

struct ScratchpadView: View {
    @EnvironmentObject private var model: AppModel
    @State private var selection: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionHeader(
                    title: "Scratchpad",
                    subtitle: "Local, auto-saved plain text with Markdown-friendly formatting.")
                Spacer()
                Button("New Tab", systemImage: "plus") { add() }
            }
            HSplitView {
                List(selection: $selection) {
                    ForEach(model.personalization.scratchpads) { document in
                        Text(document.title).tag(document.id)
                    }
                }
                .frame(minWidth: 170, maxWidth: 230)
                if let index = selectedIndex {
                    VStack(alignment: .leading) {
                        TextField("Title", text: titleBinding(index)).font(.title2.weight(.semibold))
                        TextEditor(text: contentBinding(index)).font(.body.monospaced()).accessibilityLabel(
                            "Scratchpad content")
                        HStack {
                            Text("Saved locally").font(.caption).foregroundStyle(.secondary)
                            Spacer()
                            Button("Delete", role: .destructive) { delete(index) }
                        }
                    }
                    .padding(.leading, 12)
                } else {
                    ContentUnavailableView("Select a scratchpad", systemImage: "square.and.pencil")
                }
            }
        }
        .onAppear { selection = selection ?? model.personalization.scratchpads.first?.id }
    }

    private var selectedIndex: Int? { model.personalization.scratchpads.firstIndex { $0.id == selection } }
    private func add() {
        let document = ScratchpadDocument(id: UUID(), title: "Untitled", content: "", updatedAt: Date())
        model.savePersonalization { $0.scratchpads.append(document) }
        selection = document.id
    }
    private func delete(_ index: Int) {
        let id = model.personalization.scratchpads[index].id
        model.savePersonalization { $0.scratchpads.removeAll { $0.id == id } }
        selection = model.personalization.scratchpads.first?.id
    }
    private func titleBinding(_ index: Int) -> Binding<String> {
        Binding(
            get: { model.personalization.scratchpads[index].title },
            set: { value in
                model.savePersonalization {
                    $0.scratchpads[index].title = value
                    $0.scratchpads[index].updatedAt = Date()
                }
            })
    }
    private func contentBinding(_ index: Int) -> Binding<String> {
        Binding(
            get: { model.personalization.scratchpads[index].content },
            set: { value in
                model.savePersonalization {
                    $0.scratchpads[index].content = value
                    $0.scratchpads[index].updatedAt = Date()
                }
            })
    }
}
