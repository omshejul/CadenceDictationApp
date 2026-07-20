import AppKit
import SwiftUI

struct HistoryView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "History", subtitle: "Stored locally according to your retention setting.")
            TextField("Search transcripts", text: $model.historySearch)
                .textFieldStyle(.roundedBorder)
                .onSubmit { model.searchHistory() }
                .accessibilityIdentifier("historySearch")
            if model.history.isEmpty {
                ContentUnavailableView(
                    "No dictations yet", systemImage: "clock",
                    description: Text("Completed dictations appear here when history is enabled.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(model.history) { session in
                    HistoryRow(session: session)
                }
                .listStyle(.inset)
            }
        }
        .task { await model.refreshAll() }
    }

}

private struct HistoryRow: View {
    @EnvironmentObject private var model: AppModel
    let session: DictationSession
    @State private var showDiff = false
    @State private var showDictionary = false
    @State private var showSnippet = false
    @State private var spokenForm = ""
    @State private var desiredOutput = ""
    @State private var snippetTrigger = ""
    @State private var recordsCorrection = false

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(session.finalText ?? session.rawText ?? "No retained text").lineLimit(3)
                .textSelection(.enabled)
            if showDiff, let raw = session.rawText, let final = session.finalText {
                HStack(alignment: .top, spacing: 12) {
                    diffColumn("Raw", raw, color: .red)
                    diffColumn("Cleaned", final, color: .green)
                }
                .padding(8)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
            }
            HStack {
                Text(session.createdAt, style: .date)
                Text(session.createdAt, style: .time)
                Text("\(session.wordCount) words")
                Text(session.appCategory.title)
                if session.durationSeconds > 0 {
                    Text(session.durationSeconds, format: .number.precision(.fractionLength(1))) + Text("s")
                }
                Spacer()
                Menu("Actions") {
                    Button("Copy") { copy() }
                    Button("Paste Again") { model.pasteAgain(session) }
                    Button("Retry Cleanup") { model.retryCleanup(session) }
                        .disabled(session.rawText == nil)
                    Button(showDiff ? "Hide Raw/Cleaned" : "View Raw/Cleaned") { showDiff.toggle() }
                        .disabled(session.rawText == nil || session.finalText == nil)
                    Divider()
                    Button("Add Dictionary Entry…") {
                        recordsCorrection = false
                        spokenForm = ""
                        desiredOutput = session.finalText ?? session.rawText ?? ""
                        showDictionary = true
                    }
                    Button("Report Correction…") {
                        recordsCorrection = true
                        spokenForm = session.rawText ?? ""
                        desiredOutput = session.finalText ?? ""
                        showDictionary = true
                    }
                    Button("Make Snippet…") {
                        snippetTrigger = ""
                        showSnippet = true
                    }
                    Divider()
                    Button("Delete", role: .destructive) { model.deleteHistory(session.id) }
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
        .sheet(isPresented: $showDictionary) { dictionarySheet }
        .sheet(isPresented: $showSnippet) { snippetSheet }
    }

    private func diffColumn(_ title: String, _ text: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(color)
            Text(text).font(.caption).textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var dictionarySheet: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(recordsCorrection ? "Report Correction" : "Add Dictionary Entry")
                .font(.title2.weight(.semibold))
            if recordsCorrection {
                Text(
                    "After three matching corrections, Cadence will suggest a dictionary entry for explicit approval."
                )
                .font(.caption).foregroundStyle(.secondary)
            }
            TextField("Spoken form", text: $spokenForm)
            TextField("Desired output", text: $desiredOutput)
            HStack {
                Spacer()
                Button("Cancel") { showDictionary = false }
                Button(recordsCorrection ? "Record" : "Add") {
                    if recordsCorrection {
                        model.recordCorrection(
                            spokenForm: spokenForm, desiredOutput: desiredOutput)
                    } else {
                        model.savePersonalization {
                            $0.dictionary.append(
                                DictionaryEntry(
                                    id: UUID(), spokenForm: spokenForm.trimmed,
                                    output: desiredOutput.trimmed, isEnabled: true))
                        }
                    }
                    showDictionary = false
                }
                .buttonStyle(.borderedProminent)
                .disabled(spokenForm.trimmed.isEmpty || desiredOutput.trimmed.isEmpty)
            }
        }
        .padding(20).frame(width: 440)
    }

    private var snippetSheet: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Make Snippet").font(.title2.weight(.semibold))
            TextField("Spoken trigger", text: $snippetTrigger)
            TextEditor(text: .constant(session.finalText ?? session.rawText ?? ""))
                .frame(height: 110).border(.separator)
            HStack {
                Spacer()
                Button("Cancel") { showSnippet = false }
                Button("Add") {
                    model.savePersonalization {
                        $0.snippets.append(
                            Snippet(
                                id: UUID(), trigger: snippetTrigger.trimmed,
                                expansion: session.finalText ?? session.rawText ?? "", isEnabled: true))
                    }
                    showSnippet = false
                }
                .buttonStyle(.borderedProminent)
                .disabled(snippetTrigger.trimmed.isEmpty)
            }
        }
        .padding(20).frame(width: 480)
    }

    private func copy() {
        guard let text = session.finalText ?? session.rawText else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
