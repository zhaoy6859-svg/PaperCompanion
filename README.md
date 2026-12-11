# 论文伴侣 · Paper Companion

[![Build](https://github.com/zhaoy6859-svg/PaperCompanion/actions/workflows/build.yml/badge.svg)](https://github.com/zhaoy6859-svg/PaperCompanion/actions/workflows/build.yml)
[![Windows](https://github.com/zhaoy6859-svg/PaperCompanion/actions/workflows/windows.yml/badge.svg)](https://github.com/zhaoy6859-svg/PaperCompanion/actions/workflows/windows.yml)
[![Release](https://img.shields.io/github/v/release/zhaoy6859-svg/PaperCompanion)](https://github.com/zhaoy6859-svg/PaperCompanion/releases/tag/v2.6.0)
[![License](https://img.shields.io/github/license/zhaoy6859-svg/PaperCompanion)](LICENSE)

**English.** Paper Companion is a desktop PDF reader with an AI sidebar, for someone working through a paper. It ships with no API key. After you open it, paste your own DeepSeek key or any OpenAI-compatible endpoint. The macOS file is [`PaperCompanion-2.6.0.dmg`](https://github.com/zhaoy6859-svg/PaperCompanion/releases/download/v2.6.0/PaperCompanion-2.6.0.dmg) (Apple silicon, macOS 13+). It is the same interface as this repository: a study, a collapsible outline and thumbnails, find in the PDF, a question bar under the paper, and a brief / detailed answer length. The note inside that disk image matches the app. Opening a PDF does not call the model. The Windows file is still [`PaperCompanion-2.5.1-windows-x64.exe`](https://github.com/zhaoy6859-svg/PaperCompanion/releases/download/v2.5.1-windows-beta.1/PaperCompanion-2.5.1-windows-x64.exe) (Windows 10/11 x64, unsigned preview) and does not include the study or the question bar.

## 本机开发版：从检索到阅读

在 Apple 芯片 Mac 上运行 `./build.sh`，再运行 `open "build/论文伴侣.app"`。本分支以 macOS 2.6.0 为基础。

- 从顶部放大镜或「文件 → 在线查文献…」（⇧⌘F）进入。输入标题或主题，OpenAlex 返回最多 25 条结果。点「获取全文并阅读」会尝试索引列出的开放 PDF，校验后缓存在应用数据目录的 `downloads/`。之后从书房或同一检索结果可再次阅读。没有开放 PDF 的条目可点「来源页」。检索与下载无需模型 Key。
- 「Zotero 文献库」显示本机个人库的题录和可读附件，每次切入或点「刷新同步」都重新读取。附件仍在原处，打开后加入书房。默认数据目录是 `~/Zotero`，可选择其他含 `zotero.sqlite` 的目录。Zotero 占用数据库时，通过桌面端的本机 API 读取当前运行的个人库，需在 Zotero 的高级设置中允许本机 API。
- 在在线结果中点「存入 Zotero 题录」。请先打开 Zotero 并选中个人库中要保存的位置。应用按 DOI（缺少 DOI 时按标题和年份）检查重复，通过本机 Connector 保存题录。PDF 缓存由论文伴侣管理。书架、批注和删除操作各自由原应用管理。

## 这是什么

给正在读一篇 PDF 论文的人：左边是论文，右边是可以追问的伴侣。它读你打开的那一篇，按你选的熟悉程度来解释。模型额度在你自己的账号上。

问答和翻译会把论文文本（以及你勾选的页面图片）发到**你自己填写的接口**。默认是 DeepSeek，也可以换成别的 OpenAI 兼容服务，或本机的 Ollama。

## 下载哪个文件

版本徽章指向最新的正式版，也就是 macOS **2.6.0**。Windows 2.5.1 是预发布，不在这个徽章里。

| | 下载这个文件 | 系统 | 打开之后先做的事 |
| --- | --- | --- | --- |
| macOS | [PaperCompanion-2.6.0.dmg](https://github.com/zhaoy6859-svg/PaperCompanion/releases/download/v2.6.0/PaperCompanion-2.6.0.dmg)（6,221,235 字节） | macOS 13+，**仅 Apple 芯片** | 右键打开，到「设置…」粘贴自己的 API Key |
| Windows | [PaperCompanion-2.5.1-windows-x64.exe](https://github.com/zhaoy6859-svg/PaperCompanion/releases/download/v2.5.1-windows-beta.1/PaperCompanion-2.5.1-windows-x64.exe)（166,190,457 字节）或 [同名 .zip](https://github.com/zhaoy6859-svg/PaperCompanion/releases/download/v2.5.1-windows-beta.1/PaperCompanion-2.5.1-windows-x64.zip)（211,711,645 字节） | Windows 10/11 **x64** | 核对 SHA-256，通过 SmartScreen，在「设置」粘贴自己的 API Key |

Windows 那个 Release 的标题仍写成 **Paper Companion 2.4 · Windows Preview**。文件名和 `desktop/package.json` 的版本是 **2.5.1**。以下载文件名为准。

macOS 包是 ad-hoc 签名，没有经过 Apple 公证，第一次打开会碰到 Gatekeeper。Windows 包没有代码签名，第一次打开会碰到 SmartScreen。校验值在下面的「核对文件」。

## 打开之后

安装包里没有 Key。去服务商申请一个，再粘贴进来。Key 保存在本机，按服务地址分开，换地址不会把旧 Key 发给新服务。

1. 打开一篇 PDF。这一步不向模型发请求。
2. 选熟悉程度：完全陌生、了解基础、比较熟悉。每篇论文单独记住，可以改。
3. 在右侧提问。回答支持 Markdown、公式和表格，渲染在本地，不从 CDN 拉脚本。
4. 需要译文时再点「开始翻译」（Windows 上是「精翻全文」）。不点就不会翻译。

macOS 译文要用本机的 `xelatex`（MacTeX 或 TeX Live）。没装 TeX 时，阅读和提问仍然可用。Windows 包自带 Tectonic 0.15.0 和 Noto CJK；**第一次**编译译文或学习报告要联网下载 TeX 宏包，之后走缓存。

## 现在装上的是什么

**macOS 2.6.0** 和本仓库源码是同一套界面。里面有欢迎页、三档熟悉度、PDF 阅读、划线、框选提问、手动翻译、右侧问答、可切换的 OpenAI 兼容服务，以及书房（论文留在原处，可按书架、标题、笔记和提问检索）、可收起的目录和缩略图、正文查找、贴在论文下方的提问条，以及回答篇幅「精简 / 详细」。磁盘里的「安装说明.txt」按这个版本写成：打开论文不会自动翻译，需要译文再点「开始翻译」。2.3.2 那张旧磁盘里的说明仍写着「论文伴侣 2.0」和自动翻译，那一份不要照着做。

**Windows 2.5.1** 里有同一条阅读和问答路径，另有划线笔记、框选（交给视觉模型转写，要勾选页面图片，不是离线 OCR）、可拖动的分栏、按地址分开的 Key、只读工具 `get_paper_page`，以及 429/5xx 在还没输出正文时的有限重试。2.4.1 曾由早期测试者在 Windows 10/11 实机看过（2026-11-15）。2.5.1 这个安装包本身是在 GitHub 的 windows-2022 上打包，并通过了那里的界面和排版测试。

两个系统的论文记录不能互相导入。译文是重排后的文字、公式和表格；源 PDF 里的图要回原文看。扫描版要换一个能看图的模型。

## 界面

macOS 下面三张动图是 2.6.0 这套界面，用的是示例短文，不是一篇已发表论文。再往下的四张静图来自 2.3.2 安装包，欢迎页、熟悉程度、译文和公式在 2.6.0 里仍是这条路径。Windows 欢迎页来自发布 2.5.1 时那次 Actions 启动的安装包（运行 [44452743459](https://github.com/zhaoy6859-svg/PaperCompanion/actions/runs/44452743459)）。其余 Windows 图来自同一次提交上的界面测试，文中的 “Research Paper” 是测试夹具。

### macOS 2.6.0

![书房：搜索和书架](docs/study.gif)

![阅读：目录、查找、论文下方的提问条](docs/reader.gif)

![右侧对话，以及精简或详细](docs/companion.gif)

![欢迎页：选择一篇 PDF 开始](docs/welcome.png)

![打开论文后先选熟悉程度](docs/level.png)

![手动开始翻译；问答在右侧。示例是比特币白皮书](docs/translation.png)

![回答里的公式](docs/chat.png)

### Windows 2.5.1

![安装包启动后的欢迎页](docs/windows-2.5.1-welcome.png)

![三档熟悉程度](docs/windows-2.5.1-familiarity.png)

![原文在左，提问在右。分栏可以拖](docs/windows-2.5.1-reading.png)

![点「精翻全文」之后的译文和公式。页面上的论文是测试夹具](docs/windows-2.5.1-translation.png)

## 安装

### macOS 2.6.0

1. 下载 [PaperCompanion-2.6.0.dmg](https://github.com/zhaoy6859-svg/PaperCompanion/releases/download/v2.6.0/PaperCompanion-2.6.0.dmg)。Intel Mac 打不开里面的程序，它是 arm64。
2. 打开 DMG，把「论文伴侣」拖进「应用程序」。磁盘里的「安装说明.txt」与这个版本的程序一致。
3. 第一次若被拦下：在 Finder 里右键「论文伴侣」→「打开」，或执行  
   `xattr -dr com.apple.quarantine "/Applications/论文伴侣.app"`
4. 菜单「论文伴侣 → 设置…」粘贴你的 API Key，点「测试连接」。
5. `⌘O` 打开 PDF，选熟悉程度，再提问。要译文再点「开始翻译」。

### Windows 2.5.1

1. 下载 `.exe` 或 `.zip`，用下面的 SHA-256 核对。
2. `.exe`：安装器会让你选目录。`.zip`：先完整解压，再运行里面的 `PaperCompanion.exe`。
3. SmartScreen 提示未知发布者时，选「更多信息 → 仍要运行」。
4. 点「设置」。默认接口是 `https://api.deepseek.com`。粘贴这个地址自己的 Key 并保存。留空不会沿用别的地址上的 Key。
5. 「选择论文，开始学习」，选熟悉程度，再提问。要译文再点「精翻全文」。

更细的 Windows 说明在 [desktop/README.md](desktop/README.md)。

## 核对文件

macOS 的两行抄自该 Release 上的 [SHA256SUMS.txt](https://github.com/zhaoy6859-svg/PaperCompanion/releases/download/v2.6.0/SHA256SUMS.txt)。DMG 6,221,235 字节，ZIP 5,914,128 字节。这里没有重新下载安装包再算一遍：

```
59c6cda9f6c78325a7123f8584578235311b6bd63a4214b3601f65438039dbab  PaperCompanion-2.6.0.dmg
8c06150bfe8abb24df7100392b0691e65b99765e9fc985952f9ada9aeb3fa394  PaperCompanion-2.6.0.zip
```

Windows 的两行抄自该 Release 上的 [SHA256SUMS.txt](https://github.com/zhaoy6859-svg/PaperCompanion/releases/download/v2.5.1-windows-beta.1/SHA256SUMS.txt)，这里没有重新下载安装包再算一遍：

```
d0091eb76f23e700e937521d96fc60ad85c04128b737fcc06bd65c260ad8f4e5  PaperCompanion-2.5.1-windows-x64.exe
c921819822a168b62e8fa78513aeab996fa7b3dcf1b7341bb638fb925a012295  PaperCompanion-2.5.1-windows-x64.zip
```

## 和作者机器同一套界面

上面的 macOS **2.6.0** DMG 就是作者日常打开的那套界面：书房、可收起的目录和缩略图、正文查找、贴在论文下方的提问条，以及「精简 / 详细」。`Info.plist` 里的版本是 **2.6.0**。Windows 安装包仍是 2.5.1，没有书房和这条提问条。

在 Apple 芯片的 Mac 上从源码构建，得到的是同一个 App：

```sh
xcode-select --install   # 还没有 Swift 命令行工具时
git clone https://github.com/zhaoy6859-svg/PaperCompanion.git
cd PaperCompanion
./build.sh
open "build/论文伴侣.app"
```

装到 `~/Applications` 用 `./install.sh`。译文 PDF 另需本机 `xelatex`。打开后同样是「论文伴侣 → 设置…」，粘贴你自己的 Key。不要把 Key 写进仓库。

Windows 上从源码跑是 `cd desktop && npm ci && npm start`，那是开发树，不是给访客的安装包。`main` 比 2.5.1 多一个启动闪屏，欢迎页插画也不同；阅读、笔记、框选和问答的行为没有在那次改动里变。

## 模型

每个服务的 Key 分开存在本机。macOS 在 `~/Library/Application Support/PaperCompanion/credentials.json`（权限 0600）。Windows 用 DPAPI 加密后放在 `%APPDATA%/paper-companion-desktop/`。

| 服务 | Base URL |
| --- | --- |
| DeepSeek（默认，支持图片） | `https://api.deepseek.com` |
| OpenAI | `https://api.openai.com/v1` |
| Anthropic Claude | `https://api.anthropic.com/v1` |
| Google Gemini | `https://generativelanguage.googleapis.com/v1beta/openai` |
| 通义千问 | `https://dashscope.aliyuncs.com/compatible-mode/v1` |
| Moonshot Kimi | `https://api.moonshot.cn/v1` |
| 智谱 GLM | `https://open.bigmodel.cn/api/paas/v4` |
| OpenRouter | `https://openrouter.ai/api/v1` |
| 硅基流动 | `https://api.siliconflow.cn/v1` |
| 本机 Ollama | `http://localhost:11434/v1` |

Windows 设置里的预设目前是 DeepSeek、OpenAI、通义千问、Ollama，以及一个自定义地址。macOS 设置里可以选上表全部。

## 边界

- 没有内置 Key，也没有代付的额度。模型费用在你自己的账号上。
- macOS 安装包是 ad-hoc 签名，未经公证。Windows 安装包没有代码签名。第一次打开会被系统拦住，按上面的步骤放行。
- macOS 安装包只有 arm64。Windows 安装包只有 x64。
- 打开论文不会自动翻译。2.6.0 磁盘里的「安装说明.txt」与此一致。2.3.2 磁盘里的说明仍写着自动翻译。
- 译文会尽量保留纸张和边距，宽表在单元格里换行。图不会按坐标搬回原位。难认的公式要对照原文。
- 扫描版依赖视觉模型。超长论文超出上下文时会截断并提示。
- 对话记忆是近期原文加早期摘要，摘要不是逐字记录，失败时保留原对话。
- macOS 与 Windows 的数据目录不能互相搬过去继续用。
- macOS 2.6.0 安装包包含书房和论文下方的提问条。Windows 2.5.1 安装包没有这两处。

## 开发

构建、测试和提交说明在 [CONTRIBUTING.md](CONTRIBUTING.md)。从窗口、PDF、流式请求、公式渲染、LaTeX 到打包的拆解在 [docs/BUILDING.md](docs/BUILDING.md)。

Windows 的 Key 隔离、只读页工具和重试有对应测试：[keys.spec.cjs](desktop/test/keys.spec.cjs)、[tool.test.cjs](desktop/test/tool.test.cjs)、[reliability.test.cjs](desktop/test/reliability.test.cjs)。macOS 的 Key 隔离见 [KeyIsolationTests.swift](tests/KeyIsolationTests.swift)。

## 联系与协议

问题可以开 Issue，或写信到 **zhaoy6859@gmail.com**。

[MIT License](LICENSE) © 2026 [zhaoy6859-svg](https://github.com/zhaoy6859-svg)。代码可以按 MIT 使用、修改和分发。文字和插画版权归作者所有。
