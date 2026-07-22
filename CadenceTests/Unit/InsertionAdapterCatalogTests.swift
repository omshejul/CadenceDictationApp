import XCTest

@testable import Cadence

final class InsertionAdapterCatalogTests: XCTestCase {
    func testVerifiedNativeAppsCanUseAccessibilityInsertion() {
        let verified = Set([
            "com.apple.Notes", "com.apple.mail", "com.apple.MobileSMS", "com.apple.iWork.Pages",
            "com.apple.TextEdit", "com.apple.dt.Xcode", "com.microsoft.Word", "com.microsoft.Outlook",
        ])
        XCTAssertEqual(verified, InsertionAdapterCatalog.accessibilityVerifiedBundleIDs)
        for bundleID in verified {
            XCTAssertEqual(
                InsertionAdapterCatalog.policy(for: bundleID),
                InsertionAdapterPolicy(allowsAccessibility: true, allowsPaste: true))
        }
    }

    func testUnknownAppsUsePasteFirstWithoutRegistration() {
        let expected = InsertionAdapterPolicy(
            allowsAccessibility: false,
            allowsPaste: true,
            pasteVerification: .eventDelivery)

        XCTAssertEqual(InsertionAdapterCatalog.policy(for: "new.browser"), expected)
        XCTAssertEqual(InsertionAdapterCatalog.policy(for: "new.electron.editor"), expected)
        XCTAssertEqual(InsertionAdapterCatalog.policy(for: nil), expected)
    }
}
