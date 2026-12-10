# 参与贡献

感谢你对论文伴侣的兴趣！项目包含 macOS 原生版和 Windows 桌面预览版，代码量不大，欢迎提 Issue 或 PR。

## 环境

- macOS 13+
- Swift Command Line Tools（`xcode-select --install`）
- 只编译 App 不需要 TeX；要让「译文 / 学习报告」跑通，需要 MacTeX 或 TeX Live（`xelatex`）

## 构建与运行

```sh
./build.sh
open "build/论文伴侣.app"
```

安装到 `~/Applications`：

```sh
./install.sh
```

打包 DMG / ZIP（仅 Apple 芯片的 Mac）：

```sh
./package.sh   # dist/PaperCompanion-<版本>.dmg 与同名 .zip
```

DMG 里的「安装说明.txt」由 `package.sh` 按当前版本写成，必须和程序一致：打开 PDF 不会请求模型，翻译要点「开始翻译」，并写上书房、正文查找、论文下方的提问条和「精简 / 详细」。2.6.0 的磁盘用的是这份说明。2.3.2 那张磁盘里的说明仍写着 2.0 和自动翻译，不要照着那份旧说明操作。

## 测试

```sh
./scripts/test.sh
```

脚本会跑记忆与回答篇幅、书房、译文版式。本机有 XeLaTeX 时还会编译译文 PDF。macOS CI 在构建之后执行同一脚本。

`tests/ReaderSwitchTests.swift` 需要图形会话；`tests/RichTranscriptTests.swift` 需要 WebKit。

不要在测试里调用真实模型：设置 `PAPER_COMPANION_HOME` 到临时目录并显式设置 `DEEPSEEK_API_KEY=''`。

## 提交 PR

1. 从 `main` 切分支，改动尽量聚焦
2. 跑一遍 `./build.sh` 和 `./scripts/test.sh`，确认没有编译警告新增
3. 界面改动附截图；翻译/排版改动附上前后对比
4. 不要提交 API Key、`credentials.json`、`dist/`、`build/`

## 代码风格

- Swift：4 空格缩进，遵循现有文件的命名和分层
- 中文文案放在 UI 层，模型提示词在 `TranslationService` / `ChatEngine`
- 新增用户可见行为时，同步更新 README

## 联系

有任何问题欢迎邮件交流：**zhaoy6859@gmail.com**

## Windows 开发与云端测试

Windows 代码在 `desktop/`；先 `npm ci`，再 `npm test`。Windows 上运行 `npm run fetch:tex`、`npm run test:e2e`、`npm run build:win`。完整说明见 [desktop/README.md](desktop/README.md)。`.github/workflows/windows.yml` 在 Windows 云端验证真实 UI、模拟模型和 PDF 编译，上传截图及安装包。macOS Swift 构建保持独立。
