import SwiftUI

struct CapsuleView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .symbolEffect(.pulse, isActive: model.dictationState.isListening && !reduceMotion)
                .foregroundStyle(color)
            if model.dictationState.isListening {
                HStack(spacing: 3) {
                    ForEach(0..<5, id: \.self) { index in
                        CapsuleBar(index: index)
                    }
                }
                .accessibilityHidden(true)
            }
            Text(model.partialTranscript.isEmpty ? model.statusMessage : model.partialTranscript)
                .font(.system(size: 12, weight: .medium))
                .lineLimit(1)
            if model.dictationState.isListening {
                Button("Stop", systemImage: "stop.fill") { model.stopDictation() }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .accessibilityHint("Finishes transcription and inserts the result")
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 44)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(color.opacity(0.35)))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(model.dictationState.isListening ? "Cadence is recording" : model.statusMessage)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: model.dictationState)
    }

    private var icon: String {
        switch model.dictationState {
        case .idle: "mic"
        case .preparing: "circle.dotted"
        case .listening: "waveform"
        case .committing, .cleaning, .inserting: "ellipsis"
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
}

private struct CapsuleBar: View {
    let index: Int
    @State private var high = false

    var body: some View {
        RoundedRectangle(cornerRadius: 2)
            .fill(
                LinearGradient(
                    colors: [CadenceTheme.accent, CadenceTheme.listeningEnd], startPoint: .bottom,
                    endPoint: .top)
            )
            .frame(width: 3, height: high ? CGFloat(12 + index * 2) : 5)
            .task {
                withAnimation(
                    .easeInOut(duration: 0.3 + Double(index) * 0.04).repeatForever(autoreverses: true)
                ) {
                    high = true
                }
            }
    }
}
