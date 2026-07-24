import SwiftUI

struct CapsuleView: View {
    @EnvironmentObject private var model: AppModel
    var onSizeChange: (CGSize) -> Void = { _ in }

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: CapsuleOverlayLayout.headerSpacing) {
                if let stageText {
                    PipelineStatusView(
                        text: stageText,
                        showsProgress: model.dictationState.isProcessing
                    )
                    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .trailing)))
                }
                Label(model.microphoneDisplayName, systemImage: "mic.fill")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.95), radius: 2, x: 0, y: 1)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .frame(height: CapsuleOverlayLayout.metadataRowHeight)
            .animation(.smooth(duration: 0.2, extraBounce: 0), value: stageText)
            CapsuleContent(text: displayText) {
                if model.dictationState.isListening {
                    LiveWaveform(level: model.audioLevel)
                        .foregroundStyle(CadenceTheme.accent)
                } else if case .succeeded = model.dictationState {
                    SuccessIndicator()
                } else if model.dictationState.isProcessing {
                    Color.clear.frame(width: 0, height: 0)
                } else {
                    Image(systemName: icon)
                        .foregroundStyle(color)
                        .frame(width: CapsuleContentLayout.iconWidth)
                }
            }
            .foregroundStyle(.primary)
            .modifier(CapsuleGlassEffect())
            .contentShape(
                RoundedRectangle(
                    cornerRadius: CapsuleContentLayout.cornerRadius,
                    style: .continuous)
            )
            .animation(.smooth(duration: 0.2, extraBounce: 0), value: displayText)
            .animation(.smooth(duration: 0.2, extraBounce: 0), value: model.dictationState)
        }
        .frame(maxWidth: .infinity)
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
        CapsulePresentation.contentText(
            state: model.dictationState,
            partialTranscript: model.partialTranscript,
            statusMessage: model.statusMessage)
    }

    private var stageText: String? {
        CapsulePresentation.stageText(for: model.dictationState)
    }

    private var icon: String {
        switch model.dictationState {
        case .idle: "mic"
        case .preparing, .committing, .transcribing, .cleaning, .inserting: "mic"
        case .listening: "waveform"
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
        default: CadenceTheme.accent
        }
    }
}

enum CapsulePresentation {
    static func stageText(for state: DictationState) -> String? {
        switch state {
        case .preparing: "Starting microphone…"
        case .listening: nil
        case .committing: "Finalizing recording…"
        case .transcribing: "Transcribing audio…"
        case .cleaning: "Post-processing with Luna…"
        case .inserting: "Pasting into your app…"
        default: nil
        }
    }

    static func contentText(
        state: DictationState,
        partialTranscript: String,
        statusMessage: String
    ) -> String {
        switch state {
        case .preparing:
            ""
        case .listening, .committing, .transcribing:
            partialTranscript
        case .cleaning(_, let raw):
            raw
        case .inserting(_, let final):
            final
        case .recoverableFailure: "Text saved — open Cadence to retry"
        case .fatalFailure(_, let error): fatalMessage(error)
        default: statusMessage
        }
    }

    static func fatalMessage(_ error: CadenceError) -> String {
        switch error {
        case .microphoneDenied: "Allow microphone access in Cadence"
        case .microphoneUnavailable: "Microphone unavailable — try again"
        case .accessibilityDenied: "Allow Accessibility access in Cadence"
        case .missingCredential, .invalidCredential, .insufficientProviderAccess:
            "Check the API key in Cadence"
        case .offline: "You’re offline — try again"
        case .rateLimited: "Rate limited — try again shortly"
        case .providerUnavailable: "Transcription service unavailable — try again"
        case .transcriptionFailed: "No transcript returned — try again"
        case .cleanupFailed: "Formatting failed — raw text preserved"
        case .persistenceFailed: "Couldn’t access Cadence data — open Cadence"
        case .cancelled: "Dictation cancelled"
        }
    }
}

private struct PipelineStatusView: View {
    let text: String
    let showsProgress: Bool

    var body: some View {
        HStack(spacing: 5) {
            if showsProgress {
                ProgressView()
                    .controlSize(.mini)
                    .tint(CadenceTheme.accent)
            } else {
                Circle()
                    .fill(CadenceTheme.accent)
                    .frame(width: 5, height: 5)
            }
            Text(text)
                .font(.system(size: 10, weight: .semibold))
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.95), radius: 2, x: 0, y: 1)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityElement(children: .combine)
    }
}

enum CapsuleOverlayLayout {
    static let metadataRowHeight: CGFloat = 14
    static let headerSpacing: CGFloat = 8
}

private struct CapsuleGlassEffect: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content.glassEffect(
                in: RoundedRectangle(
                    cornerRadius: CapsuleContentLayout.cornerRadius,
                    style: .continuous))
        } else {
            content
        }
    }
}

struct CapsuleContent<Leading: View>: View {
    let text: String
    let leading: Leading

    init(text: String, @ViewBuilder leading: () -> Leading) {
        self.text = text
        self.leading = leading()
    }

    var body: some View {
        CapsuleContentLayout {
            leading
            Text(text)
                .font(.system(size: 12, weight: .medium))
                .lineLimit(nil)
                .multilineTextAlignment(.leading)
                .contentTransition(.opacity)
        }
        .padding(.horizontal, CapsuleContentLayout.horizontalPadding)
        .padding(.vertical, 7)
        .frame(minWidth: CapsuleContentLayout.minimumPanelWidth, minHeight: 30)
        .fixedSize(horizontal: true, vertical: true)
    }
}

struct CapsuleContentLayout: Layout {
    static let maximumPanelWidth: CGFloat = 460
    static let iconWidth: CGFloat = 18
    static let horizontalPadding: CGFloat = 12
    static let cornerRadius: CGFloat = 15
    static let minimumPanelWidth: CGFloat = iconWidth + horizontalPadding * 2

    static let contentSpacing: CGFloat = 8
    private var maximumContentWidth: CGFloat {
        Self.maximumPanelWidth - Self.horizontalPadding * 2
    }

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        _ = proposal
        guard subviews.count == 2 else { return .zero }
        return measurements(for: subviews).contentSize
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        _ = proposal
        guard subviews.count == 2 else { return }
        let sizes = measurements(for: subviews)
        let leadingOrigin = CGPoint(
            x: bounds.minX,
            y: bounds.midY - sizes.leading.height / 2)
        subviews[0].place(
            at: leadingOrigin,
            anchor: .topLeading,
            proposal: ProposedViewSize(sizes.leading))

        let textOrigin = CGPoint(
            x: bounds.minX + sizes.leading.width + sizes.spacing,
            y: bounds.midY - sizes.text.height / 2)
        subviews[1].place(
            at: textOrigin,
            anchor: .topLeading,
            proposal: ProposedViewSize(sizes.text))
    }

    private func measurements(for subviews: Subviews) -> Measurements {
        let leading = subviews[0].sizeThatFits(.unspecified)
        let naturalText = subviews[1].sizeThatFits(.unspecified)
        let spacing =
            leading.width > 0 && naturalText.width > 0
            ? Self.contentSpacing
            : 0
        let contentWidth = min(maximumContentWidth, leading.width + spacing + naturalText.width)
        let textWidth = max(1, contentWidth - leading.width - spacing)
        let text = subviews[1].sizeThatFits(ProposedViewSize(width: textWidth, height: nil))
        return Measurements(
            leading: leading,
            text: text,
            spacing: spacing,
            contentSize: CGSize(width: contentWidth, height: max(leading.height, text.height)))
    }

    private struct Measurements {
        let leading: CGSize
        let text: CGSize
        let spacing: CGFloat
        let contentSize: CGSize
    }
}

private struct SuccessIndicator: View {
    var body: some View {
        ZStack {
            Circle()
                .fill(Color(red: 0.03, green: 0.2, blue: 0.1))
            Image(systemName: "checkmark")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(Color(red: 0.25, green: 1, blue: 0.45))
        }
        .frame(width: CapsuleContentLayout.iconWidth, height: CapsuleContentLayout.iconWidth)
        .accessibilityHidden(true)
    }
}

private struct LiveWaveform: View {
    let level: Float

    private let shape: [CGFloat] = [0.55, 0.85, 1, 0.75, 0.45]

    var body: some View {
        HStack(spacing: 2) {
            ForEach(shape.indices, id: \.self) { index in
                Capsule()
                    .fill(.foreground)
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
