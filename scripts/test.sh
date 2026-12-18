#!/bin/sh
# Headless checks. XeLaTeX reading tests run only when xelatex is installed.
set -e
cd "$(dirname "$0")/.."

OUT="${TMPDIR:-/tmp}/pc-tests-$$"
mkdir -p "$OUT"
trap 'rm -rf "$OUT"' EXIT

# Tests run on this machine, so they compile for its CPU. build.sh still ships arm64.
case $(uname -m) in
  arm64) TARGET=arm64-apple-macos13.0 ;;
  x86_64) TARGET=x86_64-apple-macos13.0 ;;
  *) echo "unsupported architecture: $(uname -m)" >&2; exit 1 ;;
esac
SDK=$(xcrun --sdk macosx --show-sdk-path)
SWIFT="swiftc -target $TARGET -sdk $SDK"

echo "▸ conversation memory and answer length"
$SWIFT \
  Sources/Models.swift Sources/ConversationMemory.swift Sources/ChatEngine.swift Sources/Store.swift Sources/Shelf.swift Sources/Evidence.swift Sources/Literature.swift \
  tests/ConversationMemoryTests.swift -o "$OUT/memory"
"$OUT/memory"

echo "▸ shelf"
$SWIFT -framework AppKit \
  Sources/Models.swift Sources/ConversationMemory.swift Sources/Store.swift Sources/Shelf.swift \
  tests/ShelfTests.swift -o "$OUT/shelf"
"$OUT/shelf"

echo "▸ translation layout policy"
$SWIFT -framework AppKit -framework PDFKit \
  Sources/Models.swift Sources/ConversationMemory.swift Sources/PaperLayout.swift Sources/TranslationTeX.swift \
  tests/LayoutPolicyTests.swift -o "$OUT/layout"
"$OUT/layout"

XELATEX=""
for candidate in /Library/TeX/texbin/xelatex /opt/homebrew/bin/xelatex /usr/local/bin/xelatex; do
  if [ -x "$candidate" ]; then XELATEX="$candidate"; break; fi
done
if [ -n "$XELATEX" ]; then
  echo "▸ reading pdf ($XELATEX)"
  $SWIFT -framework AppKit -framework PDFKit \
    Sources/Models.swift Sources/ConversationMemory.swift Sources/PaperLayout.swift \
    Sources/TranslationTeX.swift Sources/LearningReport.swift Sources/FolioTokens.swift Sources/Theme.swift \
    Sources/ReadingNavigator.swift tests/ReadingPDFTests.swift -o "$OUT/reading"
  "$OUT/reading"
else
  echo "▸ reading pdf skipped: xelatex is not installed"
fi

echo "▸ literature library"
$SWIFT -framework AppKit -framework PDFKit \
  Sources/Models.swift Sources/ConversationMemory.swift Sources/Store.swift Sources/Shelf.swift \
  Sources/Literature.swift Sources/ZoteroCatalog.swift tests/LiteratureTests.swift -o "$OUT/literature"
"$OUT/literature"

echo "✓ tests passed"

if command -v node >/dev/null 2>&1; then
  node tests/ResearchStudioTests.js
fi
