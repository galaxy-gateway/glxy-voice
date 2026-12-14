#!/bin/bash
# Usage: [MODEL=whisper-base-en] scripts/stt.sh IN.wav
# Prints the transcript of IN.wav via the OpenAI-compatible /v1/audio/transcriptions endpoint.
set -euo pipefail
curl -sf -m 300 "127.0.0.1:${PORT:-8081}/v1/audio/transcriptions" \
  -F "model=${MODEL:-whisper-base-en}" -F "file=@$1" |
  python3 -c 'import json,sys;print(json.load(sys.stdin)["text"].strip())'
