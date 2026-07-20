import Foundation

struct InsertionAdapterPolicy: Equatable, Sendable {
    let allowsAccessibility: Bool
    let allowsPaste: Bool
}

enum InsertionAdapterCatalog {
    static let standard = InsertionAdapterPolicy(allowsAccessibility: true, allowsPaste: true)

    private static let policies: [String: InsertionAdapterPolicy] = [
        "com.apple.Notes": standard,
        "com.apple.mail": standard,
        "com.apple.MobileSMS": standard,
        "com.apple.iWork.Pages": standard,
        "com.apple.TextEdit": standard,
        "com.apple.Safari": .init(allowsAccessibility: false, allowsPaste: true),
        "com.google.Chrome": .init(allowsAccessibility: false, allowsPaste: true),
        "org.mozilla.firefox": .init(allowsAccessibility: false, allowsPaste: true),
        "com.tinyspeck.slackmacgap": .init(allowsAccessibility: false, allowsPaste: true),
        "com.hnc.Discord": .init(allowsAccessibility: false, allowsPaste: true),
        "com.microsoft.teams2": .init(allowsAccessibility: false, allowsPaste: true),
        "notion.id": .init(allowsAccessibility: false, allowsPaste: true),
        "com.microsoft.VSCode": .init(allowsAccessibility: false, allowsPaste: true),
        "com.todesktop.230313mzl4w4u92": .init(allowsAccessibility: false, allowsPaste: true),
        "com.openai.codex": .init(allowsAccessibility: false, allowsPaste: true),
        "com.apple.dt.Xcode": standard,
        "com.apple.Terminal": .init(allowsAccessibility: false, allowsPaste: true),
        "com.googlecode.iterm2": .init(allowsAccessibility: false, allowsPaste: true),
        "com.microsoft.Word": standard,
        "com.microsoft.Outlook": standard,
    ]

    static func policy(for bundleID: String?) -> InsertionAdapterPolicy {
        bundleID.flatMap { policies[$0] } ?? standard
    }

    static var testedBundleIDs: Set<String> { Set(policies.keys) }
}
