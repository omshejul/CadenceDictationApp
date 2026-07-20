import SwiftUI

struct StylesView: View {
    @EnvironmentObject private var model: AppModel
    @State private var bundleID = ""
    @State private var overrideCategory = AppCategory.other

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "Styles", subtitle: "Set category-specific tone without changing facts or intent.")
            HStack {
                TextField("App bundle ID (for example com.apple.mail)", text: $bundleID)
                Picker("Category", selection: $overrideCategory) {
                    ForEach(AppCategory.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Button("Add App Override") { addOverride() }.disabled(bundleID.trimmed.isEmpty)
            }
            List {
                ForEach(model.personalization.styles) { style in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(style.bundleID ?? style.category.title).font(.headline)
                            if style.bundleID != nil {
                                Text("App override · \(style.category.title)")
                                    .font(.caption).foregroundStyle(.secondary)
                                Spacer()
                                Button("Delete", role: .destructive) {
                                    model.savePersonalization { $0.styles.removeAll { $0.id == style.id } }
                                }
                            }
                        }
                        HStack {
                            TextField("Tone", text: binding(style, \.tone))
                            TextField("Punctuation", text: binding(style, \.punctuation))
                        }
                        TextField("Custom instructions", text: binding(style, \.customInstructions))
                    }
                    .padding(.vertical, 6)
                }
            }
        }
    }

    private func addOverride() {
        let normalized = bundleID.trimmed
        guard !model.personalization.styles.contains(where: { $0.bundleID == normalized }) else {
            model.statusMessage = "An override for that app already exists."
            return
        }
        model.savePersonalization {
            $0.styles.append(
                StyleProfile(
                    id: UUID(), category: overrideCategory, bundleID: normalized,
                    tone: "Neutral", punctuation: "Standard", customInstructions: ""))
        }
        bundleID = ""
    }

    private func binding(_ style: StyleProfile, _ keyPath: WritableKeyPath<StyleProfile, String>) -> Binding<
        String
    > {
        Binding(
            get: { style[keyPath: keyPath] },
            set: { value in
                model.savePersonalization { snapshot in
                    if let index = snapshot.styles.firstIndex(where: { $0.id == style.id }) {
                        snapshot.styles[index][keyPath: keyPath] = String(
                            value.prefix(keyPath == \.customInstructions ? 1_000 : 100))
                    }
                }
            })
    }
}
