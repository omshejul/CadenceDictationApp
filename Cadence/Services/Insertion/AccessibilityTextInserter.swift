import AppKit
import ApplicationServices
import Foundation

actor AccessibilityTextInserter: TextInserting {
    private enum DirectInsertionOutcome {
        case confirmed
        case unavailable
        case unconfirmedAfterMutation
    }

    private let contextReader: any ContextReading
    private let forcesPasteFallback: Bool
    private var completedIDs: Set<UUID> = []

    init(contextReader: any ContextReading, forcesPasteFallback: Bool = false) {
        self.contextReader = contextReader
        self.forcesPasteFallback = forcesPasteFallback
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
        if policy.allowsAccessibility, !forcesPasteFallback {
            switch await directInsert(
                request.text, allowsSelectionReplacement: request.allowsSelectionReplacement)
            {
            case .confirmed:
                completedIDs.insert(request.insertionID)
                return InsertionResult(
                    confirmed: true, strategy: .accessibility, recoveryReason: nil)
            case .unconfirmedAfterMutation:
                await copyToClipboard(request.text)
                return failed(.insertionUnconfirmed, strategy: .clipboardRecovery)
            case .unavailable:
                break
            }
        }
        if policy.allowsPaste,
            await paste(request.text, targetProcessID: request.originalFocus.processID)
        {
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

    private func directInsert(
        _ text: String, allowsSelectionReplacement: Bool
    ) async -> DirectInsertionOutcome {
        let system = AXUIElementCreateSystemWide()
        guard let app: AXUIElement = copyAttribute(system, kAXFocusedApplicationAttribute),
            let element: AXUIElement = copyAttribute(app, kAXFocusedUIElementAttribute),
            var insertionRange = readRange(element),
            let beforeValue: String = copyAttribute(element, kAXValueAttribute)
        else { return .unavailable }
        var settable = DarwinBoolean(false)
        guard
            AXUIElementIsAttributeSettable(element, kAXSelectedTextAttribute as CFString, &settable)
                == .success,
            settable.boolValue
        else { return .unavailable }
        if insertionRange.length > 0, !allowsSelectionReplacement {
            insertionRange = TextRange(
                location: insertionRange.location + insertionRange.length, length: 0)
            var collapsed = CFRange(location: insertionRange.location, length: 0)
            guard let collapsedValue = AXValueCreate(.cfRange, &collapsed),
                AXUIElementSetAttributeValue(
                    element, kAXSelectedTextRangeAttribute as CFString, collapsedValue) == .success
            else { return .unavailable }
        }
        guard
            let expectedValue = AccessibilityInsertionVerification.expectedValue(
                beforeValue: beforeValue, insertionRange: insertionRange, insertedText: text)
        else { return .unavailable }
        guard
            AXUIElementSetAttributeValue(
                element, kAXSelectedTextAttribute as CFString, text as CFString) == .success
        else { return .unavailable }
        for attempt in 0..<4 {
            let afterValue: String? = copyAttribute(element, kAXValueAttribute)
            if afterValue == expectedValue { return .confirmed }
            if attempt < 3 { try? await Task.sleep(for: .milliseconds(20)) }
        }
        return .unconfirmedAfterMutation
    }

    private func paste(_ text: String, targetProcessID: Int32?) async -> Bool {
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
        if let targetProcessID {
            _ = await MainActor.run {
                NSRunningApplication(processIdentifier: pid_t(targetProcessID))?.activate()
            }
            try? await Task.sleep(for: .milliseconds(40))
            down.postToPid(pid_t(targetProcessID))
            up.postToPid(pid_t(targetProcessID))
        } else {
            down.post(tap: .cghidEventTap)
            up.post(tap: .cghidEventTap)
        }
        try? await Task.sleep(for: .milliseconds(160))
        let afterValue = focusedValue()
        let confirmed: Bool
        if let beforeValue, let afterValue {
            confirmed = beforeValue != afterValue
        } else if let targetProcessID {
            let current = await contextReader.snapshot()
            confirmed = current.processID == targetProcessID
        } else {
            confirmed = false
        }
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

enum AccessibilityInsertionVerification {
    static func expectedValue(
        beforeValue: String, insertionRange: TextRange, insertedText: String
    ) -> String? {
        let value = beforeValue as NSString
        let range = NSRange(location: insertionRange.location, length: insertionRange.length)
        guard range.location >= 0, range.length >= 0, NSMaxRange(range) <= value.length else {
            return nil
        }
        return value.replacingCharacters(in: range, with: insertedText)
    }
}
