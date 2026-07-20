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
        var before = ""
        var after = ""
        if !blocked, let value: String = copyAttribute(element, kAXValueAttribute), let selectedRange {
            let scalars = Array(value.unicodeScalars)
            let start = min(max(0, selectedRange.location), scalars.count)
            let end = min(max(start, start + selectedRange.length), scalars.count)
            before = String(String.UnicodeScalarView(scalars[max(0, start - 500)..<start]))
            after = String(String.UnicodeScalarView(scalars[end..<min(scalars.count, end + 200)]))
        }
        let identifier: String? = copyAttribute(element, kAXIdentifierAttribute)
        return FocusSnapshot(
            processID: Int32(pid),
            bundleID: bundleID,
            elementIdentifier: identifier ?? "pid:\(pid):\(role ?? "unknown")",
            selection: selectedRange,
            beforeCursor: before,
            afterCursor: after,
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
