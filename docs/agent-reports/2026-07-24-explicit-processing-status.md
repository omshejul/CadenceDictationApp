# Explicit processing status report

- Status: complete
- Files changed: dictation state and transcription events, coordinator/provider transition naming,
  capsule presentation, deterministic coordinator and capsule tests, and build status.
- Behavior implemented: the overlay now shows the actual active operation in a dedicated row above
  the microphone name: listening, finalizing the recording, transcribing audio, optional Luna
  post-processing, and pasting into the target app. The glass pill remains dedicated to live,
  transcribed, or cleaned text. Active operations use a progress indicator. The misleading internal
  `recovering` state was replaced with an explicit final-transcription event and `transcribing`
  state.
- Tests run and exact results: focused capsule and coordinator suites passed 25 tests with no
  failures; `make lint` passed including the secret scan; `make test-fast` passed 103 tests with two
  intentionally gated live-microphone tests skipped and no failures; `make build` passed with Swift
  6 strict concurrency and warnings as errors.
- Known issues: very fast stages may transition between UI polling intervals; no artificial delay
  was added because the capsule should never make insertion slower merely to display a label.
- Cross-lane requests: none.
- Suggested next task: manually dictate once with Luna enabled and once disabled to confirm the
  visible sequence matches the selected setting.
