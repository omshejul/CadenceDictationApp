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
    static let standard = InsertionAdapterPolicy(allowsAccessibility: true, allowsPaste: true)

    private static let policies: [String: InsertionAdapterPolicy] = [
        "com.apple.Notes": standard,
        "com.apple.mail": standard,
        "com.apple.MobileSMS": standard,
        "com.apple.iWork.Pages": standard,
        "com.apple.TextEdit": standard,
        "com.apple.Safari": eventDeliveredPaste,
        "com.google.Chrome": eventDeliveredPaste,
        "company.thebrowser.Browser": eventDeliveredPaste,
        "org.mozilla.firefox": eventDeliveredPaste,
        "com.tinyspeck.slackmacgap": eventDeliveredPaste,
        "com.hnc.Discord": eventDeliveredPaste,
        "com.microsoft.teams2": eventDeliveredPaste,
        "notion.id": eventDeliveredPaste,
        "com.microsoft.VSCode": eventDeliveredPaste,
        "com.todesktop.230313mzl4w4u92": eventDeliveredPaste,
        "com.openai.codex": eventDeliveredPaste,
        "com.apple.dt.Xcode": standard,
        "com.apple.Terminal": eventDeliveredPaste,
        "com.googlecode.iterm2": eventDeliveredPaste,
        "com.microsoft.Word": standard,
        "com.microsoft.Outlook": standard,
    ]

    private static let eventDeliveredPaste = InsertionAdapterPolicy(
        allowsAccessibility: false,
        allowsPaste: true,
        pasteVerification: .eventDelivery)

    static func policy(for bundleID: String?) -> InsertionAdapterPolicy {
        bundleID.flatMap { policies[$0] } ?? standard
    }

    static var testedBundleIDs: Set<String> { Set(policies.keys) }
}
