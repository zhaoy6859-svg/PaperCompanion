<p align="center">
  <a href="README.md"><img src="docs/showcase/zh.svg" alt="简体中文"></a>　<a href="README.en.md"><img src="docs/showcase/en.svg" alt="English"></a>
</p>

<div align="center">

<img src="docs/showcase/icon.png" width="112" alt="Foliara">

# Foliara

### 从读懂一段话，到核对一个结论。

为 Mac 打造的论文阅读器与研究工作台

<a href="https://github.com/zhaoy6859-svg/PaperCompanion/releases/download/v5.0.0/PaperCompanion-5.0.0.dmg"><img src="docs/showcase/get-zh.svg" alt="下载 Mac 版"></a>　<a href="docs/showcase/Foliara.mp4"><img src="docs/showcase/play-zh.svg" alt="观看 30 秒演示"></a>

**5.0**　·　仅限 Apple 芯片 Mac　·　macOS 13.3+　·　中文界面

免费开源　 · 　内置 Qwen3 0.6B　 · 　无需账号、订阅或 API Key

[![转动立体书架，进入研究工作台](docs/showcase/preview.gif)](docs/showcase/Foliara.mp4)

[安装与校验](https://github.com/zhaoy6859-svg/PaperCompanion/releases/tag/v5.0.0)　 · 　[使用指南](docs/STUDIO.md)　 · 　[更新记录](https://github.com/zhaoy6859-svg/PaperCompanion/releases)

</div>

## 先读一页，设置可以等。

打开 Foliara，点第三项 **「使用内置模型」**，拖入一篇 PDF。选中一句难懂的话，翻译它，或者问问这个术语在文中是什么意思。模型已经在安装包里，即使在没有网络的飞机上，也能开始读。

![三种启动方式](docs/showcase/welcome.png)

## 把论文摊开，把干扰收起。

原文和译文并排，长段落可以独立滚动。遇到宽表格，展开整表。看到关键插图，放大后对照图注。想安静读一会儿，按 **⇧⌘I** 进入专注阅读。下次打开，从上次停下的那页继续。

![从阅读首页继续上次进度](docs/showcase/home.jpg)

## 想起一句话，就能找回那篇论文。

把一篇文献放进多个专题，PDF 仍在原来的文件夹里。按 **⌘K**，用记得的几个词搜索本机已解析的正文、译文、笔记、划线和问答。也可以从本机 Zotero 文献库导入资料。

![立体书房](docs/showcase/library.jpg)

## 读过十篇论文之后，看看它们在哪里意见不同。

![研究工作台](docs/showcase/research.jpg)

例如，几份土地覆盖数据都声称精度很高，验证方法却一样吗？

**先定问题。** 在研究工作台确认中英文检索词、反例和研究限定。深度研究可查询 OpenAlex、Crossref 和 arXiv。你决定哪些文献值得纳入。

**再看差异。** 在证据矩阵里增加「验证方法」这一行。横向比较每篇论文的样本来源、覆盖年份和分辨率。点开单元格，回到对应页读原句。只有摘要的材料会单独标出。

| 比较多篇文献 | 回到证据出处 |
| --- | --- |
| ![证据矩阵](docs/showcase/matrix.jpg) | ![原文引文与页码](docs/showcase/source.jpg) |

**最后写下判断。** 将带有出处的报告导出为 Markdown。模型可能漏读或误解原文，尤其是复杂公式和表格。重要的数字和结论，请亲自核对。

## 三种方式，随时切换

| 运行方式 | 适合做什么 |
| --- | --- |
| 在这台 Mac 上运行 | 按统一内存和磁盘空间选择更大的 Qwen3 模型。支持断点续传、校验和空闲释放。 |
| 使用自己的模型 | 接入已有的 LM Studio、Ollama、DeepSeek 或兼容接口。复杂综述与跨论文推理建议用更强模型。 |
| 使用内置模型 | Qwen3 0.6B Q8_0 随 Mac 版安装。适合短句翻译和轻量文本问答，不支持图片输入。 |

在 **Foliara → 运行模式** 中重新选择。书架、笔记和项目保存在本机。本地推理无需联网。在线查文献会发送检索词，获取外部全文需要网络。使用云端模型会向所选服务发送相关内容，并可能产生费用。

## 安装

1. [下载 DMG](https://github.com/zhaoy6859-svg/PaperCompanion/releases/download/v5.0.0/PaperCompanion-5.0.0.dmg)，将 Foliara 拖入「应用程序」。也可在[发布页](https://github.com/zhaoy6859-svg/PaperCompanion/releases/tag/v5.0.0)下载 ZIP 与 SHA-256 校验文件。
2. 此版本采用本机临时签名，未经 Apple 公证。若首次打开受阻，请先核对来源和校验值，再到「系统设置 → 隐私与安全性」中选择「仍要打开」。
3. 如需导出排版译文 PDF，请另装 XeLaTeX。阅读、双语对照与问答无需安装 TeX。

从源码构建时，在装有 Xcode 命令行工具的 Mac 上运行 `./install.sh`。构建脚本会获取并校验 llama.cpp 与 Qwen3 权重。应用源码采用 [MIT](LICENSE)，内置模型采用 [Apache 2.0](Resources/Licenses/Qwen3.txt)。[第三方组件](Resources/Chat/THIRD_PARTY.md)

演示使用已保存的示例项目，未展示联网和推理等待时间。

---

**你的文献，永远属于你。**<br>
你的思考，永远由你决定。<br>
每一个重要的结论，都值得追问它的出处。
