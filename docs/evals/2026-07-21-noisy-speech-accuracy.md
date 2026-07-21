# Noisy-speech accuracy evaluation — 2026-07-21

## Decision

Use `gpt-realtime-whisper` only for provisional UI text and as a failure backup. On push-to-talk release, immediately submit the same buffered 24 kHz mono PCM to `gpt-4o-transcribe` and treat that result as authoritative before semantic-preserving formatting.

Do not add automatic loudness normalization, a generic foreground-speaker prompt, single-channel denoising, or speaker diarization to the production path based on this evaluation.

## Corpus and method

- User-provided reference: 38.72 seconds, 47 normalized words, reference SHA-256 prefix `0c4cf5a3aa19`.
- Noise sources: the two user-provided background recordings.
- Synthetic cases: approximately +5 dB SNR, 0 dB SNR, and a two-background 0 dB crowd mixture.
- Metric: case- and punctuation-insensitive word error rate (WER).
- No audio or transcript text was added to the repository. Only aggregate metrics are retained here.
- These are exploratory live-API runs, not a statistically powered release benchmark. Repeated batch requests showed provider variability, so ranges matter more than one lucky sample.

## Results

| Case | Existing Realtime `medium` | Realtime `xhigh` | New batch raw | After formatter |
|---|---:|---:|---:|---:|
| Clean reference | 24.5% | 24.5% | 6.1% | 6.1% |
| Two-background crowd, 0 dB | 89.8% | 63.3% | 20.4% | 10.2% |
| One background, +5 dB | not run | not run | 6.1% | 4.1% |
| One background, 0 dB | not run | not run | 6.1% | 6.1% |

Across repeated batch trials, raw WER ranged from 6.1–24.5% depending on mixture and provider variation. The formatter improved the hardest controlled run without changing the clean run.

Rejected variants:

- Server automatic chunking/loudness normalization produced 26.5–46.9% WER on the noisy mixtures, materially worse than the plain batch request.
- A generic “closest foreground speaker” prompt ranged from 6.1–26.5% and alternately helped or harmed depending on the background recording.
- `gpt-4o-transcribe-diarize` with a five-second known-speaker reference produced 32.7–42.9% target WER and labeled every segment as the target in these synthetic overlaps. Diarization is not equivalent to target-speaker separation here.

## Research and API evidence

- OpenAI currently describes `gpt-4o-transcribe` as the higher-accuracy option when native live streaming is not required, while Realtime supports `high` and `xhigh` delay for more context. It recommends evaluating against representative noise and vocabulary rather than assuming one setting is best: [Realtime transcription](https://developers.openai.com/api/docs/guides/realtime-transcription).
- The file transcription endpoint supports explicit language hints, prompts, token confidence, and speaker references. OpenAI recommends prompts mainly for vocabulary/context; Cadence's generic instruction prompt did not generalize in this corpus: [Speech to text](https://developers.openai.com/api/docs/guides/speech-to-text).
- A 2025 systematic evaluation found a conventional single-channel enhancement front end degraded modern ASR across all 40 tested model/noise combinations, reinforcing the requirement to gate enhancement by WER rather than perceptual quality: [When De-noising Hurts](https://arxiv.org/abs/2512.17562).
- Interspeech 2025 work on self-speaker adaptation and speaker-conditioned recognition shows that true overlap handling is a speaker-targeting problem, not merely gain boosting: [Speaker Targeting via Self-Speaker Adaptation](https://www.isca-archive.org/interspeech_2025/wang25y_interspeech.html).
- The URGENT challenge analysis reports that strong noise, reverberation, and overlap remain hard and recommends multi-metric, real-condition evaluation: [Lessons Learned from URGENT 2024](https://www.isca-archive.org/interspeech_2025/zhang25j_interspeech.html).
- Recent 2026 target-speaker extraction research continues to rely on a reference utterance and specialized separation models, with a latency/quality tradeoff that is not yet justified by Cadence's corpus: [Mask2Flow-TSE](https://arxiv.org/abs/2603.12837).

## Next accuracy gate

Build a consented set of at least 30 utterances across clean, café, fan/traffic, overlapping speech, technical vocabulary, names, numbers, and Indian English accents. Run at least three provider trials per item and track raw WER, formatter semantic error rate, critical-entity preservation, empty rate, and release-to-insertion latency. Do not ship a voice-profile or target-speaker extraction layer until it beats the new batch-final baseline on that set.
