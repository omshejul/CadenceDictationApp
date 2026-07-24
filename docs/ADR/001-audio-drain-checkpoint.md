# ADR: Sequence checkpoint for lossless audio finalization

- Status: accepted
- Date: 2026-07-24

## Context

Microphone callbacks, the asynchronous chunk stream, and the transcription actor run on separate
executors. Stopping capture previously invalidated the active session before queued callbacks were
drained, and transcription commit immediately froze its buffered chunks. A final spoken phrase could
therefore appear in the Realtime preview but be absent from the high-accuracy request.

A fixed delay cannot prove that all captured audio arrived, and the chunk stream's
`bufferingNewest` policy could silently discard customer audio when its consumer lagged.

## Decision

`AudioCapturing.stop()` returns an `AudioCaptureCheckpoint` containing the stopped session and the
last emitted chunk sequence. The capture service creates this checkpoint on its serial callback queue
after capture teardown, without invalidating the session before callbacks already ahead of the stop
operation run.

The coordinator tracks the last chunk successfully appended to the transcriber. It waits
asynchronously until that sequence reaches the checkpoint before committing transcription. Audio
chunks use a lossless stream so every sequence before the checkpoint remains deliverable.

The OpenAI adapter also retains the Realtime candidate. If the high-accuracy result is empty or is
clearly a truncated prefix of a longer live candidate, Cadence preserves the longer candidate rather
than silently deleting completed words.

## Consequences

- Commit ordering is deterministic and testable without sleeps.
- Key release cannot race the final queued audio chunk.
- Audio memory remains bounded by the active recording rather than a fixed 40-chunk window; long
  recordings must continue to be covered by the existing session-duration limit and performance
  tests.
- Every fake audio implementation must return a checkpoint when it emitted chunks that require
  draining.
- Realtime text remains provisional except when a strongly matching high-accuracy result is visibly
  incomplete.
