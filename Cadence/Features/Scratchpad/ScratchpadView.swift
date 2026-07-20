import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ScratchpadView: View {
    @EnvironmentObject private var model: AppModel
    @State private var selection: UUID?
    @State private var search = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionHeader(
                    title: "Scratchpad",
                    subtitle: "Local, auto-saved plain text with Markdown-friendly formatting.")
                Spacer()
                TextField("Search", text: $search).textFieldStyle(.roundedBorder).frame(width: 190)
                Button("New Tab", systemImage: "plus") { add() }
            }
            HSplitView {
                List(selection: $selection) {
                    ForEach(filteredDocuments) { document in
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
                            Button("Copy") { copy(index) }
                            Button("Export…") { export(index) }
                            Button("Duplicate") { duplicate(index) }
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
    private var filteredDocuments: [ScratchpadDocument] {
        model.personalization.scratchpads.filter {
            search.isEmpty || $0.title.localizedCaseInsensitiveContains(search)
                || $0.content.localizedCaseInsensitiveContains(search)
        }
    }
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
    private func duplicate(_ index: Int) {
        let source = model.personalization.scratchpads[index]
        let document = ScratchpadDocument(
            id: UUID(), title: source.title + " Copy", content: source.content, updatedAt: Date())
        model.savePersonalization { $0.scratchpads.append(document) }
        selection = document.id
    }
    private func copy(_ index: Int) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(model.personalization.scratchpads[index].content, forType: .string)
    }
    private func export(_ index: Int) {
        let document = model.personalization.scratchpads[index]
        let panel = NSSavePanel()
        panel.title = "Export Scratchpad"
        panel.nameFieldStringValue = document.title.trimmed.isEmpty ? "Scratchpad.md" : "\(document.title).md"
        panel.allowedContentTypes = [.plainText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? document.content.write(to: url, atomically: true, encoding: .utf8)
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
