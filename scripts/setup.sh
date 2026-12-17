#!/bin/bash
# Download the LocalAI macOS arm64 binary and install the voices and whisper models used in the trials.
# CARAMEL=1 also downloads Caramel-2 (about 2.4 GB) into backends/caramel-2, checksum-checked.
# Weights are not committed. On Apple Silicon the runtime is MLX; elsewhere it is the PyTorch port.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION=${LOCALAI_VERSION:-v4.12.1}

install_localai() {
  mkdir -p bin models backends out
  asset="local-ai-$VERSION-darwin-arm64"
  gh release download "$VERSION" --repo mudler/LocalAI -p "$asset" -O bin/local-ai --clobber
  gh release download "$VERSION" --repo mudler/LocalAI -p "LocalAI-$VERSION-checksums.txt" -O bin/checksums.txt --clobber
  want=$(awk -v a="$asset" '$2 == a {print $1}' bin/checksums.txt)
  got=$(shasum -a 256 bin/local-ai | awk '{print $1}')
  if [ -z "$want" ] || [ "$want" != "$got" ]; then
    echo "checksum FAILED for $asset (expected '${want:-none}', got $got)" >&2
    rm -f bin/local-ai
    exit 1
  fi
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
}

# Download one file to dest and require sha256. A file already at dest with the right hash is kept.
fetch() {
  local sum=$1 dest=$2 url=$3 got tmp
  if [ -f "$dest" ]; then
    got=$(shasum -a 256 "$dest" | awk '{print $1}')
    if [ "$got" = "$sum" ]; then
      echo "ok $dest"
      return 0
    fi
    echo "replacing $dest (checksum was $got)" >&2
  fi
  mkdir -p "$(dirname "$dest")"
  tmp=$(mktemp "${dest}.XXXXXX")
  curl -fL --retry 3 --retry-delay 2 -o "$tmp" "$url" || { rm -f "$tmp"; exit 1; }
  got=$(shasum -a 256 "$tmp" | awk '{print $1}')
  if [ "$got" != "$sum" ]; then
    echo "checksum FAILED for $dest (expected $sum, got $got)" >&2
    rm -f "$tmp"
    exit 1
  fi
  mv "$tmp" "$dest"
  echo "fetched $dest"
}

install_caramel() {
  local root py runtime
  local hf mlx pt
  command -v uv >/dev/null || { echo "Caramel-2 needs uv and Python 3.12. Install uv from https://docs.astral.sh/uv/ and re-run." >&2; exit 1; }
  root=backends/caramel-2
  mkdir -p "$root/weights"
  # Pinned revisions: HF weights c9d3330b, MLX sources f44268ee, PyTorch port de2043aa.
  # Apache 2.0, Cloudy (https://cloudy.so). LICENSE and NOTICE are downloaded with the code.
  hf=https://huggingface.co/naklecha/caramel-2/resolve/c9d3330b16626cbbf49339387c67386326aed792
  mlx=https://raw.githubusercontent.com/naklecha/caramel-2/f44268ee688ffb1d857c65905e0e35a5e5dd30f8
  pt=https://raw.githubusercontent.com/sdz-1997/caramel-2/de2043aad9fbc93d0c012a2b9e1671dc5b5264f7
  while read -r sum dest url; do
    [ -n "$sum" ] || continue
    fetch "$sum" "$root/$dest" "$url"
  done <<EOF
d9950fcaf615df64dcf381fb87fc3a3ec9d662c6e0141121a87ee43009bae47b caramel.py ${mlx}/caramel.py
dddc15713dccf15f44a54a37d208b7f4beef13f825f6e23388864ad8e5a32f55 caramel_torch.py ${pt}/caramel_torch.py
9c2a0dd8b9e11615299a85843f0fbffb88bb5ef3b3fba2925e83b3fb5b1fb9fb requirements.txt ${mlx}/requirements.txt
cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30 LICENSE ${mlx}/LICENSE
fbcaaf333db910e44f017df16ef68cc35e75f0e822a4a09b4f06dd9e67404ce1 NOTICE ${mlx}/NOTICE
EOF
  runtime=torch
  if [ "$(uname -s)" = Darwin ] && [ "$(uname -m)" = arm64 ]; then
    runtime=mlx
  fi
  uv venv --allow-existing --python 3.12 "$root/.venv"
  py=$root/.venv/bin/python
  if [ "$runtime" = mlx ]; then
    uv pip install --python "$py" -r "$root/requirements.txt"
  else
    # Community PyTorch port (sdz-1997/caramel-2). CPU wheels: this path is for a smoke test off Apple Silicon.
    uv pip install --python "$py" 'torch==2.9.1' --index-url https://download.pytorch.org/whl/cpu
    uv pip install --python "$py" \
      safetensors 'tokenizers==0.22.2' 'numpy==2.2.6' 'scipy==1.15.3' \
      'soundfile==0.13.1' 'pyloudnorm==0.2.0'
  fi
  while read -r sum dest url; do
    [ -n "$sum" ] || continue
    fetch "$sum" "$root/$dest" "$url"
  done <<EOF
8e1d5c0363d9cc824d7ac4030c7e67234c4a518566d9ad15b9275b634d2b937e weights/config.json ${hf}/config.json
f8984687e4a92a3503d521396d454b7d68e9fdaab2a0288eb3536c7c1aa4bc20 weights/tokenizer.json ${hf}/tokenizer.json
d7d9b56e15e1a2be6a4200cfae415a86f3c91ef6122a85a1a35ff747dd6f76f1 weights/voices.safetensors ${hf}/voices.safetensors
ca9f684d651c06ce388a091300afac81675102c10a11b39f4454adc721fe1e73 weights/vocoder.safetensors ${hf}/vocoder.safetensors
8b450164f911c252e4bf3c6814acc4baf7c1c77d9c991fa0c129da07a87ff08a weights/model.safetensors ${hf}/model.safetensors
EOF
  echo "Caramel-2 ready ($runtime) in $root. Apache 2.0, Cloudy (https://cloudy.so); see $root/LICENSE and $root/NOTICE."
}

if [ "${CARAMEL:-0}" = 1 ] && [ "$(uname -s)" != Darwin ]; then
  echo "Skipping the LocalAI darwin-arm64 binary on $(uname -s); installing Caramel-2 only."
else
  install_localai
fi
if [ "${CARAMEL:-0}" = 1 ]; then
  install_caramel
fi
