# Cadence engineering rules

- Read `.dev/DEV.md` when present, then `README.md` and `docs/cadence-prd.md`.
- Build a native macOS 14.4+ SwiftUI/AppKit application with Swift 6 strict concurrency.
- Preserve completed customer text through insertion, clipboard, or recovery.
- Never log or persist credentials, audio, transcript, context, selection, or clipboard content outside the explicit local retention path.
- Keep `Core` Foundation-only. Features depend on protocols; concrete services do not import SwiftUI.
- Use deterministic fakes for tests. Live microphone, Accessibility, Keychain, and network checks are manual-only.
- Run secret scan, formatting lint, fast tests, and build before reporting completion.

