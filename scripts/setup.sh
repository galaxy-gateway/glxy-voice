#!/bin/bash
# Download the LocalAI macOS arm64 binary and install the voices used in the trials.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION=${LOCALAI_VERSION:-v4.12.1}
mkdir -p bin models backends out
gh release download "$VERSION" --repo mudler/LocalAI -p "local-ai-$VERSION-darwin-arm64" -O bin/local-ai --clobber
chmod +x bin/local-ai
xattr -d com.apple.quarantine bin/local-ai 2>/dev/null || true
for m in vits-piper-en_US-amy-sherpa kokoro; do
  ./bin/local-ai models install "$m" --models-path ./models --backends-path ./backends
done
# optional, crashes on M1 (see docs/trials.md):
# ./bin/local-ai models install qwen3-tts-cpp-1.7b-voicedesign-q4
