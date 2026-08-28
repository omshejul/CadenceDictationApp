# Cadence build status

Last updated: 2026-08-28

## Current milestone

Status: **focused local dictation alpha with live OpenAI verification; optional product layers are intentionally removed**.

Cadence is a native Swift 6 macOS 14.4+ menu-bar application with a working capture → streaming preview → committed Realtime final transcription → semantic cleanup → context-aware insertion → history/recovery pipeline. It builds under strict concurrency, launches as a menu-bar agent with a non-activating capsule and Hub, and packages as a verified arm64+x86_64 local archive.

## Implemented

- Global Fn or Control+Option push-to-talk, VoiceOver conflict handling, and cancellation.
- Real Core Audio input enumeration and selection, AVAudioEngine capture, Bluetooth-safe voice-processing selection and teardown, 24 kHz mono PCM conversion, Realtime far-field noise reduction, and metering.
- OpenAI Realtime transcription using the verified `intent=transcription` WebSocket connection. `gpt-live-transcribe` at `minimal` streams the preview. On release, Cadence updates that same session to `gpt-transcribe`, waits for `session.updated`, and commits the already-buffered turn. This preserves a high-accuracy completed transcript without a second audio upload. Ordering, session-update timeout, commit timeout, reconnect/backoff, buffered replay, duplicate protection, and failure recovery remain bounded.
- Lossless release finalization: capture returns a final sequence checkpoint and the coordinator waits for every emitted chunk to reach transcription before commit.
- Responses formatting using `gpt-5.6-luna` with reasoning effort `low`, contextual ASR-error repair, retryable HTTP handling, protected entities, semantic validation, literal fallback, three cleanup modes, and app context bounds. Nearby text is collected only when both Luna post-processing and app context are enabled.
- Accessibility context and insertion with permission preflight, secure-field blocking, focus revalidation, system-level paste delivery for web/Electron editors, observable native-app verification, clipboard restoration, encrypted recovery, retry/copy, and last-20/24-hour limits.
- Onboarding for microphone, Accessibility, key validation, shortcut choice and practice; Keychain credential replace/remove cancels active provider work.
- SQLite history with FTS5 search, copy, paste again, deletion, retention enforcement, and encrypted recovery-at-rest.
- A minimal home surface with shortcut, history, recovery, and local usage totals, plus API key, microphone, language, formatting, context, retention, and permission settings. The app-context control is shown only while Luna post-processing is enabled.
- A non-activating bottom-center capsule with recording waveform and actionable pipeline states.
- Explicit progress in the header for every real waiting stage after listening: finalizing captured
  audio, committed transcription, optional Luna post-processing, and target-app paste. The
  waveform alone indicates active listening, and the glass pill remains dedicated to the transcript
  itself.
- A single centered, content-sized header shows only the active microphone while listening. When a
  processing stage appears, its tag is inserted to the left and the microphone smoothly shifts
  right within the centered group; neither item is pinned to an outer edge. The transcript remains
  directly below, empty placeholders and spacing are omitted, and wrapped text uses a capped
  rounded-rectangle glass shape.
- Locale-seeded language, microphone/shortcut/retention persistence, content-free recording diagnostics, and universal Release architectures.

## Verification completed

- `make lint`: passes, including swift-format and secret checks.
- `make test-fast`: 103 deterministic unit, integration and protocol-contract tests pass with two intentionally gated live-microphone checks skipped and no failures. Coverage includes state transitions, app-context privacy gating, explicit processing-stage presentation, audio drain ordering, acknowledged Realtime model switching, reconnect timing, semantic fallback, Accessibility insertion, persistence, diagnostics, and the complete fake pipeline.
- `make test-live`: the live microphone target compiles cleanly but its two tests skip because the Cadence test host does not currently have microphone permission. OpenAI Responses returns HTTP 200 from `gpt-5.6-luna`. OpenAI Realtime streams visible text with `gpt-live-transcribe`, switches the same acknowledged session to `gpt-transcribe`, and preserves both the first fixture keyword and final spoken word. Five repeated release-to-final runs on 2026-08-28 completed in 991 to 1,257 ms.
- `make build`: passes with Swift 6 strict concurrency and warnings as errors.
- `make package`: builds and Developer ID-signs Release, verifies both arm64 and x86_64 slices, notarizes and staples the app and DMG, runs Gatekeeper checks, and creates `build/Cadence-0.1.7.dmg`.
- Local performance tests retain the FTS history and capsule-placement budgets; release packaging performance remains to be remeasured after simplification.
- Manual launched-app smoke: the Hub and floating capsule render from the local build.
- `make test-ui`: all three permission-independent tests pass with the installed Apple Development identity and its certificate OU as the real Team ID. The signed runner launches Cadence, loads its accessibility hierarchy, verifies the menu-bar lifecycle, and navigates between Home and Settings with Command-1/Command-2. The separately gated live TextEdit insertion cases are not selected in this lane.
- `make test-insertion`: passes. The Debug-only, content-free live gate focuses a real TextEdit document, invokes Cadence's production `AccessibilityContextReader` and `AccessibilityTextInserter`, inserts a unique marker, and confirms the exact post-write value through Accessibility. Production direct insertion now distinguishes unavailable, confirmed, and unconfirmed-after-mutation outcomes so an ambiguous write cannot trigger a duplicate paste fallback.

## Remaining gates

- Complete a joined user-spoken microphone → OpenAI → TextEdit dictation and the full supported-app/microphone/display matrix. The isolated live microphone, OpenAI protocol, signed UI automation, and production TextEdit insertion gates pass.
- Measure shortcut, network, finalization and insertion p50/p95, active UI CPU, frame-rate, insertion-success and crash-free thresholds; run keyboard-only, VoiceOver, Reduce Motion, Increase Contrast and focus audits. Automated idle CPU/memory and local data-path benchmarks already pass.
- FR-021 still requires Sparkle 2, update signing keys, feed and channels, plus update rollback testing. Direct-download releases now have Developer ID signing, Apple notarization, stapled tickets, and Gatekeeper verification.
- Final icon/brand, pricing/legal decisions and public distribution actions remain owner decisions under the README stop conditions.
