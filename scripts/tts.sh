#!/bin/bash
# Usage: scripts/tts.sh MODEL TEXTFILE OUT.wav [INSTRUCTIONS]
set -euo pipefail
model=$1 text=$2 out=$3 instr=${4:-}
python3 -c 'import json,sys;d={"model":sys.argv[1],"input":open(sys.argv[2]).read().replace("\n"," ")}
if sys.argv[3]: d["instructions"]=sys.argv[3]
print(json.dumps(d))' "$model" "$text" "$instr" |
  curl -sf -m 900 127.0.0.1:${PORT:-8081}/tts -H 'Content-Type: application/json' -d @- -o "$out"
file "$out"
