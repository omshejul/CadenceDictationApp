# Cadence build status

Last updated: 2026-07-20

## Current milestone

Status: **polished local alpha foundation; public beta and GA gates are not complete**.

The repository now contains a native Swift 6.3 macOS 14.4+ menu-bar app with a real end-to-end dictation pipeline and deterministic protocol fakes. It builds with strict concurrency, launches the Hub and non-activating capsule, and packages as an unsigned local archive.

## Implemented

- FR-001/002: global Fn push-to-talk monitor, Fn+Space hands-free toggle, visible state, cancellation, 19-minute warning, and 20-minute stop.
- FR-003: OpenAI Realtime WebSocket adapter, 24 kHz PCM capture/conversion, delta projection, completed-item reconciliation, stale-session filtering, and idempotent insertion.
- FR-004/005: Responses cleanup using `gpt-5.6-terra`, versioned prompt, protected entities, semantic guard, deterministic fallback, bounded Accessibility context, secure-field and excluded-category blocking.
- FR-006/007: focus revalidation, bounded Accessibility insertion, verified paste fallback, clipboard race-safe restore, SQLite recovery queue, and clipboard recovery.
- FR-009/010: non-activating capsule, menu-bar app, first-run permission/key/shortcut/practice onboarding, Keychain credential lifecycle, and current OpenAI capability validation.
- FR-011/012/013: dictionary, snippets and variables, collision validation, local personalization persistence, SQLite history/search/delete, and keep/24-hour/never retention.
- FR-014/017/018/019: language and cleanup controls, category style profiles, local scratchpads, and content-free local insights.
- Hub surfaces exist in the required order for Home, History, Scratchpad, Dictionary, Snippets, Styles, Transforms, Insights, and Settings.
- Tooling includes XcodeGen, bootstrap/build/test/lint/run/package commands, strict secret scanning, local packaging, ADR/report templates, and localization catalog.

## Verified

- `make lint`: pass.
- `make test-fast`: 13 tests, 0 failures. Covers semantic guard, OpenAI event/response contracts, dictionary/snippet matching, SQLite retention, successful insertion, failed-insertion recovery, and out-of-order final events.
- `make build`: pass with Swift 6 strict concurrency and warnings as errors.
- `make package`: pass; produces `build/Cadence-local.zip`.
- Manual launched-app smoke: Hub and floating capsule rendered successfully from the ad-hoc local build on macOS 26.5 / Apple Silicon.
- Current official OpenAI catalog confirms `gpt-realtime-whisper`, `gpt-5.6-terra`, Responses API, and reasoning effort `none`.

## Remaining before public beta / GA

- Live microphone/OpenAI/Accessibility smoke into TextEdit and the supported-app matrix require the user's real API account plus macOS TCC grants.
- The XCTest UI test is implemented, but the local runner cannot load it under ad-hoc signing because the runner and test bundle have different Team IDs. Run `make test-ui` after configuring one Apple Development team identity.
- Command Mode, actual transform execution/diff/revert, import/export, diagnostics export, launch-at-login, encrypted recovery-at-rest, compatibility adapters, reconnect backoff, performance profiling, and the complete accessibility audit remain.
- Signed/notarized distribution, Sparkle updates, clean-Mac testing, final brand/icon, pricing/legal decisions, and store/release work remain external release gates.
- PRD latency, CPU, memory, 99.5% insertion, 99.9% crash-free, and full supported-app thresholds have not yet been measured.

