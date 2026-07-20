import AppKit
import SwiftUI

struct TransformsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var name = ""
    @State private var instruction = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "Transforms",
                subtitle: "Rewrite selected text or generate at the caret, then inspect before inserting.")
            Text(model.transformMessage).foregroundStyle(.secondary)
            if let proposal = model.transformProposal {
                GroupBox("Review \(proposal.name)") {
                    HSplitView {
                        proposalText(
                            "Before", proposal.original.isEmpty ? "Insert at caret" : proposal.original)
                        proposalText("After", proposal.transformed)
                    }
                    .frame(minHeight: 180)
                    if !proposal.original.isEmpty {
                        diffView(proposal)
                    }
                    HStack {
                        Button("Accept") { model.acceptTransform() }.buttonStyle(.borderedProminent)
                        Button("Copy Result") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(proposal.transformed, forType: .string)
                        }
                        Button("Retry") {
                            model.prepareTransform(
                                TransformPreset(
                                    id: proposal.id, name: proposal.name,
                                    instruction: proposal.instruction, isEnabled: true))
                        }
                        Button("Cancel", role: .cancel) { model.dismissTransform() }
                    }
                    .padding(.top, 8)
                }
            }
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
                    Button("Use on Selection") { model.prepareTransform(transform) }
                        .disabled(!transform.isEnabled || model.isTransforming)
                    Button("Delete", role: .destructive) {
                        model.savePersonalization { $0.transforms.removeAll { $0.id == transform.id } }
                    }
                }
            }
        }
        .toolbar { Button("Revert Last Transform") { model.revertLastTransform() } }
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

    private func proposalText(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            ScrollView {
                Text(text).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
            }
            .padding(8)
            .background(.quaternary.opacity(0.35))
        }
        .padding(8)
    }

    private func diffView(_ proposal: TransformProposal) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 2) {
                ForEach(
                    Array(TextDiff.lines(from: proposal.original, to: proposal.transformed).enumerated()),
                    id: \.offset
                ) {
                    _, line in
                    HStack(alignment: .top, spacing: 8) {
                        Text(line.kind == .added ? "+" : line.kind == .removed ? "−" : " ")
                            .font(.body.monospaced()).foregroundStyle(diffColor(line.kind))
                        Text(line.text.isEmpty ? " " : line.text)
                            .font(.body.monospaced()).textSelection(.enabled)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(diffColor(line.kind).opacity(line.kind == .unchanged ? 0 : 0.12))
                }
            }
        }
        .frame(maxHeight: 180)
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(.separator))
        .accessibilityLabel("Line-by-line transform diff")
    }

    private func diffColor(_ kind: DiffLineKind) -> Color {
        switch kind {
        case .unchanged: .secondary
        case .removed: .red
        case .added: .green
        }
    }
}
