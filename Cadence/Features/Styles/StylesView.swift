import SwiftUI

struct StylesView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "Styles", subtitle: "Set category-specific tone without changing facts or intent.")
            List {
                ForEach(model.personalization.styles) { style in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(style.category.title).font(.headline)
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
