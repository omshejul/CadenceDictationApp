import AppKit
import SwiftUI

struct TransformsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var name = ""
    @State private var instruction = ""
    @State private var shortcut: TransformShortcut?
    @State private var allowedApps = ""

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
            GroupBox("New custom transform") {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        TextField("Name", text: $name)
                        TextField("Instruction", text: $instruction)
                    }
                    HStack {
                        Picker("Shortcut", selection: $shortcut) {
                            Text("None").tag(TransformShortcut?.none)
                            ForEach(TransformShortcut.allCases, id: \.self) { value in
                                Text(value.title).tag(TransformShortcut?.some(value))
                            }
                        }
                        TextField(
                            "Allowed bundle IDs, comma-separated; empty allows every app", text: $allowedApps)
                        Button("Add") { add() }
                            .disabled(
                                name.trimmed.isEmpty || instruction.trimmed.isEmpty
                                    || customTransformCount >= 8)
                    }
                }
            }
            Text("\(customTransformCount) of 8 custom transforms used.")
                .font(.caption).foregroundStyle(.secondary)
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
                        TextField("Allowed apps; empty means all", text: allowedAppsBinding(transform))
                            .textFieldStyle(.plain).font(.caption).foregroundStyle(.tertiary)
                    }
                    Spacer()
                    Picker("Shortcut", selection: shortcutBinding(transform)) {
                        Text("No shortcut").tag(TransformShortcut?.none)
                        ForEach(TransformShortcut.allCases, id: \.self) { value in
                            Text(value.compactTitle)
                                .tag(TransformShortcut?.some(value))
                        }
                    }
                    .labelsHidden().frame(width: 100)
                    Button("Use on Selection") { model.prepareTransform(transform) }
                        .disabled(!transform.isEnabled || model.isTransforming)
                    if !transform.isBuiltIn {
                        Button("Delete", role: .destructive) {
                            model.savePersonalization { $0.transforms.removeAll { $0.id == transform.id } }
                        }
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
                    id: UUID(), name: name.trimmed, instruction: instruction.trimmed, isEnabled: true,
                    shortcut: shortcut, allowedBundleIDs: parsedAllowedApps))
        }
        name = ""
        instruction = ""
        shortcut = nil
        allowedApps = ""
    }

    private var parsedAllowedApps: [String] {
        parseAllowedApps(allowedApps)
    }

    private var customTransformCount: Int {
        model.personalization.transforms.filter { !$0.isBuiltIn }.count
    }

    private func parseAllowedApps(_ input: String) -> [String] {
        var seen = Set<String>()
        return input.split(separator: ",").compactMap { value in
            let trimmed = String(value).trimmed
            guard !trimmed.isEmpty, seen.insert(trimmed.lowercased()).inserted else { return nil }
            return trimmed
        }
    }

    private func allowedAppsBinding(_ transform: TransformPreset) -> Binding<String> {
        Binding(
            get: { transform.allowedBundleIDs.joined(separator: ", ") },
            set: { value in
                model.savePersonalization { snapshot in
                    if let index = snapshot.transforms.firstIndex(where: { $0.id == transform.id }) {
                        snapshot.transforms[index].allowedBundleIDs = parseAllowedApps(value)
                    }
                }
            })
    }

    private func shortcutBinding(_ transform: TransformPreset) -> Binding<TransformShortcut?> {
        Binding(
            get: { transform.shortcut },
            set: { value in
                model.savePersonalization { snapshot in
                    if let index = snapshot.transforms.firstIndex(where: { $0.id == transform.id }) {
                        snapshot.transforms[index].shortcut = value
                    }
                }
            })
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
