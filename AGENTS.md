# AGENTS.md

Local TTS proof of concept using LocalAI on macOS Apple Silicon. Read `docs/trials.md` first; it records what works and what crashes.

## Commands

- `scripts/setup.sh`: download the LocalAI binary into `bin/` and verify its checksum, and install the Piper, Kokoro and pocket-tts voices
- `scripts/serve.sh`: start LocalAI on 127.0.0.1:8081 (re-run after installing any model or backend)
- `[VOICE=name-or-wav-path] scripts/tts.sh MODEL TEXTFILE OUT.wav [INSTRUCTIONS]`: render one file
- `scripts/run-trials.sh`: reproduce all renders into `out/`

## Rules

- Never commit weights, binaries or audio. `bin/ models/ backends/ cache/ configuration/ data/ out/` are gitignored; keep it that way.
- Run LocalAI as the native darwin-arm64 binary. The Docker/podman image is amd64-only and crashes on arm64.
- Restart the server after `local-ai models install`, or the new backend is not found (HTTP 500).
- Keep `story.txt` (plain) and `story_phonetic.txt` (respelled names) in sync when editing the story. Phonetic spellings are listed in `docs/trials.md`.
- The `qwen3-tts-cpp` backend segfaults on load on M1; do not retry without a new idea, and log any new trial in `docs/trials.md`.
- No automated tests; verification is rendering a WAV and checking the HTTP status and `file` output. Audio quality needs a human listen (`afplay`).
