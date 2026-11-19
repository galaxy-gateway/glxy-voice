# Trials

Machine: Apple M1, 16 GB, macOS (Darwin 25.5). LocalAI v4.12.1. Date: 2026-10-27.

## Setup path

1. **Docker/podman image (failed).** `localai/localai:latest-cpu` is linux/amd64 only. Under
   emulation on arm64 the Go runtime crashed immediately. Use the native binary instead.
2. **Native binary (works).** `local-ai-v4.12.1-darwin-arm64` from the GitHub release.
   Models and backends install from the LocalAI gallery (`local-ai models install <name>`);
   backends are OCI images pulled on demand (metal variants on Apple Silicon).
3. **Restart after installs.** The server does not see a backend installed after it started
   (`Backend not found: sherpa-onnx` -> 500). Run `scripts/serve.sh` again.

## Renders

Request: `POST /tts` with `{"model": ..., "input": ...}`. Script is about 110 s of speech.

| Voice | Model name | Backend | Result |
|---|---|---|---|
| Piper Amy | `vits-piper-en_US-amy-sherpa` | sherpa-onnx | OK, 22.05 kHz, about 13 s to render |
| Kokoro (`af_heart`) | `kokoro` | kokoro (python, Metal) | OK, 24 kHz, about 40 s first run including load |
| Qwen3-TTS voice design | `qwen3-tts-cpp-1.7b-voicedesign-q4` | qwen3-tts-cpp | **Crash**, see below |

Each of the first two was rendered from `story.txt` and from `story_phonetic.txt`.

## Phonetic respelling

TTS engines mispronounce invented names. Respelling in the text fixes it without any
engine config. Substitutions used: Tidus->Teedus, aeon->ayeon, Yuna->Yoona, Kimahri->Kimarri,
Auron->Awron, Jecht->Jekt, Yu Yevon->Yoo Yeevon, Spira->Speera, fayth->faith, blitzball->blitz ball.
Zanarkand, Lulu and Wakka were left alone. Judged by ear: "kinda works out good".

## Known issue: Qwen3-TTS crash

The metal `qwen3-tts-cpp` backend segfaults right after loading the model
(`Backend process exited unexpectedly ... exitCode=2 stderr="fault 0x800"`, client sees
`rpc error: code = Unavailable ... EOF`). Same with short input and with `gpu_layers: 0`.
The backend binary itself starts and listens fine, so the crash is in model load.
Suspected prebuilt Metal library vs M1; unconfirmed. Untried: other Qwen3 variants,
`pocket-tts`, `fish-speech-s2-pro`, other Kokoro voices (set `voice` in the request or model YAML).

## Voices and cloning (2026-10-28)

- **Kokoro voice is per request only.** The backend reads `request.voice` (default `af_heart`);
  `parameters.voice` in the model YAML is ignored. A first attempt with one YAML per voice
  silently rendered `af_heart` five times (different hashes, same voice; check by ear or by
  duration). Use `{"model":"kokoro","voice":"am_onyx","input":...}`. Male voices rendered:
  `am_michael am_onyx am_adam am_fenrir bm_george`. Needs a human listen to rank.
- **Requests to `localhost:8080` sometimes failed** (404 `File Not Found` or curl 000). Cause: a
  local llama-server already held `127.0.0.1:8080`, so `localhost` hit llama-server over IPv4 and
  LocalAI over IPv6. Fix: LocalAI now binds `127.0.0.1:8081` and the scripts use that address.
- **pocket-tts** (`local-ai models install pocket-tts`): works, 24 kHz. `voice` per request picks
  a catalog voice; male ones rendered: `marius javert jean charles paul george michael`.
  **Cloning from a local WAV fails** (HTTP 500, "could not download the weights for the model
  with voice cloning"): the cloning weights are gated. Accept the terms at
  https://huggingface.co/kyutai/pocket-tts and run `uvx hf auth login`, then pass an absolute
  WAV path as `voice`. Untested past that point.

## Script fixes verified (2026-11-18)

After the port, fail-fast, `VOICE` and setup changes (v0.2.0), checked on main with llama-server
still running on `127.0.0.1:8080`:

- `scripts/serve.sh` reports ready; `lsof` shows LocalAI on `127.0.0.1:8081` only.
- The first request after the restart succeeds (Kokoro, 24 kHz WAV), with no throwaway request.
- `VOICE=am_onyx` with Kokoro gives a different file and duration from the default voice
  (25.3 s against 28.6 s for the same text). `VOICE=marius` with pocket-tts renders too.
- Not verified: a full `scripts/setup.sh` run from a clean checkout (the checksum logic was tested
  against the existing v4.12.1 binary only), a real-binary startup timeout, and voice quality by ear.

## Latency for conversation (2026-11-19)

One short sentence ("Sure, I can take a look at that for you right now.", about 3 s of audio)
through `scripts/tts.sh`, two requests per model in sequence, wall time including curl:

| Model | First request | Second request |
|---|---|---|
| `vits-piper-en_US-amy-sherpa` | 3.9 s | 0.8 s |
| `kokoro` | 4.0 s | 1.3 s |
| `pocket-tts` | 4.5 s | 1.4 s |

- Warm, every model renders faster than real time, so speaking a reply sentence by sentence is
  feasible on this machine.
- The slow first request happened for each model in turn, including two that had been used since
  the server started. That suggests a reload when switching models; cause not confirmed
  (tracked in issue 13).
- The server's swagger document also lists `/v1/audio/speech`, `/v1/audio/voices` and
  `/api/voice-profiles/{id}/audio`. None tested yet (issue 14).

## Other voices in the gallery

`local-ai models list | grep -iE 'tts|kokoro|piper'`. Piper: 24 `vits-piper-*-sherpa`
(en_US/en_GB/es/fr/de/it). Small: kokoro, kokoros, pocket-tts, magpie-tts-cpp, neutts-air.
Large/expressive: qwen3-tts-*, fish-speech-s2-pro, vibevoice, omnivoice-cpp, moss-tts-cpp.

## Notes

- `local-ai models install` also creates `cache/`, `configuration/`, `data/` in the cwd; ignored.
- No weights, binaries or audio are committed. `scripts/setup.sh` re-downloads everything.
