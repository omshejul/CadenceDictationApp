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
}
