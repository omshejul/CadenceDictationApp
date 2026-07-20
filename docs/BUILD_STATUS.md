# Cadence build status

Last updated: 2026-07-20

## Current milestone

Status: **feature-complete local alpha with live OpenAI verification; public-beta and GA certification remain**.

Cadence is a native Swift 6 macOS 14.4+ menu-bar application with a working capture → Realtime transcription → semantic cleanup → context-aware insertion → history/recovery pipeline. It builds under strict concurrency, launches as a menu-bar agent with a non-activating capsule and Hub, and packages as a verified arm64+x86_64 local archive.

## Implemented

- Global Fn or Control+Option push-to-talk, dedicated hands-free toggle, Command Mode, Scratchpad and per-transform shortcuts, VoiceOver conflict handling, cancellation, and the 19/20-minute hands-free limit.
- Real Core Audio input enumeration and selection, AVAudioEngine voice-processed capture with compatibility fallback, 24 kHz mono PCM conversion, Realtime far-field noise reduction, high-accuracy noisy-speech retry, metering, missing-selected-device fallback, and safe hands-free finalization if the selected microphone disconnects.
- OpenAI Realtime transcription using the verified `intent=transcription` WebSocket connection with nested `gpt-realtime-whisper`, partial/final ordering, commit timeout, bounded reconnect/backoff, buffered replay, and stale-session/duplicate protection.
- Responses cleanup and transforms using `gpt-5.6-terra` with reasoning effort `low`, contextual ASR-error repair, retryable HTTP handling, protected entities, semantic validation, literal fallback, three cleanup modes, styles, and app context bounds.
- Accessibility context and insertion with permission preflight, secure-field blocking, focus revalidation, system-level paste delivery for web/Electron editors, observable native-app verification, clipboard restoration, encrypted recovery, retry/copy, and last-20/24-hour limits.
- Onboarding for microphone, Accessibility, key validation, shortcut choice and practice; Keychain credential replace/remove cancels active provider work.
- Dictionary, snippets/variables, collision validation, import/export, search/sort/edit/toggle/duplicate/delete, 10,000-entry validation, correction-derived suggestions, and per-app-category approval for secret-like snippet expansions.
- SQLite history with append-only migrations, FTS5 search, raw/cleaned comparison, retry cleanup, paste again, dictionary/snippet actions, deletion, retention enforcement, repair, and encrypted recovery-at-rest.
- Command Mode for selected-text replacement or caret generation with explicit review, maximum selection, line diff, copy/retry/accept/cancel, one-step undo, and revert.
- Category and per-app style overrides; eight custom transforms with optional shortcut and app allowlist; multi-tab local Scratchpad with autosave/search/duplicate/copy/export; local content-free Insights, cleanup-action attribution, and Diagnostics.
- A draggable non-activating capsule that snaps to the nearest safe edge and persists normalized placement per display arrangement.
- Launch at login, locale-seeded explicit/auto language, microphone/shortcut/retention persistence, reset/repair tools, redacted diagnostics, and universal Release architectures.

## Verification completed

- `make lint`: passes, including swift-format and secret checks.
- `make test-fast`: 59 deterministic unit, integration and protocol-contract tests pass with one intentionally gated live-microphone skip and no failures. Coverage includes state transitions, out-of-order provider events, Realtime endpoint/model placement, reconnect schedule, retry timing, semantic fallback, generated 48 kHz stereo → 24 kHz mono sample-rate conversion, command replacement safety, Accessibility insertion readback and UTF-16 ranges, insertion adapter selection, shortcut gesture state, transform allowlists, correction suggestions, secret-like snippet approvals, capsule placement, microphone disappearance, cleanup attribution, personalization archive migration/validation, SQLite migration/FTS/retention/encryption/repair, diagnostics redaction, and text diff.
- `make test-live`: the authorized Cadence test host captures the real selected microphone and produces 24 kHz mono PCM; OpenAI Responses returns HTTP 200 from `gpt-5.6-terra`; OpenAI Realtime accepts synthetic 24 kHz PCM and returns a completed `gpt-realtime-whisper` transcript.
- `make build`: passes with Swift 6 strict concurrency and warnings as errors.
- `make package`: builds Release, verifies both arm64 and x86_64 slices, and creates `build/Cadence-local.zip`.
- `make performance`: passes the automated local budgets at 36,272 KB peak idle RSS (35.4 MiB) and 0.00% average idle CPU. Release-mode local benchmarks complete 10,000-entry dictionary activation in about 43 ms, 1,000 FTS searches in about 75 ms, and 100,000 capsule-placement calculations in about 66 ms.
- Manual launched-app smoke: the Hub and floating capsule render from the local build.
- `make test-ui`: passes with the installed Apple Development identity and its certificate OU as the real Team ID. The signed runner launches Cadence, loads its accessibility hierarchy, navigates from Home to History through the sidebar, and verifies the labeled search field. The separately gated live TextEdit insertion case is not selected in this permission-independent lane.
- `make test-insertion`: passes. The Debug-only, content-free live gate focuses a real TextEdit document, invokes Cadence's production `AccessibilityContextReader` and `AccessibilityTextInserter`, inserts a unique marker, and confirms the exact post-write value through Accessibility. Production direct insertion now distinguishes unavailable, confirmed, and unconfirmed-after-mutation outcomes so an ambiguous write cannot trigger a duplicate paste fallback.

## Remaining gates

- Complete a joined user-spoken microphone → OpenAI → TextEdit dictation and the full supported-app/microphone/display matrix. The isolated live microphone, OpenAI protocol, signed UI automation, and production TextEdit insertion gates pass.
- Measure shortcut, network, finalization and insertion p50/p95, active UI CPU, frame-rate, insertion-success and crash-free thresholds; run keyboard-only, VoiceOver, Reduce Motion, Increase Contrast and focus audits. Automated idle CPU/memory and local data-path benchmarks already pass.
- FR-021 remains an external release lane: configure Sparkle 2, update signing keys/feed and channels; sign, notarize and verify on a clean Mac; exercise update rollback. A local Developer ID identity alone is not sufficient to invent the production feed or release policy.
- Final icon/brand, pricing/legal decisions and public distribution actions remain owner decisions under the README stop conditions.
