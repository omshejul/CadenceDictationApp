# Notarized release report

- Status: complete
- Files changed: release packaging, version metadata, build status, and release notes.
- Behavior implemented: the release package submits the signed app and DMG to Apple, waits for acceptance, staples both tickets, and rejects artifacts that fail stapler or Gatekeeper verification.
- Tests run and exact results: `zsh -n Scripts/package.sh` passed; `git diff --check` passed; `make lint` passed including the secret scan; `make test-fast` passed 103 tests with two gated microphone tests skipped and no failures; `make build` passed with Swift 6 strict concurrency and warnings as errors. Apple submission and Gatekeeper artifact checks run only after this change reaches GitHub `main`.
- Known issues: Sparkle updates and clean-Mac compatibility testing remain separate FR-021 work.
- Cross-lane requests: none.
- Suggested next task: configure and test the signed Sparkle update feed.
