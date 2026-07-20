import XCTest

@testable import Cadence

final class CapsulePlacementStoreTests: XCTestCase {
    func testFR009CapturesNearestEdgeAndRestoresNormalizedPosition() {
        let screen = CGRect(x: 100, y: 50, width: 1_200, height: 800)
        let panel = CGRect(x: 700, y: 810, width: 220, height: 54)

        let placement = CapsulePlacement.capture(panelFrame: panel, screenFrame: screen)
        XCTAssertEqual(placement.edge, .top)
        let origin = placement.origin(panelSize: panel.size, screenFrame: screen)
        XCTAssertEqual(origin.y, screen.maxY - panel.height - 24)
        XCTAssertEqual(origin.x, panel.minX, accuracy: 0.001)
    }

    func testFR009PersistsPlacementPerDisplayArrangement() throws {
        let suite = try XCTUnwrap(UserDefaults(suiteName: "CadenceTests.\(UUID().uuidString)"))
        let placement = CapsulePlacement(edge: .right, fraction: 0.75)

        CapsulePlacementStore.save(placement, arrangementKey: "display-a", defaults: suite)

        XCTAssertEqual(
            CapsulePlacementStore.load(arrangementKey: "display-a", defaults: suite), placement)
        XCTAssertNil(CapsulePlacementStore.load(arrangementKey: "display-b", defaults: suite))
    }
}
