#!/bin/sh
# Build and install Foliara into ~/Applications, then launch it.
set -e
cd "$(dirname "$0")"

./build.sh

DEST="$HOME/Applications"
APP="Foliara.app"
mkdir -p "$DEST"
if pgrep -f "$DEST/$APP/Contents/MacOS/PaperCompanion" >/dev/null; then
  echo "请先退出运行中的原生版，再重新安装。"
  exit 1
fi
if [ -d "$DEST/$APP" ]; then
  BACKUP="$HOME/Library/Application Support/PaperCompanion-Backups"
  mkdir -p "$BACKUP"
  ditto -c -k --keepParent "$DEST/$APP" "$BACKUP/previous-$(date +%Y%m%d-%H%M%S).zip"
  /usr/bin/swift -e 'import Foundation; try FileManager.default.trashItem(at: URL(fileURLWithPath:CommandLine.arguments[1]),resultingItemURL:nil)' "$DEST/$APP"
fi
ditto "build/Foliara.app" "$DEST/$APP"
codesign --verify --strict --deep "$DEST/$APP"

# Let LaunchServices notice the new bundle.
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister \
  -f "$DEST/$APP" >/dev/null 2>&1 || true

open "$DEST/$APP"
echo "✓ 已安装并启动：$DEST/$APP"
echo "  下一步：菜单「Foliara → 设置…」可换 API Key / 模型，⌘O 打开论文"
