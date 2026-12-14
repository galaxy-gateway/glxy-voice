#!/bin/bash
# Start LocalAI on 127.0.0.1:$PORT, default 8081 (restart after installing new models or backends).
# --max-active-backends 0 (the default, pinned here) keeps every loaded model resident (whisper beside Kokoro); never use single-active-backend.
set -euo pipefail
cd "$(dirname "$0")/.."
PORT=${PORT:-8081}
pkill -f 'bin/local-ai run' && sleep 2 || true
mkdir -p out
nohup ./bin/local-ai run --models-path ./models --backends-path ./backends --address "127.0.0.1:$PORT" --max-active-backends 0 > out/server.log 2>&1 &
pid=$!
for _ in $(seq 60); do
  curl -sf -m 2 "127.0.0.1:$PORT/readyz" >/dev/null && { echo "LocalAI ready on 127.0.0.1:$PORT"; exit 0; }
  kill -0 "$pid" 2>/dev/null || break
  sleep 1
done
kill "$pid" 2>/dev/null || true
echo "LocalAI not ready on 127.0.0.1:$PORT; last lines of out/server.log:" >&2
tail -n 20 out/server.log >&2
exit 1
