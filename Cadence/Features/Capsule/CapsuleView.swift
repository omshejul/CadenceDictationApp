import SwiftUI

struct CapsuleView: View {
    @EnvironmentObject private var model: AppModel
    var onSizeChange: (CGSize) -> Void = { _ in }

    var body: some View {
        HStack(spacing: 8) {
            if model.dictationState.isListening {
                LiveWaveform(level: model.audioLevel, color: color)
            } else {
                Image(systemName: icon).foregroundStyle(color)
            }
            Text(displayText)
                .font(.system(size: 12, weight: .medium))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .frame(maxWidth: 460)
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

    private var displayText: String {
        if !model.partialTranscript.isEmpty { return model.partialTranscript }
        return switch model.dictationState {
        case .preparing: "Starting…"
        case .listening: "Listening"
        case .committing: "Finishing…"
        case .recovering: "Recovering speech…"
        case .cleaning: "Cleaning up…"
        case .inserting: "Pasting…"
        case .recoverableFailure: "Text saved — open Cadence to retry"
        case .fatalFailure(_, let error): fatalMessage(error)
        default: model.statusMessage
        }
    }

    private func fatalMessage(_ error: CadenceError) -> String {
        switch error {
        case .microphoneDenied: "Allow microphone access in Cadence"
        case .microphoneUnavailable: "Microphone unavailable — try again"
        case .missingCredential, .invalidCredential, .insufficientProviderAccess:
            "Check the API key in Cadence"
        case .offline: "You’re offline — try again"
        case .rateLimited: "Rate limited — try again shortly"
        default: "Couldn’t transcribe — open Cadence"
        }
    }

    private var icon: String {
        switch model.dictationState {
        case .idle: "mic"
        case .preparing: "circle.dotted"
        case .listening: "waveform"
        case .committing, .recovering, .cleaning, .inserting: "ellipsis"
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
