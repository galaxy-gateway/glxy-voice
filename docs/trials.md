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

## Caramel-2 (2026-12-17)

Issue 23. [Caramel-2](https://github.com/naklecha/caramel-2) by [Cloudy](https://cloudy.so)
(naklecha), Apache 2.0. It is a 1.1B English text-to-speech model with two voices
(`caramel-2-female`, `caramel-2-male`), six tones, and 48 kHz WAV output. The weights are the
Hugging Face repo `naklecha/caramel-2` at revision `c9d3330b16626cbbf49339387c67386326aed792`:
`config.json`, `tokenizer.json`, `model.safetensors`, `vocoder.safetensors`, `voices.safetensors`.
`CARAMEL=1 scripts/setup.sh` downloads those files and checks sha256. Nothing is committed.
The same command downloads `LICENSE` and `NOTICE` into `backends/caramel-2/`. Any redistribution
of the model or a build of it has to keep both files and credit Cloudy (https://cloudy.so), as
NOTICE states under Apache 2.0 section 4(d). NOTICE also records that the model is distilled
from VoxCPM2 by OpenBMB, itself Apache 2.0.

The MLX engine is `caramel.py` at `f44268ee688ffb1d857c65905e0e35a5e5dd30f8` (Python 3.12, `uv`,
`mlx==0.32.5`). It runs on Apple Silicon. The community PyTorch port is
[sdz-1997/caramel-2](https://github.com/sdz-1997/caramel-2) `caramel_torch.py` at
`de2043aad9fbc93d0c012a2b9e1671dc5b5264f7`. That file's header is the Apache modified-file notice:
it is a derivative of Cloudy's `caramel.py`, and `stream()` and `web.py` are not in the port.
Setup installs the MLX requirements on Darwin arm64 and the CPU PyTorch wheels elsewhere.
An NVIDIA machine gets those CPU wheels too; the port's `requirements-cuda.txt` is not applied.

### What a request can change

`scripts/tts.sh caramel` reads the text file the same way as the LocalAI path (newlines become
spaces). `VOICE` selects `caramel-2-female` (the default) or `caramel-2-male`. `TONE` selects
`normal` (the default), `thinking`, `happy`, `excited`, `serious` or `shout`. In `caramel.py` a
tone other than normal is a parenthetical prefix on the text, for example
`(warm, smiling, cheerful tone)`, not a separate model. Pause hints are written in the text:
`<p:200>`, `<p:500>`, `<p:900>`. They are tokenizer ids 73442, 73443 and 73444. `BEST_OF` defaults
to 1 here so a reply is one take; Caramel's own CLI defaults to 4 and keeps the take it scores
highest. `SEED` defaults to 697. `STEPS` defaults to 16.

`CARAMEL=1 scripts/run-trials.sh` renders `story.txt` and `story_phonetic.txt` as one request
each, the same shape as Piper and Kokoro. Cloudy's write-up says long replies are where most of
the mistakes are, so the comparison below uses one short sentence and the existing short fixtures.

### How to run the comparison

On the Mac, with LocalAI already serving Kokoro, pocket-tts and whisper:

```
CARAMEL=1 scripts/setup.sh
scripts/serve.sh
scripts/compare-voices.sh
afplay out/compare/caramel-sentence.wav
```

`scripts/compare-voices.sh` prints, and does not write this file:

- Kokoro and pocket-tts: two calls to `scripts/tts.sh` for "Sure, I can take a look at that for
  you right now.", wall time including curl. Time to first audio is not available: `/tts` returns
  the finished WAV.
- Caramel: one process, load time, then two `generate()` calls (`BEST_OF=1` unless `BEST_OF` is
  set). The second call is the warm render. `TTFA=1` then calls `CaramelEngine.stream` twice.
  `stream()` yields every two patches; the source comment calls that 320 ms of audio, and it uses
  the normal tone, seed 697 and 7 flow steps. The second `ttfa_s` line is the one after the first
  stream has compiled. The PyTorch port has no `stream`, so it prints `ttfa_s=na`.
- When LocalAI is up, it renders `fixtures/stt/refs.tsv` and scores whisper with `scripts/wer.py`
  (`REPEAT` defaults to 3, `MODELS` defaults to both whisper models). Kokoro fixtures use the
  voice column. Caramel fixtures use `CARAMEL_VOICE` (default `caramel-2-female`) in one process.
  Pocket-tts fixtures use its default voice, because the column is Kokoro voice names.
  `ENGINES="caramel"` runs Caramel only.

Each plain `scripts/tts.sh caramel` starts a new process and loads the weights again. The warm
number is the second `generate_s` from `compare-voices.sh`, not the wall time of a fresh `tts.sh`.

### Results

No Apple Silicon run is recorded here. Leave the cells empty until `scripts/compare-voices.sh`
has been run on the Mac, and record that machine next to the numbers. Do not fill this table
from Cloudy's published figures.

| Engine | Load | First generate | Second generate | Time to first audio | Round-trip WER, base.en | Round-trip WER, small.en |
|---|---|---|---|---|---|---|
| kokoro | resident after `serve.sh` | to measure | to measure | `/tts` returns the finished file | to measure | to measure |
| pocket-tts | resident after `serve.sh` | to measure | to measure | `/tts` returns the finished file | to measure | to measure |
| caramel, `BEST_OF=1` | to measure | to measure | to measure | second `ttfa_s` from `stream()` | to measure | to measure |

Kokoro and pocket-tts timings are the wall time of `scripts/tts.sh`, including the HTTP round trip.
Caramel's generate columns are `generate()` only. Load is the separate `load_s` line, and it is not
inside `generate_s`. Read those columns as different measurements.

Cloudy published, on an M3 Pro, after load: about 0.2 s to the first streamed audio, up to 5.3 GB
of memory, and 3.60% words wrong on their own 90-passage set. Those are their figures.

### CPU smoke test

Measured on the Linux machine that prepared this change: Linux 6.12.115+ x86_64, 4 CPUs,
`/proc/cpuinfo` model name "Intel(R) Xeon(R) Processor". Python 3.12.3, torch 2.9.1+cpu,
`device=cpu`, `OMP_NUM_THREADS=4`. This machine has no Apple Silicon GPU, so the MLX engine
was not run. LocalAI was not installed, so the whisper round trip was not run. Nobody listened
to the WAVs.

`CARAMEL=1 scripts/setup.sh` finished and printed `Caramel-2 ready (torch)`. A second run
kept every checksum (`ok` for the code and the five weight files) and left the existing venv
in place. The sentence was "Sure, I can take a look at that for you right now." with the
script defaults `STEPS=16`, `BEST_OF=1`, `SEED=697`, voice `caramel-2-female`, tone `normal`.

| Run | Load | First generate | Second generate | Audio | Time to first audio |
|---|---|---|---|---|---|
| `scripts/tts.sh caramel` | 31.69 s | 9.70 s | one call | 2.08 s | `ttfa_s=na` |
| `ENGINES=caramel scripts/compare-voices.sh` | 8.93 s | 7.72 s | 8.11 s | 2.08 s | `ttfa_s=na` |

The shorter load is the same process start with the weights already in the page cache. The
second generate is another call in that same process; it was not faster than the first.
`file` reported RIFF WAVE, Microsoft PCM, 24 bit, mono 48000 Hz. The first file is 99,840
frames. The `tts.sh` file hashed to
`7fb45c33e212036ea9e66045c9c9d031d4c295a53e0d160bb9efdbc869887948` and the compare-voices
file (its second generate) hashed to
`99baed2a188737e0bb728ed50df39a781017f72a3e4861681e4d32ea661db9e1`. `ttfa_s=na` is the
port: `caramel_torch.py` has no `stream()`. `compare-voices.sh` then skipped whisper because
nothing was listening on `127.0.0.1:8081`.

RSS was sampled every 2 seconds during the compare-voices run. The highest sample was
4,537,028 KiB, during load. Samples while generating were 2,840,076 to 3,092,676 KiB.

`VOICE=caramel-2-male TONE=happy` on "I can't believe you remembered." loaded in 8.23 s and
generated 1.60 s of audio in 6.15 s, again 24-bit mono 48 kHz. That checks the two env vars
reach the engine. It is not a listen.

`--fixtures` on the single reference "Open the terminal and run the tests." loaded in 8.78 s
and generated 2.40 s of audio in 8.70 s. The whisper score of that file was not run.

### Same server and endpoint

Caramel does not sit on the LocalAI port. `local-ai models install` never sees it, and
`scripts/serve.sh` does not start it or warm it. LocalAI speaks `POST /tts` and
`POST /v1/audio/speech` on `127.0.0.1:8081` from a Go process with separate backend processes.
Caramel's `web.py` (MLX only) is its own `ThreadingHTTPServer` on `127.0.0.1:7860`. `POST
/api/generate` takes JSON `text`, `voice`, `style`, `steps`, `seed` and `best_of`, and the
handler answers 403 unless the request comes from that page (Host and Origin checked). The
response is JSON pointing at a file under `generations/`, not a WAV body. One worker thread
loads and runs the model because the source says MLX arrays belong to the thread that made them.

A shared endpoint would be a new proxy that forwards some models to LocalAI and `caramel` to a
long-lived `CaramelEngine`. Nothing in either tree does that today. `scripts/tts.sh` is the
shared command: `caramel` runs the local engine, every other model name is still `POST /tts`.

### Memory next to whisper

From the files that setup checksums, and from `config.json` at the pinned revision:

- `model.safetensors` is 2,201,743,416 bytes. The Hugging Face model metadata lists
  1,100,845,632 BF16 parameters; twice that is 2,201,691,264 bytes, and the file is 52,152 bytes
  larger. `vocoder.safetensors` is 182,957,428 bytes, `voices.safetensors` is 1,789,343,
  `tokenizer.json` is 3,676,772. Together with `config.json` that is about 2.39 GB on disk.
- `config.json`: sample rate 48,000, `max_length` 8192, backbone hidden size 2048 with 14 layers,
  a 4-layer residual stack, and a 12-layer encoder and 12-layer flow at hidden size 1024.
- `caramel.py` calls `mx.set_memory_limit(6 * 1024**3)` and `mx.set_cache_limit(256 * 1024**2)`
  so MLX will use at most 6 GiB plus a 256 MiB cache.

On the M1, this repo measured whisper base.en at 187 MB RSS, whisper small.en at 556 to 570 MB,
and Kokoro at 867 MB (see the speech-to-text section; one busy sample showed Kokoro paged down
to 31 MB). Those RSS figures and Caramel's 6 GiB cap have not been measured in one process tree.
Peaks of 6 GiB (the cap) plus base.en at 187 MB plus Kokoro at 867 MB are about 7.1 GB before
the system, which a 16 GB Mac can hold on that arithmetic. Whether the machine stays responsive
with all three resident is unmeasured. `serve.sh` keeps whisper and Kokoro loaded; Caramel is
another process on top of that. For a conversation that only needs to listen and speak with
Caramel, the pair to try is Caramel plus whisper base.en. The PyTorch CPU process in the smoke
test below is a different runtime; its sampled RSS is recorded there.

### Tone and pause, for agents

The controls are already on `scripts/tts.sh`: `TONE` for the six delivery styles, and the three
pause tokens typed in the reply. They are cheap to pass through, and they are the whole of what
the model exposes (there is no separate laugh or breath tag; the write-up says those show up in
the audio when the line calls for them). A listen still has to decide whether the six tones are
distinct enough to be worth sending, and the pause tokens are hints. Cloudy measured 145 takes
and 23 of them landed within 0.1 s of the requested pause. This repo has not listened.

### Keep, default, or drop

Not decided. The engine stays opt-in, and it is not the default, until someone listens on a Mac
and fills the table above. The three choices in issue 23 are still open.
