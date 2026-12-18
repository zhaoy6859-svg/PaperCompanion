#!/bin/sh
set -eu
name=Qwen3-0.6B-Q8_0.gguf
sha=9465e63a22add5354d9bb4b99e90117043c7124007664907259bd16d043bb031
dest="$1/Contents/Resources/Models"
cache="build/models/$name"
mkdir -p build/models "$dest"
check() { echo "$sha  $1" | shasum -a 256 -c - >/dev/null 2>&1; }
if ! check "$cache"; then
  if check "$HOME/Library/Application Support/PaperCompanion/Models/$name"; then
    cp "$HOME/Library/Application Support/PaperCompanion/Models/$name" "$cache"
  else
    url="https://modelscope.cn/models/Qwen/Qwen3-0.6B-GGUF/resolve/master/$name"
    if ! curl -fL --retry 2 --proto '=https' "$url" -o "$cache" || ! check "$cache"; then
      curl -fL --retry 3 --proto '=https' "https://huggingface.co/Qwen/Qwen3-0.6B-GGUF/resolve/main/$name" -o "$cache"
    fi
  fi
fi
check "$cache" || { echo "Qwen3 checksum mismatch" >&2; exit 1; }
cp "$cache" "$dest/$name"
