import XCTest

@testable import Cadence

final class HandsFreeSessionPolicyTests: XCTestCase {
    func testFR002SelectedDeviceAvailabilityFailsClosedAfterDisconnection() {
        let devices = [AudioInputDevice(id: "42", name: "USB microphone")]

        XCTAssertTrue(HandsFreeSessionPolicy.selectedDeviceIsAvailable(nil, devices: []))
        XCTAssertTrue(HandsFreeSessionPolicy.selectedDeviceIsAvailable("42", devices: devices))
        XCTAssertFalse(HandsFreeSessionPolicy.selectedDeviceIsAvailable("42", devices: []))
        XCTAssertEqual(HandsFreeSessionPolicy.warningSecond, 1_140)
        XCTAssertEqual(HandsFreeSessionPolicy.maximumSecond, 1_200)
    }
}
