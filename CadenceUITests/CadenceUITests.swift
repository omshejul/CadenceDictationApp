import XCTest

@MainActor
final class CadenceUITests: XCTestCase {
    func testFR009HubNavigationAndEmptyHistoryAreAccessible() {
        let app = XCUIApplication()
        app.launchArguments.append("--ui-testing")
        app.launch()
        XCTAssertTrue(app.staticTexts["Home"].waitForExistence(timeout: 5))
        let historySidebarItem = app.outlines["Sidebar"].staticTexts["History"]
        XCTAssertTrue(historySidebarItem.waitForExistence(timeout: 2))
        historySidebarItem.click()
        XCTAssertTrue(app.textFields["historySearch"].waitForExistence(timeout: 2))
    }
}
