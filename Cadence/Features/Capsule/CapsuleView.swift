import SwiftUI

struct CapsuleView: View {
    @EnvironmentObject private var model: AppModel
    var onSizeChange: (CGSize) -> Void = { _ in }

    var body: some View {
        HStack(spacing: 6) {
            if model.dictationState.isListening {
                LiveWaveform(level: model.audioLevel, color: color)
            } else {
                Image(systemName: icon).foregroundStyle(color)
            }
            Text(model.partialTranscript.isEmpty ? model.statusMessage : model.partialTranscript)
                .font(.system(size: 12, weight: .medium))
                .fixedSize(horizontal: false, vertical: true)
            if model.dictationState.isActive {
                Button(dictationActionTitle, systemImage: dictationActionIcon) {
                    model.performDictationAction()
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.plain)
                .accessibilityHint(
                    model.dictationState.isListening
                        ? "Finishes transcription and inserts the result"
                        : "Cancels the current dictation step")
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: 520)
        .fixedSize(horizontal: true, vertical: true)
        .background(CadenceTheme.capsuleSurface, in: Capsule())
        .overlay(Capsule().strokeBorder(color.opacity(0.35)))
        .contentShape(Capsule())
        .background {
            GeometryReader { geometry in
                Color.clear.preference(key: CapsuleSizeKey.self, value: geometry.size)
            }
        }
        .onPreferenceChange(CapsuleSizeKey.self, perform: onSizeChange)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(model.dictationState.isListening ? "Cadence is recording" : model.statusMessage)
    }

    private var icon: String {
        switch model.dictationState {
        case .idle: "mic"
        case .preparing: "circle.dotted"
        case .listening: "waveform"
        case .committing, .cleaning, .inserting: "ellipsis"
        case .noSpeech: "waveform.slash"
        case .succeeded: "checkmark.circle.fill"
        case .recoverableFailure: "exclamationmark.triangle.fill"
        case .fatalFailure: "xmark.octagon.fill"
        }
    }

    private var color: Color {
        switch model.dictationState {
        case .recoverableFailure: .orange
        case .fatalFailure: .red
        case .succeeded: .green
        default: CadenceTheme.accent
        }
    }

    private var dictationActionTitle: String {
        model.dictationState.isListening ? "Stop" : "Cancel"
    }

    private var dictationActionIcon: String {
        model.dictationState.isListening ? "stop.fill" : "xmark"
    }
}

private struct LiveWaveform: View {
    let level: Float
    let color: Color

    private let shape: [CGFloat] = [0.55, 0.85, 1, 0.75, 0.45]

    var body: some View {
        HStack(spacing: 2) {
            ForEach(shape.indices, id: \.self) { index in
                Capsule()
                    .fill(color)
                    .frame(width: 2, height: 4 + 11 * CGFloat(level) * shape[index])
            }
        }
        .frame(width: 18, height: 16)
        .animation(.linear(duration: 0.08), value: level)
        .accessibilityHidden(true)
    }
}

private struct CapsuleSizeKey: PreferenceKey {
    static let defaultValue = CGSize.zero
    static func reduce(value: inout CGSize, nextValue: () -> CGSize) { value = nextValue() }
}
