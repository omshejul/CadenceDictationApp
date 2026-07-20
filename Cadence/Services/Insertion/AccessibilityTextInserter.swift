import AppKit
import ApplicationServices
import Foundation

actor AccessibilityTextInserter: TextInserting {
    private let contextReader: any ContextReading
    private var completedIDs: Set<UUID> = []

    init(contextReader: any ContextReading) {
        self.contextReader = contextReader
    }

    func insert(_ request: InsertionRequest) async -> InsertionResult {
        guard !completedIDs.contains(request.insertionID) else {
            return InsertionResult(confirmed: true, strategy: .accessibility, recoveryReason: nil)
        }
        let current = await contextReader.snapshot()
        guard !current.isSecure else { return failed(.secureField) }
        guard focusMatches(request.originalFocus, current) else {
            await copyToClipboard(request.text)
            return failed(.focusChanged, strategy: .clipboardRecovery)
        }
        let policy = InsertionAdapterCatalog.policy(for: current.bundleID)
        if policy.allowsAccessibility,
            directInsert(request.text, allowsSelectionReplacement: request.allowsSelectionReplacement)
        {
            completedIDs.insert(request.insertionID)
            return InsertionResult(confirmed: true, strategy: .accessibility, recoveryReason: nil)
        }
        if policy.allowsPaste, await paste(request.text) {
            completedIDs.insert(request.insertionID)
            return InsertionResult(confirmed: true, strategy: .paste, recoveryReason: nil)
        }
        await copyToClipboard(request.text)
        return failed(.insertionUnconfirmed, strategy: .clipboardRecovery)
    }

    private func focusMatches(_ before: FocusSnapshot, _ after: FocusSnapshot) -> Bool {
        before.processID == after.processID
            && before.elementIdentifier == after.elementIdentifier
            && before.selection == after.selection
    }

    private func directInsert(_ text: String, allowsSelectionReplacement: Bool) -> Bool {
        let system = AXUIElementCreateSystemWide()
        guard let app: AXUIElement = copyAttribute(system, kAXFocusedApplicationAttribute),
            let element: AXUIElement = copyAttribute(app, kAXFocusedUIElementAttribute),
            let range = readRange(element)
        else { return false }
        var settable = DarwinBoolean(false)
        guard
            AXUIElementIsAttributeSettable(element, kAXSelectedTextAttribute as CFString, &settable)
                == .success,
            settable.boolValue
        else { return false }
        if range.length > 0, !allowsSelectionReplacement {
            var collapsed = CFRange(location: range.location + range.length, length: 0)
            guard let collapsedValue = AXValueCreate(.cfRange, &collapsed),
                AXUIElementSetAttributeValue(
                    element, kAXSelectedTextRangeAttribute as CFString, collapsedValue) == .success
            else { return false }
        }
        return AXUIElementSetAttributeValue(element, kAXSelectedTextAttribute as CFString, text as CFString)
            == .success
    }

    private func paste(_ text: String) async -> Bool {
        let beforeValue = focusedValue()
        let snapshot = await MainActor.run {
            () -> (items: [[NSPasteboard.PasteboardType: Data]], count: Int) in
            let pasteboard = NSPasteboard.general
            let items = (pasteboard.pasteboardItems ?? []).map { item in
                Dictionary(
                    uniqueKeysWithValues: item.types.compactMap { type in
                        item.data(forType: type).map { (type, $0) }
                    })
            }
            return (items, pasteboard.changeCount)
        }
        let writeCount = await MainActor.run { () -> Int in
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.setString(text, forType: .string)
            return pasteboard.changeCount
        }
        guard let source = CGEventSource(stateID: .combinedSessionState),
            let down = CGEvent(keyboardEventSource: source, virtualKey: 9, keyDown: true),
            let up = CGEvent(keyboardEventSource: source, virtualKey: 9, keyDown: false)
        else { return false }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
        try? await Task.sleep(for: .milliseconds(80))
        let afterValue = focusedValue()
        let confirmed = beforeValue != nil && afterValue != nil && beforeValue != afterValue
        await MainActor.run {
            let pasteboard = NSPasteboard.general
            guard pasteboard.changeCount == writeCount else { return }
            pasteboard.clearContents()
            let restored = snapshot.items.map { values -> NSPasteboardItem in
                let item = NSPasteboardItem()
                for (type, data) in values { item.setData(data, forType: type) }
                return item
            }
            if !restored.isEmpty { pasteboard.writeObjects(restored) }
        }
        return confirmed
    }

    private func focusedValue() -> String? {
        let system = AXUIElementCreateSystemWide()
        guard let app: AXUIElement = copyAttribute(system, kAXFocusedApplicationAttribute),
            let element: AXUIElement = copyAttribute(app, kAXFocusedUIElementAttribute)
        else { return nil }
        return copyAttribute(element, kAXValueAttribute)
    }

    private func copyToClipboard(_ text: String) async {
        await MainActor.run {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        }
    }

    private func failed(
        _ reason: RecoveryReason,
        strategy: InsertionStrategy = .clipboardRecovery
    ) -> InsertionResult {
        InsertionResult(confirmed: false, strategy: strategy, recoveryReason: reason)
    }
}
