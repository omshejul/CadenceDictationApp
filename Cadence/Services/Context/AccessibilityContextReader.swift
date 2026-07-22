import AppKit
import ApplicationServices
import Foundation

actor AccessibilityContextReader: ContextReading {
    private var contextEnabled: Bool
    private let excludedBundleIDs: Set<String>
    private let financialBundleFragments = ["bank", "finance", "wallet", "1password", "lastpass"]

    init(contextEnabled: Bool = true, excludedBundleIDs: Set<String> = []) {
        self.contextEnabled = contextEnabled
        self.excludedBundleIDs = excludedBundleIDs
    }

    func setContextEnabled(_ enabled: Bool) { contextEnabled = enabled }

    func snapshot() async -> FocusSnapshot {
        let system = AXUIElementCreateSystemWide()
        guard let app: AXUIElement = copyAttribute(system, kAXFocusedApplicationAttribute),
            let element: AXUIElement = copyAttribute(app, kAXFocusedUIElementAttribute)
        else {
            return await unavailable()
        }
        var pid: pid_t = 0
        AXUIElementGetPid(app, &pid)
        let running = await MainActor.run { NSRunningApplication(processIdentifier: pid) }
        let bundleID = running?.bundleIdentifier
        let role: String? = copyAttribute(element, kAXRoleAttribute)
        let subrole: String? = copyAttribute(element, kAXSubroleAttribute)
        let secure =
            subrole == kAXSecureTextFieldSubrole as String
            || role == kAXSecureTextFieldSubrole as String
        let blocked =
            secure || !contextEnabled || excludedBundleIDs.contains(bundleID ?? "")
            || financialBundleFragments.contains { bundleID?.localizedCaseInsensitiveContains($0) == true }
        let selectedRange = readRange(element)
        let surroundingText: AccessibilityTextContext.SurroundingText?
        if !blocked, let value: String = copyAttribute(element, kAXValueAttribute), let selectedRange {
            surroundingText = AccessibilityTextContext.surroundingText(
                in: value, selection: selectedRange)
        } else {
            surroundingText = nil
        }
        let identifier: String? = copyAttribute(element, kAXIdentifierAttribute)
        return FocusSnapshot(
            processID: Int32(pid),
            bundleID: bundleID,
            elementIdentifier: identifier ?? "pid:\(pid):\(role ?? "unknown")",
            selection: selectedRange,
            beforeCursor: surroundingText?.before ?? "",
            afterCursor: surroundingText?.after ?? "",
            isSecure: secure,
            category: Self.category(for: bundleID)
        )
    }

    static func category(for bundleID: String?) -> AppCategory {
        let value = (bundleID ?? "").lowercased()
        if ["slack", "teams", "discord"].contains(where: value.contains) { return .workMessaging }
        if ["messages", "whatsapp", "signal"].contains(where: value.contains) { return .personalMessaging }
        if ["mail", "outlook"].contains(where: value.contains) { return .email }
        if ["xcode", "terminal", "iterm", "vscode", "cursor"].contains(where: value.contains) {
            return .codeTerminal
        }
        if ["chatgpt", "claude"].contains(where: value.contains) { return .aiPrompting }
        if ["pages", "word", "notion", "notes"].contains(where: value.contains) { return .longForm }
        return .other
    }

    private func unavailable() async -> FocusSnapshot {
        let application = await MainActor.run { NSWorkspace.shared.frontmostApplication }
        return FocusSnapshot(
            processID: application.map { Int32($0.processIdentifier) },
            bundleID: application?.bundleIdentifier,
            elementIdentifier: nil,
            selection: nil,
            beforeCursor: "",
            afterCursor: "",
            isSecure: false,
            category: .other
        )
    }
}

enum AccessibilityTextContext {
    struct SurroundingText: Equatable, Sendable {
        let before: String
        let after: String
    }

    static func surroundingText(
        in value: String,
        selection: TextRange,
        beforeLimit: Int = 500,
        afterLimit: Int = 200
    ) -> SurroundingText? {
        guard selection.location >= 0, selection.length >= 0,
            beforeLimit >= 0, afterLimit >= 0
        else { return nil }

        let utf16 = value.utf16
        guard
            let lowerUTF16 = utf16.index(
                utf16.startIndex, offsetBy: selection.location, limitedBy: utf16.endIndex),
            let upperUTF16 = utf16.index(
                lowerUTF16, offsetBy: selection.length, limitedBy: utf16.endIndex),
            let lower = String.Index(lowerUTF16, within: value),
            let upper = String.Index(upperUTF16, within: value),
            let lowerScalar = lower.samePosition(in: value.unicodeScalars),
            let upperScalar = upper.samePosition(in: value.unicodeScalars)
        else { return nil }

        let scalars = value.unicodeScalars
        let beforeCount = min(beforeLimit, scalars.distance(from: scalars.startIndex, to: lowerScalar))
        let afterCount = min(afterLimit, scalars.distance(from: upperScalar, to: scalars.endIndex))
        let beforeStart = scalars.index(lowerScalar, offsetBy: -beforeCount)
        let afterEnd = scalars.index(upperScalar, offsetBy: afterCount)
        return SurroundingText(
            before: String(scalars[beforeStart..<lowerScalar]),
            after: String(scalars[upperScalar..<afterEnd]))
    }
}

func copyAttribute<T>(_ element: AXUIElement, _ attribute: String) -> T? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else {
        return nil
    }
    return value as? T
}

func readRange(_ element: AXUIElement) -> TextRange? {
    guard let value: AXValue = copyAttribute(element, kAXSelectedTextRangeAttribute),
        AXValueGetType(value) == .cfRange
    else { return nil }
    var range = CFRange()
    guard AXValueGetValue(value, .cfRange, &range) else { return nil }
    return TextRange(location: range.location, length: range.length)
}
