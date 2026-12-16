#!/bin/bash
# Start LocalAI on 127.0.0.1:$PORT, default 8081 (restart after installing new models or backends).
# After it is ready, kokoro and whisper-base-en are warmed so the first spoken turn does not pay the
# backend load (kokoro 13.9 s cold, 1.5 s warmed). SKIP_WARMUP=1 skips it; TTS_MODEL and STT_MODEL pick the models.
# --max-active-backends 0 (the default, pinned here) keeps every loaded model resident (whisper beside Kokoro); never use single-active-backend.
set -euo pipefail
cd "$(dirname "$0")/.."
PORT=${PORT:-8081}
pkill -f 'bin/local-ai run' && sleep 2 || true
mkdir -p out
nohup ./bin/local-ai run --models-path ./models --backends-path ./backends --address "127.0.0.1:$PORT" --max-active-backends 0 > out/server.log 2>&1 &
pid=$!
warmup() {
  [ "${SKIP_WARMUP:-0}" = 1 ] && return 0
  local tts=${TTS_MODEL:-kokoro} stt=${STT_MODEL:-whisper-base-en} dir wav
  dir=$(mktemp -d) || { echo "warning: no temp dir, skipping warm-up" >&2; return 0; }
  wav=$dir/warm.wav   # whisper wants the .wav extension
  # Speech first; its own audio then warms speech to text. Failures only warn.
  curl -sf -m 120 -o "$wav" "127.0.0.1:$PORT/v1/audio/speech" -H 'Content-Type: application/json' \
    -d "{\"model\":\"$tts\",\"input\":\"Warming up.\"}" \
    && echo "warmed $tts" || { echo "warning: could not warm $tts" >&2; rm -rf "$dir"; return 0; }
  curl -sf -m 120 -o /dev/null "127.0.0.1:$PORT/v1/audio/transcriptions" -F "model=$stt" -F "file=@$wav" \
    && echo "warmed $stt" || echo "warning: could not warm $stt" >&2
  rm -rf "$dir"
}
for _ in $(seq 60); do
  curl -sf -m 2 "127.0.0.1:$PORT/readyz" >/dev/null && { echo "LocalAI ready on 127.0.0.1:$PORT"; warmup; exit 0; }
  kill -0 "$pid" 2>/dev/null || break
  sleep 1
done
kill "$pid" 2>/dev/null || true
echo "LocalAI not ready on 127.0.0.1:$PORT; last lines of out/server.log:" >&2
tail -n 20 out/server.log >&2
exit 1
