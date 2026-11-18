# local-voice

Proof of concept: local text-to-speech with [LocalAI](https://localai.io/docs/features/text-to-audio/),
narrating a short summary of the Final Fantasy X story. macOS Apple Silicon only.

```
gh auth status            # setup.sh downloads the release with gh
scripts/setup.sh          # checksum-verified binary + Piper (Amy), Kokoro and pocket-tts; no weights are committed
scripts/serve.sh          # LocalAI on 127.0.0.1:8081 (override with PORT=...)
scripts/run-trials.sh     # writes out/*.wav
afplay out/ffx_phonetic_kokoro.wav
```

One-off request: `scripts/tts.sh kokoro story.txt out/x.wav`

With a voice: `VOICE=am_onyx scripts/tts.sh kokoro story.txt out/x.wav`. For pocket-tts, `VOICE` may be a catalog voice name or an absolute path to a WAV for cloning (cloning needs gated weights, see docs/trials.md).

- `story.txt` is the plain script; `story_phonetic.txt` respells names (Teedus, ayeon) so the voices say them right.
- Trial log, findings and troubleshooting: [docs/trials.md](docs/trials.md)
