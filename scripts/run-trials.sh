#!/bin/bash
# Reproduce the renders from docs/trials.md into out/.
# CARAMEL=1 also renders the story with Caramel-2 (BEST_OF defaults to 1 in scripts/tts.sh).
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p out
for m in vits-piper-en_US-amy-sherpa kokoro; do
  scripts/tts.sh "$m" story.txt "out/ffx_$m.wav"
  scripts/tts.sh "$m" story_phonetic.txt "out/ffx_phonetic_$m.wav"
done
if [ "${CARAMEL:-0}" = 1 ]; then
  scripts/tts.sh caramel story.txt out/ffx_caramel.wav
  scripts/tts.sh caramel story_phonetic.txt out/ffx_phonetic_caramel.wav
fi
