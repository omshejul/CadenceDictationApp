import AppKit
import ApplicationServices
import Foundation

protocol PasteboardDelivering: Sendable {
    func paste(
        _ text: String,
        targetProcessID: Int32?,
        verification: PasteVerificationPolicy
    ) async -> Bool
    func copy(_ text: String) async
}

actor SystemPasteboardDelivery: PasteboardDelivering {
    private let contextReader: any ContextReading

    init(contextReader: any ContextReading) {
        self.contextReader = contextReader
    }

    func paste(
        _ text: String,
        targetProcessID: Int32?,
        verification: PasteVerificationPolicy
    ) async -> Bool {
        if let targetProcessID {
            let current = await contextReader.snapshot()
            guard current.processID == targetProcessID else { return false }
        }
        let beforeValue = focusedValue(processID: targetProcessID)
        let snapshot = await captureClipboard()
        let writeCount = await write(text)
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
        await restoreClipboard(snapshot, ifUnchangedSince: writeCount)
        return confirmed
    }

    func copy(_ text: String) async {
        _ = await write(text)
    }

    private func captureClipboard() async -> [[NSPasteboard.PasteboardType: Data]] {
        await MainActor.run {
            (NSPasteboard.general.pasteboardItems ?? []).map { item in
                Dictionary(
                    uniqueKeysWithValues: item.types.compactMap { type in
                        item.data(forType: type).map { (type, $0) }
                    })
            }
        }
    }

    private func write(_ text: String) async -> Int {
        await MainActor.run {
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.setString(text, forType: .string)
            return pasteboard.changeCount
        }
    }

    private func restoreClipboard(
        _ snapshot: [[NSPasteboard.PasteboardType: Data]],
        ifUnchangedSince writeCount: Int
    ) async {
        await MainActor.run {
            let pasteboard = NSPasteboard.general
            guard pasteboard.changeCount == writeCount else { return }
            pasteboard.clearContents()
            let restored = snapshot.map { values -> NSPasteboardItem in
                let item = NSPasteboardItem()
                for (type, data) in values { item.setData(data, forType: type) }
                return item
            }
            if !restored.isEmpty { pasteboard.writeObjects(restored) }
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

    private func post(_ step: KeyboardChordStep, source: CGEventSource) -> Bool {
        guard
            let event = CGEvent(
                keyboardEventSource: source, virtualKey: step.keyCode,
                keyDown: step.isKeyDown)
        else { return false }
        event.flags = step.flags
        event.post(tap: .cghidEventTap)
        return true
    }
}
