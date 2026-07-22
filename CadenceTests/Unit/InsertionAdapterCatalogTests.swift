import XCTest

@testable import Cadence

final class InsertionAdapterCatalogTests: XCTestCase {
    func testFR006CompatibilityMatrixHasDataDrivenPolicies() {
        let required = Set([
            "com.apple.Notes", "com.apple.mail", "com.apple.MobileSMS", "com.apple.iWork.Pages",
            "com.apple.TextEdit", "com.apple.Safari", "com.google.Chrome", "org.mozilla.firefox",
            "company.thebrowser.Browser", "com.tinyspeck.slackmacgap", "com.hnc.Discord",
            "com.microsoft.teams2", "notion.id", "com.microsoft.VSCode",
            "com.todesktop.230313mzl4w4u92", "com.apple.dt.Xcode", "com.openai.codex",
            "com.apple.Terminal", "com.googlecode.iterm2", "com.microsoft.Word",
            "com.microsoft.Outlook",
        ])
        XCTAssertTrue(required.isSubset(of: InsertionAdapterCatalog.testedBundleIDs))
        XCTAssertEqual(
            InsertionAdapterCatalog.policy(for: "com.google.Chrome"),
            InsertionAdapterPolicy(
                allowsAccessibility: false,
                allowsPaste: true,
                pasteVerification: .eventDelivery))
        XCTAssertEqual(
            InsertionAdapterCatalog.policy(for: "com.openai.codex"),
            InsertionAdapterPolicy(
                allowsAccessibility: false,
                allowsPaste: true,
                pasteVerification: .eventDelivery))
        XCTAssertEqual(
            InsertionAdapterCatalog.policy(for: "company.thebrowser.Browser"),
            InsertionAdapterPolicy(
                allowsAccessibility: false,
                allowsPaste: true,
                pasteVerification: .eventDelivery))
        XCTAssertEqual(
            InsertionAdapterCatalog.policy(for: "unknown.app"),
            .init(
                allowsAccessibility: true, allowsPaste: true))
    }
}
