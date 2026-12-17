#!/bin/bash
# Compare kokoro, pocket-tts and caramel on one short sentence and the speech-to-text fixtures.
# Kokoro and pocket-tts need scripts/serve.sh. Caramel needs CARAMEL=1 scripts/setup.sh.
# Prints timings and, when LocalAI is up, the whisper round-trip word error rate.
# A failed fixture render or transcription is printed as FAILED and the run continues.
# The script exits non-zero if any of those cells failed.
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

any_failed=0
mark_failed() {
  echo "FAILED $*"
  any_failed=1
}
reason_of() {
  # Last non-empty stderr line, or the exit status when the command stayed quiet.
  local line status=${2:-1}
  line=$(grep -v '^[[:space:]]*$' "$1" | tail -n 1 || true)
  if [ -n "$line" ]; then
    printf '%s' "$line"
  else
    printf 'exit %s' "$status"
  fi
}

ran=()
for engine in "${engines[@]}"; do
  echo "== $engine sentence"
  out="out/compare/${engine}-sentence.wav"
  if [ "$engine" = caramel ]; then
    if [ ! -x "$py" ]; then
      echo "skip caramel: run CARAMEL=1 scripts/setup.sh"
      continue
    fi
    err=$(mktemp)
    if ! VOICE=${CARAMEL_VOICE:-caramel-2-female} TONE=${TONE:-normal} BEST_OF=${BEST_OF:-1} \
      WARM=1 TTFA=1 scripts/tts.sh caramel out/compare/sentence.txt "$out" 2>"$err"; then
      mark_failed "caramel sentence: $(reason_of "$err")"
      rm -f "$err"
      continue
    fi
    rm -f "$err"
    ran+=("$engine")
    continue
  fi
  if ! ready; then
    echo "skip $engine: LocalAI is not ready on 127.0.0.1:${port}"
    continue
  fi
  ok=1
  for run in 1 2; do
    err=$(mktemp)
    t0=$(python3 -c 'import time;print(time.time())')
    if ! env -u VOICE scripts/tts.sh "$engine" out/compare/sentence.txt "$out" >/dev/null 2>"$err"; then
      mark_failed "$engine sentence run $run: $(reason_of "$err")"
      rm -f "$err"
      ok=0
      break
    fi
    rm -f "$err"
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
  local engine=$1 id voice text dest err log status
  mkdir -p "out/compare/$engine"
  if [ "$engine" = caramel ]; then
    err=$(mktemp)
    status=0
    log=$(VOICE=${CARAMEL_VOICE:-caramel-2-female} TONE=${TONE:-normal} BEST_OF=${BEST_OF:-1} \
      "$py" scripts/caramel-speak.py --fixtures fixtures/stt/refs.tsv "out/compare/caramel" 2>"$err") || status=$?
    [ -n "$log" ] && printf '%s\n' "$log"
    if [ -s "$err" ]; then
      cat "$err" >&2
    fi
    if [ "$status" -ne 0 ]; then
      if ! printf '%s\n' "$log" | grep -q '^FAILED '; then
        mark_failed "caramel fixtures: exit $status $(reason_of "$err")"
      else
        any_failed=1
      fi
    fi
    rm -f "$err"
    return 0
  fi
  while IFS=$'\t' read -r id voice text; do
    [ -n "$id" ] || continue
    dest="out/compare/$engine/$id.wav"
    [ -s "$dest" ] && continue
    printf '%s\n' "$text" > "out/compare/$engine/$id.txt"
    err=$(mktemp)
    if [ "$engine" = kokoro ]; then
      if ! VOICE=$voice scripts/tts.sh kokoro "out/compare/$engine/$id.txt" "$dest" >/dev/null 2>"$err"; then
        mark_failed "$engine $id render: $(reason_of "$err")"
      fi
    elif ! env -u VOICE scripts/tts.sh "$engine" "out/compare/$engine/$id.txt" "$dest" >/dev/null 2>"$err"; then
      mark_failed "$engine $id render: $(reason_of "$err")"
    fi
    rm -f "$err"
  done < fixtures/stt/refs.tsv
}

score_engine() {
  local engine=$1 model id hyp t0 t1 one err audio wall dir
  dir="out/compare/$engine"
  read -r -a models <<< "${MODELS:-whisper-base-en whisper-small-en}"
  for model in "${models[@]}"; do
    echo "== $engine via $model"
    : > "$dir/hyps-$model.tsv"
    : > "$dir/refs-ok-$model.tsv"
    if [ -s "$dir/cmd-tests.wav" ]; then
      err=$(mktemp)
      if ! MODEL=$model scripts/stt.sh "$dir/cmd-tests.wav" >/dev/null 2>"$err"; then
        mark_failed "$engine $model warmup: $(reason_of "$err")"
      fi
      rm -f "$err"
    fi
    while IFS=$'\t' read -r id voice text; do
      [ -n "$id" ] || continue
      if [ ! -s "$dir/$id.wav" ]; then
        mark_failed "$engine $id $model: no audio"
        continue
      fi
      ts=()
      hyp=""
      for _ in $(seq "${REPEAT:-3}"); do
        err=$(mktemp)
        t0=$(python3 -c 'import time;print(time.time())')
        if ! one=$(MODEL=$model scripts/stt.sh "$dir/$id.wav" 2>"$err"); then
          mark_failed "$engine $id $model: $(reason_of "$err")"
          rm -f "$err"
          continue
        fi
        rm -f "$err"
        t1=$(python3 -c 'import time;print(time.time())')
        ts+=("$t1-$t0")
        hyp=$one
      done
      if [ "${#ts[@]}" -eq 0 ]; then
        continue
      fi
      printf '%s\t%s\n' "$id" "$hyp" >> "$dir/hyps-$model.tsv"
      printf '%s\t%s\t%s\n' "$id" "$voice" "$text" >> "$dir/refs-ok-$model.tsv"
      audio=$(audio_secs "$dir/$id.wav" 2>/dev/null || true)
      wall=$(python3 -c "import statistics as s;t=sorted([$(IFS=,; echo "${ts[*]}")]);print(f'min {t[0]:.2f}s median {s.median(t):.2f}s')")
      printf '%s\taudio %ss\twall %s\t%s\n' "$id" "${audio:-?}" "$wall" "$hyp"
    done < fixtures/stt/refs.tsv
    if [ -s "$dir/refs-ok-$model.tsv" ]; then
      scripts/wer.py "$dir/refs-ok-$model.tsv" "$dir/hyps-$model.tsv" || mark_failed "$engine $model wer"
    else
      echo "wer skipped for $engine $model: no successful transcription"
    fi
  done
}

finish() {
  if [ "$(uname -s)" = Darwin ]; then
    echo "load average: $(sysctl -n vm.loadavg)"
  else
    echo "load average: $(cut -d' ' -f1-3 /proc/loadavg)"
  fi
  if [ "$any_failed" -ne 0 ]; then
    echo "compare-voices: one or more cells failed"
    exit 1
  fi
  exit 0
}

if [ "${#ran[@]}" -eq 0 ]; then
  echo "no engine rendered; whisper round trip skipped"
  finish
fi
if ! ready; then
  echo "whisper round trip skipped: LocalAI is not ready on 127.0.0.1:${port}"
  finish
fi
for engine in "${ran[@]}"; do
  echo "== $engine fixtures"
  render_fixtures "$engine"
  score_engine "$engine"
done
finish
