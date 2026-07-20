import SwiftUI

struct SnippetsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var trigger = ""
    @State private var expansion = ""
    @State private var search = ""
    @State private var approvedCategories: Set<AppCategory> = []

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
            if SecretLikeDetector.containsSecretLikeValue(expansion) {
                secretApprovalEditor(selection: $approvedCategories)
            }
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
                    if SecretLikeDetector.containsSecretLikeValue(snippet.expansion) {
                        Menu("Approved Apps") {
                            ForEach(AppCategory.allCases, id: \.self) { category in
                                Toggle(category.title, isOn: secretCategoryBinding(snippet, category))
                            }
                        }
                        .help("A checked category confirms first use of this secret-like expansion.")
                    }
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
                    id: UUID(), trigger: trigger.trimmed, expansion: expansion, isEnabled: true,
                    approvedSecretCategories: Set(AppCategory.allCases))
            ]),
            clipboard: "{clipboard}", cursor: "{cursor}", appCategory: .other)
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
            $0.snippets[$0.snippets.count - 1].approvedSecretCategories = approvedCategories
        }
        trigger = ""
        expansion = ""
        approvedCategories = []
    }

    private func secretApprovalEditor(selection: Binding<Set<AppCategory>>) -> some View {
        GroupBox("Secret-like expansion") {
            VStack(alignment: .leading, spacing: 8) {
                Label(
                    "Cadence will not expand this snippet until you approve its destination category.",
                    systemImage: "lock.trianglebadge.exclamationmark"
                )
                .foregroundStyle(.orange)
                Text("Checking a category confirms first use there. You can revoke it at any time.")
                    .font(.caption).foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(AppCategory.allCases, id: \.self) { category in
                        Toggle(
                            category.title,
                            isOn: Binding(
                                get: { selection.wrappedValue.contains(category) },
                                set: { enabled in
                                    if enabled {
                                        selection.wrappedValue.insert(category)
                                    } else {
                                        selection.wrappedValue.remove(category)
                                    }
                                }
                            ))
                    }
                }
            }
        }
    }

    private func secretCategoryBinding(_ snippet: Snippet, _ category: AppCategory) -> Binding<Bool> {
        Binding(
            get: { snippet.approvedSecretCategories.contains(category) },
            set: { enabled in
                model.savePersonalization { snapshot in
                    guard let index = snapshot.snippets.firstIndex(where: { $0.id == snippet.id }) else {
                        return
                    }
                    if enabled {
                        snapshot.snippets[index].approvedSecretCategories.insert(category)
                    } else {
                        snapshot.snippets[index].approvedSecretCategories.remove(category)
                    }
                }
            })
    }
}
