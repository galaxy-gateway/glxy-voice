# glxy-voice

A voice for Galaxy agents, generated on your own machine. The aim is that when you talk with an
agent directly, its replies are spoken on the fly in that agent's own voice, with no cloud speech
service in between.

Today this is a working proof of concept: scripts around [LocalAI](https://localai.io/docs/features/text-to-audio/)
that render text files to WAV on macOS Apple Silicon. Speaking live agent output is planned, not
built; see [Roadmap](#roadmap).

## Quick start

```
gh auth status            # setup.sh downloads the release with gh
scripts/setup.sh          # checksum-verified binary + Piper (Amy), Kokoro and pocket-tts; no weights are committed
scripts/serve.sh          # LocalAI on 127.0.0.1:8081 (override with PORT=...)
scripts/run-trials.sh     # writes out/*.wav
afplay out/ffx_phonetic_kokoro.wav
```

One-off request: `scripts/tts.sh kokoro story.txt out/x.wav`

With a voice: `VOICE=am_onyx scripts/tts.sh kokoro story.txt out/x.wav`. For pocket-tts, `VOICE` may be a catalog voice name or an absolute path to a WAV for cloning (cloning needs gated weights, see docs/trials.md).

## What works

- Three voice models render locally: Piper (fastest), Kokoro and pocket-tts, each at 22 to 24 kHz.
- Voices are chosen per request, so one running server can speak as several agents.
- A warm model renders one short sentence in about a second on an M1 (measurements in
  [docs/trials.md](docs/trials.md)), which is fast enough to speak a reply sentence by sentence.

## Roadmap

| Issue | What |
|---|---|
| [#11](https://github.com/galaxy-gateway/glxy-voice/issues/11) | Speak agent text sentence by sentence as it streams |
| [#12](https://github.com/galaxy-gateway/glxy-voice/issues/12) | Give each agent its own voice |
| [#13](https://github.com/galaxy-gateway/glxy-voice/issues/13) | First request after switching models takes about 4 s |
| [#14](https://github.com/galaxy-gateway/glxy-voice/issues/14) | Evaluate the OpenAI-compatible speech endpoints as the integration surface |
| [#6](https://github.com/galaxy-gateway/glxy-voice/issues/6) | Clone a real voice with pocket-tts |

## Files

- `story.txt` is the demo script (a short summary of the Final Fantasy X story); `story_phonetic.txt` respells names (Teedus, ayeon) so the voices say them right. They are the fixture for comparing voices.
- Trial log, findings and troubleshooting: [docs/trials.md](docs/trials.md)
- Release notes: [CHANGELOG.md](CHANGELOG.md)

Formerly `codyaverett/local-voice`.
