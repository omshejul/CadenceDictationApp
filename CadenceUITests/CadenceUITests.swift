import XCTest

@MainActor
final class CadenceUITests: XCTestCase {
    func testFR009HubNavigationAndEmptyHistoryAreAccessible() {
        let app = XCUIApplication()
        app.launchArguments.append("--ui-testing")
        app.launch()
        XCTAssertTrue(app.staticTexts["Home"].waitForExistence(timeout: 5))
        app.staticTexts["History"].click()
        XCTAssertTrue(app.textFields["historySearch"].waitForExistence(timeout: 2))
    }
}
