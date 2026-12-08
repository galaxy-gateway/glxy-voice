# AGENTS.md

glxy-voice: a locally generated voice for Galaxy agents, so an agent's replies can be spoken on the fly during a conversation. Today it is a set of scripts around LocalAI on macOS Apple Silicon that render text to WAV; live speech is tracked in the issues linked from the README's Roadmap. Read `docs/trials.md` first; it records what works and what crashes.

The repo is `galaxy-gateway/glxy-voice` (formerly `codyaverett/local-voice`).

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
- Latency matters as much as quality here. When trying a model or setting, record the warm time to render one short sentence in `docs/trials.md`.
- No automated tests; verification is rendering a WAV and checking the HTTP status and `file` output. Audio quality needs a human listen (`afplay`).

## Issue coordination (people and agents)

People and several agents work issues across the galaxy-gateway org. Labels and assignees decide who works on what, so two workers do not pick up the same issue.

- `agent-ok`: a person marked this issue as fine for agents to work.
- `agent:in-progress`: an agent is working on this right now.
- `human`: only people work this issue; agents stay off it.
- `needs-info`: too vague to act on until open questions are answered.

Before you pick up, work on, or open a pull request for an issue, read and follow the full rules in the [galaxy-gateway-issue-labels skill](https://github.com/galaxy-gateway/agent-stuff/blob/main/shared/skills/galaxy-gateway-issue-labels/SKILL.md) in agent-stuff. That file is the only full copy, so it is always current. If you cannot open it, do not work the issue: triage only.
