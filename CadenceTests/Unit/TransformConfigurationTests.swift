import XCTest

@testable import Cadence

final class TransformConfigurationTests: XCTestCase {
    func testFR016ShortcutKeyCodesRoundTrip() {
        for shortcut in TransformShortcut.allCases {
            XCTAssertEqual(TransformShortcut.from(keyCode: shortcut.keyCode), shortcut)
        }
        XCTAssertNil(TransformShortcut.from(keyCode: 49))
    }

    func testFR016AllowlistIsCaseInsensitiveAndFailsClosedWithoutFocusedApp() {
        let preset = TransformPreset(
            id: UUID(), name: "Mail only", instruction: "Polish", isEnabled: true,
            allowedBundleIDs: ["com.apple.Mail"])

        XCTAssertTrue(preset.allows(bundleID: "COM.APPLE.MAIL"))
        XCTAssertFalse(preset.allows(bundleID: "com.apple.TextEdit"))
        XCTAssertFalse(preset.allows(bundleID: nil))
        XCTAssertTrue(
            TransformPreset(id: UUID(), name: "Any", instruction: "Polish", isEnabled: true)
                .allows(bundleID: nil))
    }

    func testFR016AllowsEightCustomTransformsInAdditionToBuiltIns() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = PersonalizationStore(url: url)
        var snapshot = PersonalizationStore.defaults
        snapshot.transforms.append(
            contentsOf: (1...8).map {
                TransformPreset(
                    id: UUID(), name: "Custom \($0)", instruction: "Instruction \($0)",
                    isEnabled: true)
            })
        try await store.update(snapshot)

        snapshot.transforms.append(
            TransformPreset(id: UUID(), name: "Ninth", instruction: "Too many", isEnabled: true))
        do {
            try await store.update(snapshot)
            XCTFail("A ninth custom transform should be rejected.")
        } catch {
            XCTAssertEqual(error as? CadenceError, .persistenceFailed(code: "PERSONALIZATION-CONFLICT"))
        }
    }

    func testFR016RejectsDuplicateGlobalShortcutSlots() async throws {
        let store = PersonalizationStore(
            url: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        var snapshot = PersonalizationStore.defaults
        snapshot.transforms[0].shortcut = .one
        snapshot.transforms[1].shortcut = .one

        do {
            try await store.update(snapshot)
            XCTFail("Duplicate transform shortcuts should be rejected.")
        } catch {
            XCTAssertEqual(error as? CadenceError, .persistenceFailed(code: "PERSONALIZATION-CONFLICT"))
        }
    }

    func testFR016LegacyTransformDecodesWithSafeDefaults() throws {
        let id = UUID()
        let data = Data(
            #"{"id":"\#(id.uuidString)","name":"Polish","instruction":"Polish","isEnabled":true}"#
                .utf8)
        let preset = try JSONDecoder().decode(TransformPreset.self, from: data)

        XCTAssertNil(preset.shortcut)
        XCTAssertTrue(preset.allowedBundleIDs.isEmpty)
        XCTAssertTrue(preset.isBuiltIn)
    }
}
