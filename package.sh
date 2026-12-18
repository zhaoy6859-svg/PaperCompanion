#!/bin/sh
# Build Foliara.app into a distributable DMG + ZIP under dist/.
# Set SKIP_BUILD=1 to package the app ./build.sh already produced.
set -e
cd "$(dirname "$0")"

if [ "${SKIP_BUILD:-}" != "1" ]; then
  ./build.sh
fi

VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" build/Foliara.app/Contents/Info.plist)
APP="Foliara.app"
DIST="dist"
STAGE="build/dmg-stage"
DMG="$DIST/PaperCompanion-$VERSION.dmg"
ZIP="$DIST/PaperCompanion-$VERSION.zip"

rm -rf "$DIST" "$STAGE"
mkdir -p "$DIST" "$STAGE"

# --- staging folder shown in the DMG window
cp -R "build/$APP" "$STAGE/$APP"
ln -s /Applications "$STAGE/Applications"

cat > "$STAGE/安装说明.txt" <<TXT
Foliara ${VERSION}

这是 Apple 芯片（arm64）上的 macOS 应用，ad-hoc 签名，没有内置 API Key。
这一版和仓库源码是同一套界面。

安装
  把「Foliara.app」拖到窗口里的 Applications。

第一次打开
  1. 核对 SHA-256 后，若系统阻止首次打开，请在「系统设置 → 隐私与安全性」中确认来源后选择「仍要打开」。
  2. 第三项「使用内置模型」可直接离线使用 Qwen3 0.6B。
     「Foliara → 运行模式」可重新选择。也可下载更大的本机模型，或自选 API 服务。
  3. ⌘O 或把 PDF 拖进窗口。论文留在原处，并记进书房（⇧⌘L），可按书架、标题、笔记和提问检索。
     打开论文不会向模型发请求，也不会自动翻译。
  4. 阅读时可以收起目录和缩略图，用 ⌘F 在正文里查找。提问写在论文下方的提问条，或写在右侧对话里。
     回答篇幅用「精简 / 详细」切换。
  5. 需要译文时再点「开始翻译」。导出排版译文 PDF 需要本机的 xelatex（MacTeX 或 TeX Live）。
     只阅读、只提问可以不装 TeX。

系统要求
  macOS 13.3 或更新，Apple 芯片。Intel Mac 不能运行这个包。
TXT

# --- DMG
hdiutil create -volname "Foliara $VERSION" \
  -srcfolder "$STAGE" \
  -ov -format UDZO \
  "$DMG" >/dev/null

# --- ZIP (useful for direct download)
ditto -c -k --sequesterRsrc --keepParent "build/$APP" "$ZIP"

printf '%s\n' "$VERSION" > "$DIST/VERSION"

# --- refresh LaunchServices so Finder shows the new icon
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister \
  -f "build/$APP" >/dev/null 2>&1 || true

echo "✓ $DMG"
echo "✓ $ZIP"
du -sh "$DIST"/* | sed 's/^/  /'
