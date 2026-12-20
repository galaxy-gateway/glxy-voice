# Changelog

## 0.6.0 - 2026-12-17

- fix: `scripts/compare-voices.sh` records a failed fixture render or transcription and
  scores the rest, then exits non-zero if any cell failed. `scripts/tts.sh caramel` checks
  the wav path `generate()` actually writes, including when the requested name has no `.wav`
- feat: optional Caramel-2 engine. `CARAMEL=1 scripts/setup.sh` downloads the pinned weights
  (sha256-checked, not committed) and the MLX runtime on Apple Silicon, or the PyTorch port
  on other machines. `scripts/tts.sh caramel` reads `VOICE` and `TONE`. `scripts/compare-voices.sh`
  times it against Kokoro and pocket-tts and scores the whisper round trip. The Mac listen and
  the keep, default or drop decision are still open (#23)

## 0.5.1 - 2026-12-16

- fix: the `serve.sh` warm-up made its temp file with `mktemp -t` and then used a different path
  (`.wav` added), so each restart leaked one file, and GNU `mktemp` rejects the template and would
  end the script with an error. It now uses a temp directory and removes it (#20)

## 0.5.0 - 2026-12-16

- feat: `scripts/serve.sh` warms kokoro and whisper-base-en once the server is ready, so the first
  spoken turn does not pay the backend load (kokoro 13.9 s cold, 1.5 s after the warm-up).
  `SKIP_WARMUP=1` skips it; `TTS_MODEL` and `STT_MODEL` pick the models
- docs: recorded the `kokoros`, `pocket-tts` and magpie trials, none of which work on Apple Silicon

## 0.4.0 - 2026-12-14

- feat: local speech-to-text. `scripts/setup.sh` installs the whisper backend with `base.en` and
  `small.en` (sha256-checked), `scripts/stt.sh` transcribes a WAV through
  `/v1/audio/transcriptions`, and `scripts/serve.sh` keeps whisper and Kokoro loaded together
  (`--max-active-backends 0`) (#16)
- feat: synthetic STT fixtures (`fixtures/stt/refs.tsv`), `scripts/wer.py` and
  `scripts/stt-trials.sh` for latency and word error rate per model; results in docs/trials.md

## 0.3.0 - 2026-11-19

- docs: renamed to glxy-voice and moved to the galaxy-gateway org; the purpose is now a locally
  generated voice for Galaxy agents (#10)
- docs: recorded one-sentence latency per model and the roadmap issues

## 0.2.0 - 2026-11-18

- fix: LocalAI binds `127.0.0.1:8081` (override with `PORT`) instead of all interfaces on 8080,
  which collided with a local llama-server and caused intermittent 404s (#1)
- fix: `scripts/serve.sh` exits non-zero with the log tail if LocalAI is not ready in 60 s (#4)
- feat: `VOICE` env var in `scripts/tts.sh` for per-request voices and cloning (#2)
- feat: `scripts/setup.sh` installs pocket-tts (#3) and verifies the binary checksum (#5)

## 0.1.0 - 2026-10-27

- LocalAI TTS proof of concept: setup, serve, tts and trial scripts, trial notes
