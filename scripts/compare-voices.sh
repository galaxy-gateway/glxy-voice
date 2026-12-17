#!/bin/bash
# Compare kokoro, pocket-tts and caramel on one short sentence and the speech-to-text fixtures.
# Kokoro and pocket-tts need scripts/serve.sh. Caramel needs CARAMEL=1 scripts/setup.sh.
# Prints timings and, when LocalAI is up, the whisper round-trip word error rate.
# Paste the lines into docs/trials.md. This script does not edit that file.
# The sentence uses each engine's default voice. CARAMEL_VOICE, TONE and BEST_OF apply to caramel.
# Kokoro fixtures use the voice column in fixtures/stt/refs.tsv. Those names are Kokoro voices,
# so pocket-tts fixtures use its default voice and caramel fixtures use CARAMEL_VOICE.
set -euo pipefail
cd "$(dirname "$0")/.."
sentence="Sure, I can take a look at that for you right now."
mkdir -p out/compare
printf '%s\n' "$sentence" > out/compare/sentence.txt
port=${PORT:-8081}
py=backends/caramel-2/.venv/bin/python

if [ -n "${ENGINES:-}" ]; then
  read -r -a engines <<< "$ENGINES"
else
  engines=(kokoro pocket-tts caramel)
fi

ready() {
  curl -sf -m 2 "127.0.0.1:${port}/readyz" >/dev/null 2>&1
}

audio_secs() {
  python3 -c 'import sys,wave;w=wave.open(sys.argv[1]);print(f"{w.getnframes()/w.getframerate():.1f}")' "$1"
}

echo "host: $(uname -srm)"
echo "sentence: $sentence"
echo "engines: ${engines[*]}"

ran=()
for engine in "${engines[@]}"; do
  echo "== $engine sentence"
  out="out/compare/${engine}-sentence.wav"
  if [ "$engine" = caramel ]; then
    if [ ! -x "$py" ]; then
      echo "skip caramel: run CARAMEL=1 scripts/setup.sh"
      continue
    fi
    if ! VOICE=${CARAMEL_VOICE:-caramel-2-female} TONE=${TONE:-normal} BEST_OF=${BEST_OF:-1} \
      WARM=1 TTFA=1 scripts/tts.sh caramel out/compare/sentence.txt "$out"; then
      echo "FAILED caramel sentence"
      continue
    fi
    ran+=("$engine")
    continue
  fi
  if ! ready; then
    echo "skip $engine: LocalAI is not ready on 127.0.0.1:${port}"
    continue
  fi
  ok=1
  for run in 1 2; do
    t0=$(python3 -c 'import time;print(time.time())')
    if ! env -u VOICE scripts/tts.sh "$engine" out/compare/sentence.txt "$out" >/dev/null; then
      echo "FAILED $engine run $run"
      ok=0
      break
    fi
    t1=$(python3 -c 'import time;print(time.time())')
    python3 -c 'import sys; print(f"run {sys.argv[1]} wall {float(sys.argv[3]) - float(sys.argv[2]):.2f}s audio {sys.argv[4]}s")' \
      "$run" "$t0" "$t1" "$(audio_secs "$out")"
  done
  if [ "$ok" = 1 ]; then
    echo "ttfa_s=na LocalAI /tts returns the finished wav"
    ran+=("$engine")
  fi
done

render_fixtures() {
  local engine=$1 id voice text dest
  mkdir -p "out/compare/$engine"
  if [ "$engine" = caramel ]; then
    VOICE=${CARAMEL_VOICE:-caramel-2-female} TONE=${TONE:-normal} BEST_OF=${BEST_OF:-1} \
      "$py" scripts/caramel-speak.py --fixtures fixtures/stt/refs.tsv "out/compare/caramel"
    return 0
  fi
  while IFS=$'\t' read -r id voice text; do
    [ -n "$id" ] || continue
    dest="out/compare/$engine/$id.wav"
    [ -s "$dest" ] && continue
    printf '%s\n' "$text" > "out/compare/$engine/$id.txt"
    case $engine in
      kokoro)
        VOICE=$voice scripts/tts.sh kokoro "out/compare/$engine/$id.txt" "$dest" >/dev/null
        ;;
      *)
        env -u VOICE scripts/tts.sh "$engine" "out/compare/$engine/$id.txt" "$dest" >/dev/null
        ;;
    esac
  done < fixtures/stt/refs.tsv
}

score_engine() {
  local engine=$1 model id hyp t0 t1
  local dir="out/compare/$engine"
  read -r -a models <<< "${MODELS:-whisper-base-en whisper-small-en}"
  for model in "${models[@]}"; do
    echo "== $engine via $model"
    MODEL=$model scripts/stt.sh "$dir/cmd-tests.wav" >/dev/null
    : > "$dir/hyps-$model.tsv"
    while IFS=$'\t' read -r id _ _; do
      [ -n "$id" ] || continue
      ts=()
      for _ in $(seq "${REPEAT:-3}"); do
        t0=$(python3 -c 'import time;print(time.time())')
        hyp=$(MODEL=$model scripts/stt.sh "$dir/$id.wav")
        t1=$(python3 -c 'import time;print(time.time())')
        ts+=("$t1-$t0")
      done
      printf '%s\t%s\n' "$id" "$hyp" >> "$dir/hyps-$model.tsv"
      printf '%s\taudio %ss\twall %s\t%s\n' "$id" "$(audio_secs "$dir/$id.wav")" \
        "$(python3 -c "import statistics as s;t=sorted([$(IFS=,; echo "${ts[*]}")]);print(f'min {t[0]:.2f}s median {s.median(t):.2f}s')")" "$hyp"
    done < fixtures/stt/refs.tsv
    scripts/wer.py fixtures/stt/refs.tsv "$dir/hyps-$model.tsv"
  done
}

if [ "${#ran[@]}" -eq 0 ]; then
  echo "no engine rendered; whisper round trip skipped"
  exit 0
fi
if ! ready; then
  echo "whisper round trip skipped: LocalAI is not ready on 127.0.0.1:${port}"
  exit 0
fi
for engine in "${ran[@]}"; do
  echo "== $engine fixtures"
  render_fixtures "$engine"
  score_engine "$engine"
done
if [ "$(uname -s)" = Darwin ]; then
  echo "load average: $(sysctl -n vm.loadavg)"
else
  echo "load average: $(cut -d' ' -f1-3 /proc/loadavg)"
fi
