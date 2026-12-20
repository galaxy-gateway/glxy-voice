#!/bin/bash
# Speech-to-text trials (docs/trials.md). Needs scripts/serve.sh running.
# Caramel-2 against Kokoro and pocket-tts, including this round trip, is scripts/compare-voices.sh.
# 1. Renders the synthetic fixtures in fixtures/stt/refs.tsv with Kokoro into out/stt/ (skips existing WAVs).
# 2. Per whisper model: one warm-up, then transcribes every fixture with its audio length and wall time,
#    and prints the word error rate against the references.
# 3. Alternates tts.sh and stt.sh to show whether either model reloads between turns.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p out/stt
now() { python3 -c 'import time;print(time.time())'; }
secs() { python3 -c 'import sys,wave;w=wave.open(sys.argv[1]);print(f"{w.getnframes()/w.getframerate():.1f}")' "$1"; }

while IFS=$'\t' read -r id voice text; do
  [ -s "out/stt/$id.wav" ] && continue
  printf '%s\n' "$text" > "out/stt/$id.txt"
  VOICE=$voice scripts/tts.sh kokoro "out/stt/$id.txt" "out/stt/$id.wav" >/dev/null
done < fixtures/stt/refs.tsv

for model in ${MODELS:-whisper-base-en whisper-small-en}; do
  echo "== $model"
  MODEL=$model scripts/stt.sh out/stt/cmd-tests.wav >/dev/null  # warm-up
  : > "out/stt/hyps-$model.tsv"
  while IFS=$'\t' read -r id _ _; do
    ts=()
    for _ in $(seq "${REPEAT:-3}"); do
      t0=$(now); hyp=$(MODEL=$model scripts/stt.sh "out/stt/$id.wav"); t1=$(now); ts+=("$t1-$t0")
    done
    printf '%s\t%s\n' "$id" "$hyp" >> "out/stt/hyps-$model.tsv"
    printf '%s\taudio %ss\twall %s\t%s\n' "$id" "$(secs "out/stt/$id.wav")" \
      "$(python3 -c "import statistics as s;t=sorted([$(IFS=,; echo "${ts[*]}")]);print(f'min {t[0]:.2f}s median {s.median(t):.2f}s')")" "$hyp"
  done < fixtures/stt/refs.tsv
  scripts/wer.py fixtures/stt/refs.tsv "out/stt/hyps-$model.tsv"
done

echo "== alternating tts.sh (kokoro) and stt.sh (${MODEL:-whisper-base-en})"
echo "Sure, I can take a look at that for you right now." > out/stt/reply.txt
loads() { grep -ac 'BackendLoader starting' out/server.log || true; }
before=$(loads); pids=$(pgrep -f 'backends/metal-' | sort | tr '\n' ' ')
for i in 1 2 3 4; do
  t0=$(now); scripts/tts.sh kokoro out/stt/reply.txt out/stt/reply.wav >/dev/null; t1=$(now)
  scripts/stt.sh out/stt/cmd-tests.wav >/dev/null; t2=$(now)
  python3 -c "print(f'turn $i: tts {$t1-$t0:.2f}s  stt {$t2-$t1:.2f}s')"
done
echo "model loads during alternation: $(( $(loads) - before )) (0 means no reload)"
[ "$pids" = "$(pgrep -f 'backends/metal-' | sort | tr '\n' ' ')" ] && echo "backend PIDs unchanged: $pids" || echo "backend PIDs CHANGED (was $pids)"
echo "load average: $(sysctl -n vm.loadavg)"
