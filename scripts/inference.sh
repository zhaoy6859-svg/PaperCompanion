#!/bin/sh
set -eu
# Pinned arm64 build from ggml-org. Weights are handled by bundle-model.sh.
version=b13435
sha=b8fc9481304339d3cc5f65765c15a586ac23685a889e7f1c0d72a2e3218240b4
cache=build/llama-$version
mkdir -p "$cache"
archive="$cache/runtime.tgz"
verify() { echo "$sha  $archive" | shasum -a 256 -c - >/dev/null 2>&1; }
if ! verify; then
    curl --fail --location --retry 4 --proto '=https' -o "$archive" "https://github.com/ggml-org/llama.cpp/releases/download/$version/llama-$version-bin-macos-arm64.tar.gz"
    verify || { echo 'Invalid llama.cpp release checksum' >&2; exit 1; }
fi
tar xzf "$archive" -C "$cache"
out="$1/Contents/Resources/Inference"
mkdir -p "$out"
src="$cache/llama-$version"
for f in "$src"/llama-server "$src"/libllama-server-impl.dylib "$src"/*.1.dylib; do
    cp -L "$f" "$out/"
    codesign --force --sign - --timestamp=none "$out/$(basename "$f")"
done
cp "$src/LICENSE" "$out/LICENSE"
