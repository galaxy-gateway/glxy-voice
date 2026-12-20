# glxy-voice

<p align="center">
  <img src="assets/logo.jpg" alt="glxy-voice" width="280">
</p>

A voice for Galaxy agents, generated on your own machine. The aim is that when you talk with an
agent directly, its replies are spoken on the fly in that agent's own voice, with no cloud speech
service in between.

Today this is a working proof of concept: scripts around [LocalAI](https://localai.io/docs/features/text-to-audio/)
that render text files to WAV and transcribe speech with whisper on macOS Apple Silicon. Speaking live agent output is planned, not
built; see [Roadmap](#roadmap).

## Quick start

```
gh auth status            # setup.sh downloads the release with gh
scripts/setup.sh          # checksum-verified binary + Piper (Amy), Kokoro, pocket-tts and whisper base.en/small.en; no weights are committed
scripts/serve.sh          # LocalAI on 127.0.0.1:8081 (override with PORT=...)
scripts/run-trials.sh     # writes out/*.wav
afplay out/ffx_phonetic_kokoro.wav
```

One-off request: `scripts/tts.sh kokoro story.txt out/x.wav`

Speech to text: `scripts/stt.sh out/x.wav` (whisper `base.en`; `MODEL=whisper-small-en` for the larger
model). `scripts/stt-trials.sh` reproduces the latency and word error rate numbers in docs/trials.md.

With a voice: `VOICE=am_onyx scripts/tts.sh kokoro story.txt out/x.wav`. For pocket-tts, `VOICE` may be a catalog voice name or an absolute path to a WAV for cloning (cloning needs gated weights, see docs/trials.md).

Caramel-2 is optional and about 2.4 GB, off unless you ask: `CARAMEL=1 scripts/setup.sh`, then
`VOICE=caramel-2-female TONE=normal scripts/tts.sh caramel story.txt out/x.wav`. It is
[Caramel-2](https://github.com/naklecha/caramel-2) by [Cloudy](https://cloudy.so), Apache 2.0.
Setup downloads LICENSE and NOTICE next to the code; keep both if you redistribute it.
`scripts/compare-voices.sh` times it against Kokoro and pocket-tts. See docs/trials.md.

## What works

- Three voice models render locally through LocalAI: Piper (fastest), Kokoro and pocket-tts, each at 22 to 24 kHz.
- Caramel-2 is a fourth, optional engine outside LocalAI (MLX on Apple Silicon, 48 kHz, two voices
  and six tones). It is not the default. The Mac comparison is still open ([#23](https://github.com/galaxy-gateway/glxy-voice/issues/23)).
- Voices are chosen per request, so one running server can speak as several agents.
- Local speech to text with whisper (`base.en` or `small.en`) through the OpenAI-compatible
  `/v1/audio/transcriptions` endpoint, loaded beside Kokoro in the same server so a conversation
  can alternate listening and speaking without reloading either model.
- A warm model renders one short sentence in about a second on an M1 (measurements in
  [docs/trials.md](docs/trials.md)), which is fast enough to speak a reply sentence by sentence.

## Roadmap

| Issue | What |
|---|---|
| [#11](https://github.com/galaxy-gateway/glxy-voice/issues/11) | Speak agent text sentence by sentence as it streams |
| [#12](https://github.com/galaxy-gateway/glxy-voice/issues/12) | Give each agent its own voice |
| [#13](https://github.com/galaxy-gateway/glxy-voice/issues/13) | First request after switching models takes about 4 s |
| [#14](https://github.com/galaxy-gateway/glxy-voice/issues/14) | Evaluate the OpenAI-compatible speech endpoints as the integration surface |
| [#16](https://github.com/galaxy-gateway/glxy-voice/issues/16) | Local speech to text with whisper beside the TTS model (done in 0.4.0) |
| [#6](https://github.com/galaxy-gateway/glxy-voice/issues/6) | Clone a real voice with pocket-tts |
| [#23](https://github.com/galaxy-gateway/glxy-voice/issues/23) | Try Caramel-2 as another local voice (optional engine; Mac listen still open) |

## Files

- `story.txt` is the demo script (a short summary of the Final Fantasy X story); `story_phonetic.txt` respells names (Teedus, ayeon) so the voices say them right. They are the fixture for comparing voices.
- `fixtures/stt/refs.tsv` holds the speech-to-text fixtures: id, Kokoro voice and reference text. The
  audio is synthetic, rendered by `scripts/stt-trials.sh` into `out/stt/`; human recordings are still to add.
- Trial log, findings and troubleshooting: [docs/trials.md](docs/trials.md)
- Release notes: [CHANGELOG.md](CHANGELOG.md)

Formerly `codyaverett/local-voice`.
