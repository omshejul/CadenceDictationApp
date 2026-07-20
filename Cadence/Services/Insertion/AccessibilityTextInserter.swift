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
    private let ownProcessID: Int32
    private let accessibilityTrusted: @Sendable () -> Bool
    private let applicationActivator: @Sendable (Int32) async -> Bool
    private let pasteOverride: (@Sendable (String, Int32?) async -> Bool)?
    private var completedIDs: Set<UUID> = []

    init(
        contextReader: any ContextReading,
        forcesPasteFallback: Bool = false,
        ownProcessID: Int32 = Int32(ProcessInfo.processInfo.processIdentifier),
        accessibilityTrusted: @escaping @Sendable () -> Bool = { AXIsProcessTrusted() },
        applicationActivator: @escaping @Sendable (Int32) async -> Bool =
            AccessibilityTextInserter.activateApplication,
        pasteOverride: (@Sendable (String, Int32?) async -> Bool)? = nil
    ) {
        self.contextReader = contextReader
        self.forcesPasteFallback = forcesPasteFallback
        self.ownProcessID = ownProcessID
        self.accessibilityTrusted = accessibilityTrusted
        self.applicationActivator = applicationActivator
        self.pasteOverride = pasteOverride
    }

    func insert(_ request: InsertionRequest) async -> InsertionResult {
        guard !completedIDs.contains(request.insertionID) else {
            return InsertionResult(confirmed: true, strategy: .accessibility, recoveryReason: nil)
        }
        guard accessibilityTrusted() else {
            await copyToClipboard(request.text)
            return failed(.accessibilityDenied)
        }
        guard !request.originalFocus.isSecure else { return failed(.secureField) }
        let observedFocus = await contextReader.snapshot()
        guard !observedFocus.isSecure else { return failed(.secureField) }
        guard
            let current = await resolvedFocus(
                original: request.originalFocus, observed: observedFocus)
        else {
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
            await paste(
                request.text,
                targetProcessID: request.originalFocus.processID,
                verification: policy.pasteVerification)
        {
            completedIDs.insert(request.insertionID)
            return InsertionResult(confirmed: true, strategy: .paste, recoveryReason: nil)
        }
        await copyToClipboard(request.text)
        return failed(.insertionUnconfirmed, strategy: .clipboardRecovery)
    }

    private func focusMatches(_ before: FocusSnapshot, _ after: FocusSnapshot) -> Bool {
        guard before.processID == after.processID else { return false }
        guard let originalElement = before.elementIdentifier else { return true }
        return originalElement == after.elementIdentifier && before.selection == after.selection
    }

    private func resolvedFocus(
        original: FocusSnapshot, observed: FocusSnapshot
    ) async -> FocusSnapshot? {
        if focusMatches(original, observed) { return observed }

        // A non-activating capsule should preserve focus, but macOS can briefly make Cadence
        // the focused application while a menu or app window is being dismissed. Only reclaim
        // focus from Cadence itself so an intentional switch to a third application is respected.
        guard observed.processID == ownProcessID,
            let targetProcessID = original.processID,
            targetProcessID != ownProcessID,
            await applicationActivator(targetProcessID)
        else { return nil }

        for attempt in 0..<12 {
            if attempt > 0 { try? await Task.sleep(for: .milliseconds(50)) }
            let restored = await contextReader.snapshot()
            if focusMatches(original, restored) { return restored }
            if let processID = restored.processID,
                processID != ownProcessID,
                processID != targetProcessID
            {
                return nil
            }
        }
        return nil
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

    private func paste(
        _ text: String,
        targetProcessID: Int32?,
        verification: PasteVerificationPolicy
    ) async -> Bool {
        if let pasteOverride { return await pasteOverride(text, targetProcessID) }

        if let targetProcessID {
            let current = await contextReader.snapshot()
            guard current.processID == targetProcessID else { return false }
        }
        let beforeValue = focusedValue(processID: targetProcessID)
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
        guard let source = CGEventSource(stateID: .hidSystemState) else { return false }
        for step in PasteKeyboardChord.steps {
            guard post(step, source: source) else { return false }
            try? await Task.sleep(for: .milliseconds(8))
        }

        var confirmed = false
        for _ in 0..<10 {
            try? await Task.sleep(for: .milliseconds(50))
            let afterValue = focusedValue(processID: targetProcessID)
            if AccessibilityInsertionVerification.pasteWasObserved(
                beforeValue: beforeValue, afterValue: afterValue, pastedText: text)
            {
                confirmed = true
                break
            }
        }
        if !confirmed, verification == .eventDelivery {
            confirmed = true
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

    private func post(
        _ step: KeyboardChordStep,
        source: CGEventSource
    ) -> Bool {
        guard
            let event = CGEvent(
                keyboardEventSource: source, virtualKey: step.keyCode,
                keyDown: step.isKeyDown)
        else { return false }
        event.flags = step.flags
        event.post(tap: .cghidEventTap)
        return true
    }

    private static func activateApplication(_ processID: Int32) async -> Bool {
        await MainActor.run {
            guard let application = NSRunningApplication(processIdentifier: pid_t(processID)) else {
                return false
            }
            return application.activate()
        }
    }

    private func focusedValue(processID: Int32?) -> String? {
        let application: AXUIElement
        if let processID {
            application = AXUIElementCreateApplication(pid_t(processID))
        } else {
            let system = AXUIElementCreateSystemWide()
            guard
                let focusedApplication: AXUIElement = copyAttribute(
                    system, kAXFocusedApplicationAttribute)
            else { return nil }
            application = focusedApplication
        }
        guard
            let element: AXUIElement = copyAttribute(
                application, kAXFocusedUIElementAttribute)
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

struct KeyboardChordStep: Equatable, Sendable {
    let keyCode: CGKeyCode
    let isKeyDown: Bool
    let flags: CGEventFlags
}

enum PasteKeyboardChord {
    static let steps = [
        KeyboardChordStep(keyCode: 55, isKeyDown: true, flags: .maskCommand),
        KeyboardChordStep(keyCode: 9, isKeyDown: true, flags: .maskCommand),
        KeyboardChordStep(keyCode: 9, isKeyDown: false, flags: .maskCommand),
        KeyboardChordStep(keyCode: 55, isKeyDown: false, flags: []),
    ]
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

    static func pasteWasObserved(
        beforeValue: String?, afterValue: String?, pastedText: String
    ) -> Bool {
        guard let afterValue, afterValue != beforeValue else { return false }
        let expectedText = pastedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !expectedText.isEmpty else { return false }
        return afterValue.contains(expectedText)
    }
}
