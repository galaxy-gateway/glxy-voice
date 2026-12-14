#!/bin/bash
# Download the LocalAI macOS arm64 binary and install the voices and whisper models used in the trials.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION=${LOCALAI_VERSION:-v4.12.1}
mkdir -p bin models backends out
asset="local-ai-$VERSION-darwin-arm64"
gh release download "$VERSION" --repo mudler/LocalAI -p "$asset" -O bin/local-ai --clobber
gh release download "$VERSION" --repo mudler/LocalAI -p "LocalAI-$VERSION-checksums.txt" -O bin/checksums.txt --clobber
want=$(awk -v a="$asset" '$2 == a {print $1}' bin/checksums.txt)
got=$(shasum -a 256 bin/local-ai | awk '{print $1}')
[ -n "$want" ] && [ "$want" = "$got" ] || { echo "checksum FAILED for $asset (expected '${want:-none}', got $got)" >&2; rm -f bin/local-ai; exit 1; }
chmod +x bin/local-ai
xattr -d com.apple.quarantine bin/local-ai 2>/dev/null || true
# whisper-base-en and whisper-small-en are speech-to-text (scripts/stt.sh); the gallery pins each file by sha256
for m in vits-piper-en_US-amy-sherpa kokoro pocket-tts whisper-base-en whisper-small-en; do
  ./bin/local-ai models install "$m" --models-path ./models --backends-path ./backends
done
# the gallery pins these hashes too; checked again here so a gallery change cannot swap the weights silently
while read -r sum f; do
  [ "$(shasum -a 256 "models/$f" | awk '{print $1}')" = "$sum" ] || { echo "checksum FAILED for models/$f" >&2; exit 1; }
done <<'SUMS'
a03779c86df3323075f5e796cb2ce5029f00ec8869eee3fdfb897afe36c6d002 ggml-base.en.bin
c6138d6d58ecc8322097e0f987c32f1be8bb0a18532a3f88f734d1bbf9c41e5d ggml-small.en.bin
SUMS
# optional, crashes on M1 (see docs/trials.md):
# ./bin/local-ai models install qwen3-tts-cpp-1.7b-voicedesign-q4 --models-path ./models --backends-path ./backends
