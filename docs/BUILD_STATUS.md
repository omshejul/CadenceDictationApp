# Cadence build status

Last updated: 2026-07-20

## Current milestone

Status: **feature-complete local alpha with live OpenAI verification; public-beta and GA certification remain**.

Cadence is a native Swift 6 macOS 14.4+ menu-bar application with a working capture → Realtime transcription → semantic cleanup → context-aware insertion → history/recovery pipeline. It builds under strict concurrency, launches as a menu-bar agent with a non-activating capsule and Hub, and packages as a verified arm64+x86_64 local archive.

## Implemented

- Global Fn or Control+Option push-to-talk, dedicated hands-free toggle, Command Mode and Scratchpad shortcuts, VoiceOver conflict handling, cancellation, and the 19/20-minute hands-free limit.
- Real Core Audio input enumeration and selection, AVAudioEngine capture, 24 kHz mono PCM conversion, metering, and missing-selected-device fallback.
- OpenAI Realtime transcription using the verified `intent=transcription` WebSocket connection with nested `gpt-realtime-whisper`, partial/final ordering, commit timeout, bounded reconnect/backoff, buffered replay, and stale-session/duplicate protection.
- Responses cleanup and transforms using `gpt-5.6-terra` with reasoning effort `none`, retryable HTTP handling, protected entities, semantic validation, literal fallback, three cleanup modes, styles, and app context bounds.
- Accessibility context and insertion with secure-field blocking, focus revalidation, app-specific strategy adapters, verified paste fallback, clipboard restoration, encrypted recovery, retry/copy, and last-20/24-hour limits.
- Onboarding for microphone, Accessibility, key validation, shortcut choice and practice; Keychain credential replace/remove cancels active provider work.
- Dictionary, snippets/variables, collision validation, import/export, search/sort/edit/toggle/duplicate/delete, and 10,000-entry validation.
- SQLite history with append-only migrations, FTS5 search, raw/cleaned comparison, retry cleanup, paste again, dictionary/snippet actions, deletion, retention enforcement, repair, and encrypted recovery-at-rest.
- Command Mode for selected-text replacement or caret generation with explicit review, maximum selection, line diff, copy/retry/accept/cancel, one-step undo, and revert.
- Category and per-app style overrides; multi-tab local Scratchpad with autosave/search/duplicate/copy/export; local content-free Insights and Diagnostics.
- Launch at login, locale-seeded explicit/auto language, microphone/shortcut/retention persistence, reset/repair tools, redacted diagnostics, and universal Release architectures.

## Verification completed

- `make lint`: passes, including swift-format and secret checks.
- `make test-fast`: deterministic unit, integration and protocol-contract suite passes. Coverage includes state transitions, out-of-order provider events, Realtime endpoint/model placement, reconnect schedule, retry timing, semantic fallback, command replacement safety, insertion adapter selection, shortcut gesture state, dictionary/snippet/style precedence, personalization archive merge/validation, SQLite migration/FTS/retention/encryption/repair, diagnostics redaction, and text diff.
- `make test-live`: OpenAI Responses returns HTTP 200 from `gpt-5.6-terra`; OpenAI Realtime accepts synthetic 24 kHz PCM and returns a completed `gpt-realtime-whisper` transcript. The app-specific microphone capture case skips until macOS grants TCC access to the Cadence test host.
- `make build`: passes with Swift 6 strict concurrency and warnings as errors.
- `make package`: builds Release, verifies both arm64 and x86_64 slices, and creates `build/Cadence-local.zip`.
- Manual launched-app smoke: the Hub and floating capsule render from the local build.
- UI-test signing: the test script discovers an installed Apple Development identity and uses its real Team ID, fixing the prior ad-hoc Team ID loader rejection. On this host, Xcode then stalls before worker materialization, so the UI assertion still needs an authorized interactive runner.

## Remaining gates

- Grant Cadence microphone, Accessibility and Automation permissions, then complete a user-spoken dictation into TextEdit and run the full supported-app/microphone/display matrix.
- Measure the PRD latency, CPU, memory, frame-rate, insertion-success and crash-free thresholds; run keyboard-only, VoiceOver, Reduce Motion, Increase Contrast and focus audits.
- Complete the detailed GA clauses tracked in `docs/REQUIREMENTS_AUDIT.md`: secret-like snippet first-use confirmation, correction-derived dictionary suggestions, and per-custom-transform shortcut/app allowlist configuration.
- FR-021 remains an external release lane: configure Sparkle 2, update signing keys/feed and channels; sign, notarize and verify on a clean Mac; exercise update rollback. A local Developer ID identity alone is not sufficient to invent the production feed or release policy.
- Final icon/brand, pricing/legal decisions and public distribution actions remain owner decisions under the README stop conditions.
