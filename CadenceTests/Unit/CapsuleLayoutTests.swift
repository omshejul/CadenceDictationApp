import XCTest

@testable import Cadence

final class CapsuleLayoutTests: XCTestCase {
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
}
