#!/bin/bash
# Usage: [VOICE=name-or-wav-path] [TONE=name] scripts/tts.sh MODEL TEXTFILE OUT.wav [INSTRUCTIONS]
# MODEL caramel uses Caramel-2 (CARAMEL=1 scripts/setup.sh). VOICE is caramel-2-female or
# caramel-2-male, TONE is normal, thinking, happy, excited, serious or shout, and pause
# hints such as <p:500> go in the text. BEST_OF defaults to 1 (the upstream default is 4).
# Any other MODEL is a LocalAI model on 127.0.0.1:$PORT. INSTRUCTIONS is the LocalAI field.
set -euo pipefail
model=$1 text=$2 out=$3 instr=${4:-}
if [ "$model" = caramel ]; then
  root=$(cd "$(dirname "$0")/.." && pwd)/backends/caramel-2
  py=$root/.venv/bin/python
  [ -x "$py" ] || { echo "caramel is not installed; run CARAMEL=1 scripts/setup.sh" >&2; exit 1; }
  if [ -n "$instr" ]; then
    echo "caramel reads TONE and pause tokens in the text; ignoring the instructions argument" >&2
  fi
  # CARAMEL_ROOT, when unset, is resolved from caramel-speak.py's own path.
  err=$(mktemp)
  if ! log=$(VOICE=${VOICE:-caramel-2-female} TONE=${TONE:-normal} BEST_OF=${BEST_OF:-1} \
    SEED=${SEED:-697} STEPS=${STEPS:-16} \
    "$py" "$(dirname "$0")/caramel-speak.py" "$text" "$out" 2>"$err"); then
    cat "$err" >&2
    rm -f "$err"
    exit 1
  fi
  cat "$err" >&2
  rm -f "$err"
  printf '%s\n' "$log"
  wrote=$(printf '%s\n' "$log" | sed -n 's/^wrote=//p' | tail -n 1)
  if [ -z "$wrote" ] || [ ! -s "$wrote" ]; then
    echo "caramel did not write a wav (asked for $out)" >&2
    exit 1
  fi
  file "$wrote"
  exit 0
fi
python3 -c 'import json,sys;d={"model":sys.argv[1],"input":open(sys.argv[2]).read().replace("\n"," ")}
if sys.argv[3]: d["instructions"]=sys.argv[3]
if sys.argv[4]: d["voice"]=sys.argv[4]
print(json.dumps(d))' "$model" "$text" "$instr" "${VOICE:-}" |
  curl -sf -m 900 127.0.0.1:"${PORT:-8081}"/tts -H 'Content-Type: application/json' -d @- -o "$out"
file "$out"
