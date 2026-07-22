import Foundation

enum PasteVerificationPolicy: Equatable, Sendable {
    case accessibilityValue
    case eventDelivery
}

struct InsertionAdapterPolicy: Equatable, Sendable {
    let allowsAccessibility: Bool
    let allowsPaste: Bool
    let pasteVerification: PasteVerificationPolicy

    init(
        allowsAccessibility: Bool,
        allowsPaste: Bool,
        pasteVerification: PasteVerificationPolicy = .accessibilityValue
    ) {
        self.allowsAccessibility = allowsAccessibility
        self.allowsPaste = allowsPaste
        self.pasteVerification = pasteVerification
    }
}

enum InsertionAdapterCatalog {
    private static let accessibilityVerified = InsertionAdapterPolicy(
        allowsAccessibility: true,
        allowsPaste: true)
    private static let pasteFirst = InsertionAdapterPolicy(
        allowsAccessibility: false,
        allowsPaste: true,
        pasteVerification: .eventDelivery)

    static let accessibilityVerifiedBundleIDs: Set<String> = [
        "com.apple.Notes",
        "com.apple.mail",
        "com.apple.MobileSMS",
        "com.apple.iWork.Pages",
        "com.apple.TextEdit",
        "com.apple.dt.Xcode",
        "com.microsoft.Word",
        "com.microsoft.Outlook",
    ]

    static func policy(for bundleID: String?) -> InsertionAdapterPolicy {
        guard let bundleID, accessibilityVerifiedBundleIDs.contains(bundleID) else {
            return pasteFirst
        }
        return accessibilityVerified
    }
}
