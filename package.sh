#!/bin/sh
# Build 论文伴侣.app into a distributable DMG + ZIP under dist/.
# Set SKIP_BUILD=1 to package the app ./build.sh already produced.
set -e
cd "$(dirname "$0")"

if [ "${SKIP_BUILD:-}" != "1" ]; then
  ./build.sh
fi

VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" build/论文伴侣.app/Contents/Info.plist)
APP="论文伴侣.app"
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
论文伴侣 Paper Companion ${VERSION}

这是 Apple 芯片（arm64）上的 macOS 应用，ad-hoc 签名，没有内置 API Key。
这一版和仓库源码是同一套界面。

安装
  把「论文伴侣.app」拖到窗口里的 Applications。

第一次打开
  1. 若提示无法验证开发者：在 Finder 里右键 App →「打开」，或执行
       xattr -dr com.apple.quarantine "/Applications/论文伴侣.app"
  2. 菜单「论文伴侣 → 设置…」（⌘,）粘贴你自己的 API Key，点「测试连接」。
     默认是 DeepSeek，也可以改成任意 OpenAI 兼容接口。安装包不提供 Key。
  3. ⌘O 或把 PDF 拖进窗口。论文留在原处，并记进书房（⇧⌘L），可按书架、标题、笔记和提问检索。
     打开论文不会向模型发请求，也不会自动翻译。
  4. 阅读时可以收起目录和缩略图，用 ⌘F 在正文里查找。提问写在论文下方的提问条，或写在右侧对话里。
     回答篇幅用「精简 / 详细」切换。
  5. 需要译文时再点「开始翻译」。排版需要本机的 xelatex（MacTeX 或 TeX Live）。
     只阅读、只提问可以不装 TeX。

系统要求
  macOS 13 或更新，Apple 芯片。Intel Mac 不能运行这个包。
TXT

# --- DMG
hdiutil create -volname "论文伴侣 $VERSION" \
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
