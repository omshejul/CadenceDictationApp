import AppKit
import SwiftUI
import XCTest

@testable import Cadence

final class CapsuleLayoutTests: XCTestCase {
    @MainActor
    func testCapsuleHeightGrowsToFitWrappedTranscript() {
        let short = fittedSize(text: "Listening")
        let long = fittedSize(
            text:
                "This is a long transcript that needs to wrap across several lines without being clipped by the floating panel."
        )

        XCTAssertEqual(short.height, 30)
        XCTAssertGreaterThan(long.height, short.height)
        XCTAssertEqual(long.width, CapsuleContentLayout.maximumPanelWidth)
    }

    @MainActor
    func testCapsuleWidthFitsShortStatusContent() {
        let short = fittedSize(text: "Ok.")
        let longer = fittedSize(text: "Pasting…")

        XCTAssertGreaterThanOrEqual(short.width, CapsuleContentLayout.minimumPanelWidth)
        XCTAssertLessThan(short.width, longer.width)
        XCTAssertLessThan(longer.width, CapsuleContentLayout.maximumPanelWidth)
        XCTAssertEqual(short.height, 30)
    }

    @MainActor
    func testWaveformOnlyPillHasNoReservedTextGap() {
        let waveformOnly = fittedSize(text: "", leadingWidth: CapsuleContentLayout.iconWidth)

        XCTAssertEqual(
            waveformOnly.width,
            CapsuleContentLayout.iconWidth + CapsuleContentLayout.horizontalPadding * 2)
    }

    @MainActor
    func testTextOnlyPillHasNoReservedLeadingGap() {
        let textOnly = fittedSize(text: "Captured text", leadingWidth: 0)
        let textWithIcon = fittedSize(
            text: "Captured text",
            leadingWidth: CapsuleContentLayout.iconWidth)

        XCTAssertEqual(
            textWithIcon.width - textOnly.width,
            CapsuleContentLayout.iconWidth + CapsuleContentLayout.contentSpacing,
            accuracy: 0.001)
    }

    func testCapsuleIsHorizontallyCenteredAboveTheBottomEdge() {
        let screen = CGRect(x: 100, y: 50, width: 1_200, height: 800)
        let size = CGSize(width: 220, height: 54)

        let origin = CapsuleLayout.centeredOrigin(panelSize: size, screenFrame: screen)

        XCTAssertEqual(origin.x + size.width / 2, screen.midX, accuracy: 0.001)
        XCTAssertEqual(origin.y, screen.minY + 24)
    }

    func testResizedCapsuleFrameUsesTheNewWidthWhenCentering() {
        let screen = CGRect(x: 0, y: 0, width: 1_512, height: 982)
        let resized = CGSize(width: 460, height: 44)

        let frame = CapsuleLayout.centeredFrame(panelSize: resized, screenFrame: screen)

        XCTAssertEqual(frame.size, resized)
        XCTAssertEqual(frame.midX, screen.midX, accuracy: 0.001)
        XCTAssertEqual(frame.minY, 24, accuracy: 0.001)
    }

    func testPipelineStagesArePresentedAboveTheTranscript() {
        let id = SessionID()

        XCTAssertNil(
            CapsulePresentation.stageText(for: .listening(id, startedAt: .now)))
        XCTAssertEqual(
            CapsulePresentation.stageText(for: .committing(id)),
            "Finalizing recording…")
        XCTAssertEqual(
            CapsulePresentation.stageText(for: .transcribing(id)),
            "Transcribing audio…")
        XCTAssertEqual(
            CapsulePresentation.stageText(for: .cleaning(id, raw: "A visible live preview")),
            "Post-processing with Luna…")
        XCTAssertEqual(
            CapsulePresentation.stageText(for: .inserting(id, final: "A visible live preview")),
            "Pasting into your app…")
    }

    func testPillContinuesToShowTranscriptDuringPipelineStages() {
        let preview = "This is appearing as I speak"

        XCTAssertEqual(
            CapsulePresentation.contentText(
                state: .listening(SessionID(), startedAt: .now),
                partialTranscript: preview,
                statusMessage: "Listening"),
            preview)
        XCTAssertEqual(
            CapsulePresentation.contentText(
                state: .transcribing(SessionID()),
                partialTranscript: preview,
                statusMessage: "Transcribing audio"),
            preview)
        XCTAssertEqual(
            CapsulePresentation.contentText(
                state: .cleaning(SessionID(), raw: "Clean this transcript"),
                partialTranscript: preview,
                statusMessage: "Post-processing with Luna"),
            "Clean this transcript")
        XCTAssertEqual(
            CapsulePresentation.contentText(
                state: .inserting(SessionID(), final: "Cleaned transcript"),
                partialTranscript: preview,
                statusMessage: "Pasting into your app"),
            "Cleaned transcript")
    }

    func testEmptyCaptureHasNoEllipsisPlaceholder() {
        XCTAssertEqual(
            CapsulePresentation.contentText(
                state: .listening(SessionID(), startedAt: .now),
                partialTranscript: "",
                statusMessage: "Listening"),
            "")
        XCTAssertEqual(
            CapsulePresentation.contentText(
                state: .transcribing(SessionID()),
                partialTranscript: "",
                statusMessage: "Transcribing audio"),
            "")
    }

    func testMetadataHeaderUsesOneStableRow() {
        XCTAssertEqual(CapsuleOverlayLayout.metadataRowHeight, 14)
        XCTAssertEqual(CapsuleOverlayLayout.headerSpacing, 8)
    }

    func testListeningMetadataOccupiesNoHorizontalSpace() {
        let id = SessionID()

        XCTAssertNil(
            CapsulePresentation.stageText(for: .listening(id, startedAt: .now)))
        XCTAssertNotNil(
            CapsulePresentation.stageText(for: .transcribing(id)))
    }

    @MainActor
    func testCornerRadiusStaysCappedForMultilineTranscript() {
        let multiline = fittedSize(
            text:
                "This is a long transcript that wraps onto multiple lines, so its glass background should become a rounded rectangle."
        )

        XCTAssertGreaterThan(multiline.height, CapsuleContentLayout.cornerRadius * 2)
        XCTAssertEqual(CapsuleContentLayout.cornerRadius, 15)
    }

    @MainActor
    private func fittedSize(
        text: String,
        leadingWidth: CGFloat = CapsuleContentLayout.iconWidth
    ) -> CGSize {
        let view = CapsuleContent(text: text) {
            Color.clear.frame(
                width: leadingWidth,
                height: 16)
        }
        return NSHostingView(rootView: view).fittingSize
    }
}
