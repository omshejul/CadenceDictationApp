# Cadence requirements audit

Audit date: 2026-07-20

Legend: **Implemented** means the repository contains the feature and deterministic evidence. **Live verified** adds an external-service run. **Partial** identifies a specific missing clause. **External gate** requires credentials, permissions, hardware/app access, or a product decision outside safe repository work.

| ID | Status | Evidence and remaining gate |
|---|---|---|
| FR-001 | Implemented; manual gate | Global Fn/Control+Option monitors start and stop dictation without activating Cadence. A TCC-enabled supported-app run remains. |
| FR-002 | Implemented; manual gate | Dedicated hands-free toggle, Escape cancellation, persistent capsule state, 19-minute warning, 20-minute stop and selected-microphone disappearance finalization are present and policy-tested. Long-duration certification remains. |
| FR-003 | Live verified | Partial/final reconciliation, ordering, reconnect/replay and deduplication have tests. Generated 48 kHz stereo audio and the real selected microphone both convert to 24 kHz mono PCM; synthetic 24 kHz speech completed through the live Realtime transcription endpoint. |
| FR-004 | Live verified | Literal/Balanced/Polished, semantic protection and local fallback have deterministic tests; the live Responses cleanup preserved negation, number and email fixtures. |
| FR-005 | Implemented; manual gate | App classification, secure-field blocking and 500/200-character context bounds are implemented. Per-app Accessibility behavior remains in the compatibility matrix. |
| FR-006 | Live verified; matrix gate | Focus validation, Accessibility, paste, clipboard restore/recovery and data-driven adapters are implemented and tested. A separately gated signed XCUI test drives the production context reader/inserter against TextEdit, inserts a unique marker, and confirms the exact post-write value through Accessibility. Ambiguous post-mutation results fail to encrypted recovery without a duplicate paste attempt. The 99.5% supported-app matrix remains unmeasured. |
| FR-007 | Implemented | Encrypted recovery keeps the last 20 unconfirmed items for up to 24 hours with retry/copy/delete and migration tests. |
| FR-008 | Implemented for supported bindings | Fn and Control+Option are configurable; ambiguous transitions and the VoiceOver conflict are tested. Arbitrary third-party app shortcut conflicts cannot be enumerated reliably and remain a manual onboarding check. |
| FR-009 | Implemented; UI verified | The non-activating capsule exposes labeled listening, partial, processing, success and failure states. It defaults to bottom-center, drags, snaps to the nearest safe edge and persists normalized placement per display arrangement. Placement tests pass; the signed XCUI runner launches Cadence, loads its accessibility hierarchy, navigates the Hub sidebar and verifies the History search control. |
| FR-010 | Implemented; live verified | Key validation is live, storage uses Keychain, replace/remove cancels sessions, and redaction/secret scans pass. |
| FR-011 | Implemented | CRUD/search/sort/toggle/import/export/collisions/10k validation exist. History can record corrections, three repeated matches create a local suggestion, and only explicit Add persists a dictionary entry; Add/Dismiss and legacy migration are tested. |
| FR-012 | Implemented | Whole-phrase matching, variables, preview, CRUD, import/export, 4,000-character limits and collisions exist. Secret-like expansions fail closed until explicitly approved for the current app category; detection, category gating and legacy migration are tested. |
| FR-013 | Implemented | Local FTS history supports raw/cleaned text, search, copy, paste, cleanup retry, delete and retention; migration/retention tests pass. |
| FR-014 | Implemented; live matrix gate | Explicit and auto language controls, locale seed and accuracy guidance exist. The full launch-language/accent evaluation set remains external. |
| FR-015 | Implemented; manual gate | Dedicated Command Mode supports selection transform and caret generation, 10k limit, explicit accept/cancel, safe focus validation and undo/revert. Live target-app replacement remains. |
| FR-016 | Implemented; manual gate | Presets, up to eight additional custom transforms, live execution, line diff, accept/copy/retry/cancel/revert, optional per-transform global shortcuts and bundle-ID allowlists exist. Limits, collisions, legacy decoding and fail-closed allowlist behavior are tested; target-app execution remains in the manual matrix. |
| FR-017 | Implemented | Category defaults, per-bundle override precedence and custom instructions are persisted and tested. |
| FR-018 | Implemented | Multi-tab local editor, autosave, search, duplicate, export, copy, delete and global shortcut are present. Crash-recovery certification remains manual. |
| FR-019 | Implemented | Words today/week/all-time, time-saved formula, WPM, active days/streak, latency and app mix are local/content-free. Raw/final text is compared only in memory to attribute filler removal, repetition removal, formatting, dictionary and snippet actions; deterministic fixtures cover every category. |
| FR-020 | Implemented | Export includes compatibility/count/status/error-code data and excludes transcript, app identity, nearby text and credentials; adversarial redaction tests pass. |
| FR-021 | External gate | SQLite migrations are rollback-safe and Release is universal/hardened. Sparkle 2, signed stable/beta feeds, notarized artifacts, rollback fixtures and clean-Mac verification require the production update/signing lane explicitly deferred by the README. |

## End-to-end gate summary

The automated path now proves real-microphone capture and sample-rate conversion, provider transcription with synthetic speech, cleanup, state-machine orchestration, production Accessibility insertion into TextEdit with exact readback, recovery behavior, signed XCUI navigation, persistence, local performance budgets and universal packaging. A single joined user-spoken microphone → OpenAI → Accessibility insertion run, the supported-app matrix, latency/active-performance measurements and accessibility certification remain required before public-beta or GA claims.
