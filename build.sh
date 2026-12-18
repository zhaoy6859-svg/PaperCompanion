#!/bin/sh
# Build Foliara.app from Sources/*.swift — no Xcode project required.
set -e
cd "$(dirname "$0")"

APP_NAME="Foliara"
BUNDLE="build/$APP_NAME.app"
BIN="build/PaperCompanion"

mkdir -p build/mc "$BUNDLE/Contents/MacOS" "$BUNDLE/Contents/Resources"

echo "▸ compiling"
# Always arm64. An Intel CI runner can cross-compile; the shipped app is not an Intel binary.
# Prefer the macOS 26 SDK on hosted runners that also ship Xcode 16.
if [ "${GITHUB_ACTIONS:-}" = true ] && [ -z "${DEVELOPER_DIR:-}" ]; then
  for developer in /Applications/Xcode_26*.app/Contents/Developer; do
    if [ -d "$developer" ]; then export DEVELOPER_DIR="$developer"; fi
  done
fi
SDK=$(xcrun --sdk macosx --show-sdk-path)
swiftc -O \
  -target arm64-apple-macos13.0 \
  -sdk "$SDK" \
  -module-cache-path build/mc \
  -framework WebKit -framework AppKit -framework Carbon -framework PDFKit -framework Security -framework ServiceManagement \
  Sources/*.swift \
  -o "$BIN"

echo "▸ assembling bundle"
cp "$BIN" "$BUNDLE/Contents/MacOS/PaperCompanion"
cp Info.plist "$BUNDLE/Contents/Info.plist"
# Remove artwork from incremental builds made before Warm Folio.
rm -rf "$BUNDLE/Contents/Resources/Companion"
rm -f "$BUNDLE/Contents/Resources/Atlas.png"
if [ -d Resources ]; then ditto Resources "$BUNDLE/Contents/Resources"; fi
if [ -f icon.icns ]; then cp icon.icns "$BUNDLE/Contents/Resources/icon.icns"; fi

sh scripts/inference.sh "$BUNDLE"
sh scripts/bundle-model.sh "$BUNDLE"

echo "▸ signing (ad-hoc)"
codesign --force --sign - --timestamp=none "$BUNDLE"
codesign --verify --strict --deep "$BUNDLE"

echo "✓ $BUNDLE"

# The existing macOS workflow archives the localized bundle and expects its PDF icon.
# Keep the compatibility copy separate from the DMG and ZIP.
if [ "${GITHUB_ACTIONS:-}" = true ]; then
    test -s "$BUNDLE/Contents/Resources/Models/Qwen3-0.6B-Q8_0.gguf"
    test -x "$BUNDLE/Contents/Resources/Inference/llama-server"
    test -s "$BUNDLE/Contents/Resources/Chat/welcome.html"
    legacy="build/论文伴侣.app"
    ditto "$BUNDLE" "$legacy"
    mkdir -p "$legacy/Contents/Resources/Companion/poses"
    sips -s format png -Z 256 icon.icns --out "$legacy/Contents/Resources/Companion/poses/pdf.png" >/dev/null
    codesign --force --sign - --timestamp=none "$legacy"
    codesign --verify --strict --deep "$legacy"
fi
