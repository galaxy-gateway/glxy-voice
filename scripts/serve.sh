#!/bin/bash
# Start LocalAI on :8080 (restart after installing new models or backends).
cd "$(dirname "$0")/.."
pkill -f 'bin/local-ai run' 2>/dev/null && sleep 2
mkdir -p out
nohup ./bin/local-ai run --models-path ./models --backends-path ./backends --address :8080 > out/server.log 2>&1 &
until curl -sf localhost:8080/readyz >/dev/null; do sleep 1; done
echo "LocalAI ready on :8080"
