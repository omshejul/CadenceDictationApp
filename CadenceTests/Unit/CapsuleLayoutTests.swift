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

    func testProcessingStateTakesPriorityOverStalePreviewText() {
        let id = SessionID()

        XCTAssertEqual(
            CapsulePresentation.text(
                state: .committing(id),
                partialTranscript: "A visible live preview",
                statusMessage: "Finalizing recording"),
            "Finalizing recording…")
        XCTAssertEqual(
            CapsulePresentation.text(
                state: .transcribing(id),
                partialTranscript: "A visible live preview",
                statusMessage: "Transcribing audio"),
            "Transcribing audio…")
        XCTAssertEqual(
            CapsulePresentation.text(
                state: .cleaning(id, raw: "A visible live preview"),
                partialTranscript: "A visible live preview",
                statusMessage: "Post-processing with Luna"),
            "Post-processing with Luna…")
        XCTAssertEqual(
            CapsulePresentation.text(
                state: .inserting(id, final: "A visible live preview"),
                partialTranscript: "A visible live preview",
                statusMessage: "Pasting into your app"),
            "Pasting into your app…")
    }

    func testListeningStateContinuesToShowLivePreview() {
        let preview = "This is appearing as I speak"

        XCTAssertEqual(
            CapsulePresentation.text(
                state: .listening(SessionID(), startedAt: .now),
                partialTranscript: preview,
                statusMessage: "Listening"),
            preview)
    }

    @MainActor
    private func fittedSize(text: String) -> CGSize {
        let view = CapsuleContent(text: text) {
            Color.clear.frame(
                width: CapsuleContentLayout.iconWidth,
                height: 16)
        }
        return NSHostingView(rootView: view).fittingSize
    }
}
