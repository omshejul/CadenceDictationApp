import XCTest

@MainActor
final class CadenceUITests: XCTestCase {
    func testNativeMenuBarSceneKeepsAppRunning() {
        let app = XCUIApplication()
        app.launchArguments.append("--ui-testing")
        app.launch()
        addTeardownBlock { app.terminate() }

        XCTAssertTrue(app.windows["hub"].waitForExistence(timeout: 5))
        let terminated = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in app.state == .notRunning }, object: app)
        terminated.isInverted = true
        XCTAssertEqual(XCTWaiter.wait(for: [terminated], timeout: 1.5), .completed)
    }

    func testClosingHubKeepsMenuBarAppRunning() {
        let app = XCUIApplication()
        app.launchArguments.append("--ui-testing")
        app.launch()
        addTeardownBlock { app.terminate() }

        let hub = app.windows["hub"]
        XCTAssertTrue(hub.waitForExistence(timeout: 5))
        hub.buttons[XCUIIdentifierCloseWindow].click()

        let terminated = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in app.state == .notRunning }, object: app)
        terminated.isInverted = true
        XCTAssertEqual(XCTWaiter.wait(for: [terminated], timeout: 1.5), .completed)
    }

    func testFR006AccessibilityInsertionIntoTextEdit() throws {
        let marker = "cadence-accessibility-smoke-\(UUID().uuidString)"
        let resultURL = URL(fileURLWithPath: "/tmp/CadenceInsertionSmoke.txt")
        try? FileManager.default.removeItem(at: resultURL)
        addTeardownBlock { try? FileManager.default.removeItem(at: resultURL) }
        let textEdit = XCUIApplication(bundleIdentifier: "com.apple.TextEdit")
        textEdit.launch()
        addTeardownBlock { textEdit.terminate() }
        textEdit.typeKey("n", modifierFlags: .command)
        let editor = textEdit.textViews.firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 3))
        editor.click()
        editor.typeText("Cadence baseline ")

        let app = XCUIApplication()
        app.launchArguments += ["--ui-testing", "--ui-testing-insertion", marker]
        app.launch()
        textEdit.activate()
        editor.click()

        let inserted = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in
                let detail = try? String(contentsOf: resultURL, encoding: .utf8)
                return detail?.contains("result confirmed=true") == true
                    && (editor.value as? String)?.contains(marker) == true
            }, object: resultURL)
        let waitResult = XCTWaiter.wait(for: [inserted], timeout: 8)
        if waitResult != .completed {
            let detail = (try? String(contentsOf: resultURL, encoding: .utf8)) ?? "no smoke result"
            XCTFail("Cadence did not insert into TextEdit: \(detail)")
        }
    }

    func testFR006TargetedPasteFallbackIntoTextEdit() throws {
        let marker = "cadence-targeted-paste-\(UUID().uuidString)"
        let resultURL = URL(fileURLWithPath: "/tmp/CadenceInsertionSmoke.txt")
        try? FileManager.default.removeItem(at: resultURL)
        addTeardownBlock { try? FileManager.default.removeItem(at: resultURL) }
        let textEdit = XCUIApplication(bundleIdentifier: "com.apple.TextEdit")
        textEdit.launch()
        addTeardownBlock { textEdit.terminate() }
        textEdit.typeKey("n", modifierFlags: .command)
        let editor = textEdit.textViews.firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 3))
        editor.click()
        editor.typeText("Cadence paste baseline ")

        let app = XCUIApplication()
        app.launchArguments += [
            "--ui-testing", "--ui-testing-insertion", marker, "--ui-testing-targeted-paste",
        ]
        app.launch()
        textEdit.activate()
        editor.click()

        let inserted = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in
                let detail = try? String(contentsOf: resultURL, encoding: .utf8)
                return detail?.contains("result confirmed=true strategy=paste") == true
                    && (editor.value as? String)?.contains(marker) == true
            }, object: resultURL)
        let waitResult = XCTWaiter.wait(for: [inserted], timeout: 8)
        if waitResult != .completed {
            let detail = (try? String(contentsOf: resultURL, encoding: .utf8)) ?? "no smoke result"
            XCTFail("Cadence did not deliver targeted paste to TextEdit: \(detail)")
        }
    }

    func testFR009HubNavigationAndEmptyHistoryAreAccessible() {
        let app = XCUIApplication()
        app.launchArguments.append("--ui-testing")
        app.launch()
        XCTAssertTrue(app.buttons["Start Dictation"].waitForExistence(timeout: 5))
        app.typeKey("2", modifierFlags: .command)
        XCTAssertTrue(app.textFields["historySearch"].waitForExistence(timeout: 2))
        app.typeKey("3", modifierFlags: .command)
        XCTAssertTrue(app.staticTexts["Dictation"].waitForExistence(timeout: 2))
        XCTAssertFalse(app.textFields["hubSearch"].exists)
    }
}
