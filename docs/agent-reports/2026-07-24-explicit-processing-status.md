# Explicit processing status report

- Status: complete
- Files changed: dictation state and transcription events, coordinator/provider transition naming,
  capsule presentation, deterministic coordinator and capsule tests, and build status.
- Behavior implemented: the overlay now shows the actual waiting operation on the left of a
  dedicated header: finalizing the recording, transcribing audio, optional Luna post-processing, and
  pasting into the target app. The active microphone stays on the right. Active listening is
  communicated by the waveform alone, avoiding a redundant label. The glass pill remains dedicated to live,
  transcribed, or cleaned text. Empty captures no longer show an ellipsis or reserve text spacing;
  once listening ends, text no longer reserves an invisible waveform slot. The processing and
  microphone now share one centered, content-sized header row. With no stage tag, the microphone is
  centered and no empty metadata space is reserved. When a stage appears, the tag enters on the left
  and the microphone smoothly moves right inside the centered group instead of jumping to an
  opposite edge. The transcript remains below. Real panel size changes animate. The glass uses a
  fixed 15-point continuous corner radius, so multi-line transcripts become rounded rectangles
  rather than tall capsules. Active operations use a progress indicator. The misleading internal
  `recovering` state was replaced with an explicit final-transcription event and `transcribing`
  state.
- Tests run and exact results: the focused capsule suite passed 12 tests with no failures; `make
  lint` passed including the secret scan; `make test-fast` passed 109 tests with two
  intentionally gated live-microphone tests skipped and no failures; `make build` passed with Swift
  6 strict concurrency and warnings as errors.
- Known issues: very fast stages may transition between UI polling intervals; no artificial delay
  was added because the capsule should never make insertion slower merely to display a label.
- Cross-lane requests: none.
- Suggested next task: manually dictate once with Luna enabled and once disabled to confirm the
  visible sequence matches the selected setting.
