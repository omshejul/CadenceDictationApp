# Cadence requirements audit

Audit date: 2026-07-20

Legend: **Implemented** means the repository contains the feature and deterministic evidence. **Live verified** adds an external-service run. **Partial** identifies a specific missing clause. **External gate** requires credentials, permissions, hardware/app access, or a product decision outside safe repository work.

| ID | Status | Evidence and remaining gate |
|---|---|---|
| FR-001 | Implemented; manual gate | Global Fn/Control+Option monitors start and stop dictation without activating Cadence. A TCC-enabled supported-app run remains. |
| FR-002 | Implemented; manual gate | Dedicated hands-free toggle, Escape cancellation, persistent capsule state, 19-minute warning and 20-minute stop are present. Long-duration certification remains. |
| FR-003 | Live verified | Partial/final reconciliation, ordering, reconnect/replay and deduplication have tests. Synthetic 24 kHz speech completed through the live Realtime transcription endpoint. |
| FR-004 | Live verified | Literal/Balanced/Polished, semantic protection and local fallback have deterministic tests; the live Responses cleanup preserved negation, number and email fixtures. |
| FR-005 | Implemented; manual gate | App classification, secure-field blocking and 500/200-character context bounds are implemented. Per-app Accessibility behavior remains in the compatibility matrix. |
| FR-006 | Implemented; manual gate | Focus validation, Accessibility, paste, clipboard restore/recovery and data-driven adapters are implemented and tested with fakes. The 99.5% app-matrix target remains unmeasured. |
| FR-007 | Implemented | Encrypted recovery keeps the last 20 unconfirmed items for up to 24 hours with retry/copy/delete and migration tests. |
| FR-008 | Implemented for supported bindings | Fn and Control+Option are configurable; ambiguous transitions and the VoiceOver conflict are tested. Arbitrary third-party app shortcut conflicts cannot be enumerated reliably and remain a manual onboarding check. |
| FR-009 | Implemented; UI-runner gate | The non-activating bottom capsule exposes labeled listening, partial, processing, success and failure states. The XCUI assertion is written; this host stalls before worker materialization. |
| FR-010 | Implemented; live verified | Key validation is live, storage uses Keychain, replace/remove cancels sessions, and redaction/secret scans pass. |
| FR-011 | Implemented, one P1 detail partial | CRUD/search/sort/toggle/import/export/collisions/10k validation exist. Suggestions derived from repeated user corrections are not yet implemented because no correction signal is collected. |
| FR-012 | Partial | Whole-phrase matching, variables, preview, CRUD, import/export, 4,000-character limits and collisions exist. First-use, per-app-category confirmation for secret-like expansions is still missing. |
| FR-013 | Implemented | Local FTS history supports raw/cleaned text, search, copy, paste, cleanup retry, delete and retention; migration/retention tests pass. |
| FR-014 | Implemented; live matrix gate | Explicit and auto language controls, locale seed and accuracy guidance exist. The full launch-language/accent evaluation set remains external. |
| FR-015 | Implemented; manual gate | Dedicated Command Mode supports selection transform and caret generation, 10k limit, explicit accept/cancel, safe focus validation and undo/revert. Live target-app replacement remains. |
| FR-016 | Partial | Presets/custom transforms, live execution, line diff, accept/copy/retry/cancel/revert and a Command Mode shortcut exist. Optional shortcut and app allowlist fields for each custom transform are not implemented. |
| FR-017 | Implemented | Category defaults, per-bundle override precedence and custom instructions are persisted and tested. |
| FR-018 | Implemented | Multi-tab local editor, autosave, search, duplicate, export, copy, delete and global shortcut are present. Crash-recovery certification remains manual. |
| FR-019 | Implemented at acceptance-summary level | Words today/week/all-time, time-saved formula, WPM, active days/streak, latency and app mix are local/content-free. Detailed cleanup-action attribution is not yet collected. |
| FR-020 | Implemented | Export includes compatibility/count/status/error-code data and excludes transcript, app identity, nearby text and credentials; adversarial redaction tests pass. |
| FR-021 | External gate | SQLite migrations are rollback-safe and Release is universal/hardened. Sparkle 2, signed stable/beta feeds, notarized artifacts, rollback fixtures and clean-Mac verification require the production update/signing lane explicitly deferred by the README. |

## End-to-end gate summary

The automated path proves capture conversion independently, provider transcription with synthetic speech, cleanup, state-machine orchestration, insertion/recovery behavior through fakes, persistence and packaging. A single user-spoken microphone → OpenAI → Accessibility insertion run cannot be automated without granting app-specific macOS TCC permissions and supplying a live editable destination. That run, the supported-app matrix and performance/accessibility certification remain required before public-beta or GA claims.
