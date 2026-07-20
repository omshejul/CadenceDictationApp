import XCTest

@MainActor
final class CadenceUITests: XCTestCase {
    func testFR006AccessibilityInsertionIntoTextEdit() throws {
        let marker = "cadence-accessibility-smoke-\(UUID().uuidString)"
        let resultURL = URL(fileURLWithPath: "/tmp/CadenceInsertionSmoke.txt")
        try? FileManager.default.removeItem(at: resultURL)
        addTeardownBlock { try? FileManager.default.removeItem(at: resultURL) }
        let app = XCUIApplication()
        app.launchArguments += ["--ui-testing", "--ui-testing-insertion", marker]
        app.launch()

        let textEdit = XCUIApplication(bundleIdentifier: "com.apple.TextEdit")
        textEdit.launch()
        addTeardownBlock { textEdit.terminate() }
        textEdit.typeKey("n", modifierFlags: .command)
        let editor = textEdit.textViews.firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 3))
        editor.click()
        editor.typeText("Cadence baseline ")

        let inserted = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in
                let detail = try? String(contentsOf: resultURL, encoding: .utf8)
                return detail?.contains("result confirmed=true") == true
                    && detail?.contains("markerObserved=true") == true
            }, object: resultURL)
        let waitResult = XCTWaiter.wait(for: [inserted], timeout: 8)
        if waitResult != .completed {
            let detail = (try? String(contentsOf: resultURL, encoding: .utf8)) ?? "no smoke result"
            XCTFail("Cadence did not insert into TextEdit: \(detail)")
        }
    }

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
