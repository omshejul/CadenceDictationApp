import SwiftUI

struct TransformsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var name = ""
    @State private var instruction = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "Transforms",
                subtitle: "Rewrite selected text with an inspectable before-and-after result.")
            HStack {
                TextField("Name", text: $name)
                TextField("Instruction", text: $instruction)
                Button("Add") { add() }
                    .disabled(
                        name.trimmed.isEmpty || instruction.trimmed.isEmpty
                            || model.personalization.transforms.count >= 8)
            }
            Text("Up to eight custom transforms are supported.").font(.caption).foregroundStyle(.secondary)
            List(model.personalization.transforms) { transform in
                HStack {
                    Toggle(
                        "",
                        isOn: Binding(
                            get: { transform.isEnabled },
                            set: { value in
                                model.savePersonalization { snapshot in
                                    if let index = snapshot.transforms.firstIndex(where: {
                                        $0.id == transform.id
                                    }) {
                                        snapshot.transforms[index].isEnabled = value
                                    }
                                }
                            })
                    ).labelsHidden()
                    VStack(alignment: .leading) {
                        Text(transform.name).fontWeight(.medium)
                        Text(transform.instruction).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Delete", role: .destructive) {
                        model.savePersonalization { $0.transforms.removeAll { $0.id == transform.id } }
                    }
                }
            }
        }
    }

    private func add() {
        model.savePersonalization {
            $0.transforms.append(
                TransformPreset(
                    id: UUID(), name: name.trimmed, instruction: instruction.trimmed, isEnabled: true))
        }
        name = ""
        instruction = ""
    }
}
