#!/bin/bash
# Reproduce the four renders from docs/trials.md into out/.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p out
for m in vits-piper-en_US-amy-sherpa kokoro; do
  scripts/tts.sh "$m" story.txt "out/ffx_$m.wav"
  scripts/tts.sh "$m" story_phonetic.txt "out/ffx_phonetic_$m.wav"
done
