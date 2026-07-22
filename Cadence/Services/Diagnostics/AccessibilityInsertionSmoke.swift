#if DEBUG
    import Foundation

    @MainActor
    enum AccessibilityInsertionSmoke {
        static func run(marker: String, forcePasteFallback: Bool = false) async {
            guard !marker.isEmpty else { return }
            let context = AccessibilityContextReader()
            let policyProvider: @Sendable (String?) -> InsertionAdapterPolicy
            if forcePasteFallback {
                policyProvider = { _ in
                    InsertionAdapterPolicy(
                        allowsAccessibility: false,
                        allowsPaste: true,
                        pasteVerification: .eventDelivery)
                }
            } else {
                policyProvider = { InsertionAdapterCatalog.policy(for: $0) }
            }
            let inserter = AccessibilityTextInserter(
                contextReader: context,
                policyProvider: policyProvider)
            record("scheduled accessibility=\(PermissionCenter.hasAccessibilityAccess)")

            var lastFocus = ""
            for _ in 0..<50 {
                let focus = await context.snapshot()
                let description = "\(focus.bundleID ?? "none")|\(focus.selection != nil)"
                if description != lastFocus {
                    record("focus=\(description)")
                    lastFocus = description
                }
                if focus.bundleID == "com.apple.TextEdit", focus.selection != nil {
                    let result = await inserter.insert(
                        InsertionRequest(
                            insertionID: UUID(), sessionID: SessionID(), text: marker,
                            originalFocus: focus, allowsSelectionReplacement: false))
                    record(
                        "result confirmed=\(result.confirmed) strategy=\(result.strategy.rawValue) reason=\(result.recoveryReason?.rawValue ?? "none")"
                    )
                    return
                }
                try? await Task.sleep(for: .milliseconds(200))
            }
            record(
                "no focused TextEdit document accessibility=\(PermissionCenter.hasAccessibilityAccess) lastFocus=\(lastFocus)"
            )
        }

        private static func record(_ value: String) {
            try? value.write(
                to: URL(fileURLWithPath: "/tmp/CadenceInsertionSmoke.txt"), atomically: true,
                encoding: .utf8)
        }
    }
#endif
