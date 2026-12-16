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

## Faster voices tried (2026-12-16)

Looking for something quicker than kokoro (warm 1.3 to 2.2 s for "Sure, I can take a look at that
for you right now.", cold 13.9 s right after a server start).

| Model | Result |
|---|---|
| `kokoros` | Not installable: no darwin/arm64 image (`no child with platform darwin/arm64` for `local-ai-backends:master-cpu-kokoros`). x86 only. |
| `pocket-tts` | Backend does not start: `ImportError` loading scipy's `_spropack…darwin.so` from `backends/metal-pocket-tts/venv`. Every request returns 500, then 503 while the load is in cooldown. The 2026-11-19 timings above predate this. |
| `magpie-tts-cpp-357m-q8_0` | Installs (the gallery entry creates a model named `magpie-tts-cpp-357m-f16` with the f16 gguf) and the Metal backend loads, but a request never returns: 3 requests timed out at 180 s, backend at about 190% CPU for over 9 minutes. It also slowed kokoro to 2.6 to 3.0 s while it ran. Removed. |

Piper (`vits-piper-en_US-amy-sherpa`) stays the fastest warm option (0.8 to 1.2 s); kokoro is the
best voice that runs reliably.

`scripts/serve.sh` now warms kokoro and whisper-base-en after the server is ready (`SKIP_WARMUP=1`
skips it). First requests after a restart: kokoro 1.5 s, whisper 1.2 s.

## Other voices in the gallery

`local-ai models list | grep -iE 'tts|kokoro|piper'`. Piper: 24 `vits-piper-*-sherpa`
(en_US/en_GB/es/fr/de/it). Small: kokoro, kokoros, pocket-tts, magpie-tts-cpp, neutts-air.
Large/expressive: qwen3-tts-*, fish-speech-s2-pro, vibevoice, omnivoice-cpp, moss-tts-cpp.

## Notes

- `local-ai models install` also creates `cache/`, `configuration/`, `data/` in the cwd; ignored.
- No weights, binaries or audio are committed. `scripts/setup.sh` re-downloads everything.

## Speech to text with whisper (2026-12-14)

Issue 16. LocalAI v4.12.1, `whisper` backend (metal), models `whisper-base-en` (`ggml-base.en.bin`,
141 MB) and `whisper-small-en` (`ggml-small.en.bin`, 465 MB) from the gallery. Request:
`POST /v1/audio/transcriptions` (multipart `model`, `file`) through `scripts/stt.sh`.
Reproduce with `scripts/stt-trials.sh` against a warm server.

### Fixtures are synthetic

`fixtures/stt/refs.tsv` has 8 utterances: 3 short commands, 2 with code terms, 1 with names,
1 long thought and 1 long sentence with names and tech terms. **The audio is synthetic**: no human
was available to record, so `scripts/stt-trials.sh` renders each line with Kokoro, varying the
voice (`af_heart am_onyx bf_emma am_michael bm_george af_bella`) into `out/stt/` (gitignored).
TTS speech is cleaner than a person at a desk mic, so these WER numbers are a lower bound and only
indicative. **Human recordings should be added** (same ids, references in the same file) before
relying on the comparison. One artefact already shows: both models heard "he moved" for the
reference "we moved", which is most likely how Kokoro rendered it, not a whisper error.

Fixture lengths against the 2 / 5 / 10 s ask: short commands 2.6 to 3.0 s, code and names 6.1 s,
long 10.4 and 12.6 s.

### Latency

Wall time per request including curl and python startup (same convention as the TTS table), after
one warm-up request per model, 3 runs each, min / median. **This machine was not idle**: another
session was compiling. Load average was 15 when the run started and 120 when it ended; base.en ran
first and small.en second, so small.en was measured under heavier load. Treat the gap between the
models as an upper bound. An idle-machine run is still to do.

| Utterance | Audio | base.en | small.en |
|---|---|---|---|
| short commands (3) | 2.6 to 3.0 s | 1.06 to 1.28 / 1.17 to 1.55 s | 1.61 to 2.06 / 1.97 to 2.29 s |
| code and names (3) | 6.1 s | 1.15 to 1.50 / 1.27 to 1.88 s | 1.60 to 2.28 / 1.79 to 2.52 s |
| long thought | 12.6 s | 1.87 / 1.97 s | 2.94 / 3.27 s |
| long with names | 10.4 s | 1.46 / 1.50 s | 3.39 / 3.57 s |

- About 1 s is a floor for base.en even on short audio (whisper works in 30 s windows), so short
  commands do not get proportionally faster.
- small.en measured roughly 0.6 to 2 s more per utterance than base.en (confounded by the rising
  load, see above).
- First request after a server start: about 3.7 s for base.en (cold load, at load above 120).

### Word error rate

`scripts/wer.py` (stdlib): Levenshtein over words after lowercasing and dropping punctuation.

| Model | Corpus WER, plain | Corpus WER, camelCase split |
|---|---|---|
| base.en | 5/129 = 3.9% | 5/129 = 3.9% |
| small.en | 8/129 = 6.2% | 1/129 = 0.8% |

- The camelCase split was added after the first scoring, because small.en wrote
  `fetchUserToLoadProfile` and `cargoClippy` for "fetch user to load profile" and "cargo clippy".
  The words are right but merged into identifiers; that matters for a voice-to-agent pipeline even
  though the split scoring forgives it. Hyphens are split the same way ("speech-to-text"). Joined
  words are not: base.en's "local host" for "localhost" still counts as an error.
- base.en errors: "poll request" for "pull request", "local host", "Chivon" for "Siobhan", and
  "he moved". small.en errors: "he moved" only.

### Both models resident, no reload

`scripts/serve.sh` now passes `--max-active-backends 0`. That is LocalAI's default, pinned so
nobody switches on single-active-backend mode; it does not by itself explain or fix the reload seen
in issue 13. After warm-up, four turns of `tts.sh` (Kokoro) then `stt.sh` (base.en) logged no
new `BackendLoader starting` line and the backend PIDs stayed the same (Kokoro, whisper base.en and
whisper small.en all running at once).

Six alternating turns, short reply sentence through Kokoro then a 2.6 s command through base.en.
The machine stayed busy (load average 63 to 82), and a second copy of the same loop was
accidentally running against the server at the same time, so read the shape rather than the
absolute numbers; a clean single run is still to do:

| Turn | 1 | 2 | 3 | 4 | 5 | 6 |
|---|---|---|---|---|---|---|
| `tts.sh` kokoro | 3.01 s | 1.47 s | 1.53 s | 1.33 s | 2.03 s | 1.20 s |
| `stt.sh` base.en | 1.54 s | 0.76 s | 1.40 s | 0.97 s | 0.91 s | 0.83 s |

No turn shows the 4 s switch cost from issue 13, no new `BackendLoader starting` line was logged,
and `ps` afterwards showed the three backend processes with the start times (14:10 to 14:11) they
had before the runs at 14:23. (The in-loop PID comparison did not print in that ad hoc run; it did
pass inside `scripts/stt-trials.sh`.) The slower first turn is after a
pause of several minutes; at heavy load (119) an earlier four-turn run showed Kokoro at 3.5 to 7.7 s
per turn with no reload either (see memory below).

Kokoro warm, one short sentence, 5 runs at load about 12: alone 1.05 to 1.82 s (median 1.14 s);
after whisper base.en loaded 1.18 to 1.86 s (median 1.27 s). The difference is within noise.

Memory (RSS): whisper base.en 187 MB, whisper small.en 556 to 570 MB, Kokoro (python) 867 MB in
one sample. In another sample, at load 119 on this 16 GB machine, Kokoro's RSS read 31 MB and its
renders took 3.5 to 7.7 s; paging is a plausible cause but unconfirmed. A real deployment loads
only the chosen whisper model.

### Setup notes

- The final `scripts/setup.sh` was not re-run end to end: a rerun hit a GitHub download stream
  error that left a partial `bin/local-ai` (setup.sh downloads straight over the binary and
  `set -e` exits before the checksum check removes it). The pinned-hash block was run on its own
  and passed. Delete `bin/local-ai` and re-run setup if a download is interrupted.

- Both weights matched the gallery sha256; `scripts/setup.sh` now checks them again against pinned
  hashes. The backend OCI images are not hash-checked by the script; LocalAI's default backend gallery
  config names a signature identity, but that verification was not confirmed here.
- On a fresh install the first Kokoro request failed (`grpc service not ready` after about 38 s,
  HTTP 500) under heavy machine load and succeeded on retry (18.7 s cold load). Cause unconfirmed;
  warm the server with one `tts.sh` before `scripts/stt-trials.sh`.

### Recommendation (a person picks)

Default to **base.en** for conversation: about 1.2 to 2 s per utterance and 3.9% WER on these
fixtures, with its errors on names and joined words. small.en is the better transcriber here
(0.8% with identifier merging forgiven, and it got "Siobhan" and "pull request") at up to 1.5 to
2 times the latency on this busy machine, and it tends to write code terms as camelCase identifiers. If the agent mostly hears
code talk and names, small.en is worth the extra second; re-check both on human recordings first.
