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

These rules apply to issues in every repository in the galaxy-gateway org, not just this one. People and several agents work those issues. Labels and assignees decide who works on what.

### Labels

- `agent-ok`: a person marked this issue as fine for agents to work.
- `agent:in-progress`: an agent is working on this right now.
- `human`: only people work this issue; agents stay off it.
- `needs-info`: too vague to act on until open questions are answered.

### Who the rules are for

- Rules 2 to 5 (when to work an issue, claiming it, re-checking, and linking and releasing it) are for agents.
- People can work any issue. The `human` label and assignees are how people keep agents off an issue.
- Triage (rule 1) and rule 6 apply to everyone, people and agents alike.

### Rules

1. **Triage is always allowed.** You may add type and priority labels, flag duplicates, link related issues and PRs, and leave one comment with a short plan or questions. If the issue is too vague, add `needs-info`. Triage never counts as claiming the issue.
2. **Only work an issue when all of these are true:** it has `agent-ok`, no person is assigned, no open PR is already linked to it, and it has none of `human`, `agent:in-progress` or `needs-info`.
3. **Claim it before you start.** Add `agent:in-progress` and comment with who is working it (agent name, plus a session or cloud agent link if there is one).
4. **Check again right before you open a PR.** If someone was assigned, or `human` was added, while you worked, stop. Comment with what you have and do not open the PR.
5. **Link the PR to the issue.** Put `Fixes #<number>` in the PR body. Remove `agent:in-progress` when the PR is opened, or when you stop working the issue.
6. **Leave other work alone.** Never reassign, relabel or close an issue someone else claimed, and never remove `human`.
7. **Never create a missing label.** Triage without it and mention in your comment that it is missing.
