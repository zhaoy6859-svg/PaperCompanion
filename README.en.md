<p align="center">
  <a href="README.md"><img src="docs/showcase/zh.svg" alt="简体中文"></a>　<a href="README.en.md"><img src="docs/showcase/en.svg" alt="English"></a>
</p>

<div align="center">

<img src="docs/showcase/icon.png" width="112" alt="Foliara">

# Foliara

### Read the paper. Follow the evidence.

A PDF reader and research studio for Mac

<a href="https://github.com/zhaoy6859-svg/PaperCompanion/releases/download/v5.0.1/PaperCompanion-5.0.1.dmg"><img src="docs/showcase/get-en.svg" alt="Get for Mac"></a>　<a href="docs/showcase/Foliara.mp4"><img src="docs/showcase/play-en.svg" alt="Watch the 30-second tour"></a>

**5.0.1**　·　Apple silicon Macs only　·　macOS 13.3+　·　Chinese interface

Free and open source　 · 　Built-in Qwen3 0.6B　 · 　No account, subscription or API key required

[![Browse the 3D library and enter Research Studio](docs/showcase/preview.gif)](docs/showcase/Foliara.mp4)

[Install and verify](https://github.com/zhaoy6859-svg/PaperCompanion/releases/tag/v5.0.1)　 · 　[Guide in Chinese](docs/STUDIO.md)　 · 　[Release notes](https://github.com/zhaoy6859-svg/PaperCompanion/releases)

</div>

## Open a paper before you open Settings.

Choose the third option, **使用内置模型** (Use the built-in model), then drop in a PDF. Select a tricky sentence for translation or ask what a term means in context. The model ships with Foliara, so you can start on a plane with no Wi-Fi.

![First launch](docs/showcase/welcome.png)

## Keep the original in sight.

Read a translation beside the source. Scroll through longer passages independently, expand a wide table or zoom in on a figure with its caption. Press **⇧⌘I** to put the tools away. Come back tomorrow and pick up on the same page.

![Continue reading](docs/showcase/home.jpg)

## Remember the sentence but forgot the title?

Press **⌘K** to search locally indexed text, translations, notes, highlights and conversations. File a paper on several shelves without moving the PDF. You can also bring in papers from a local Zotero library.

![The 3D library](docs/showcase/library.jpg)

## Ten papers later, see where they disagree.

![Research Studio](docs/showcase/research.jpg)

Several land cover datasets report high accuracy. Did their authors validate them the same way?

**Frame the question.** Review Chinese and English search terms, counterexamples and filters. Deep Research can query OpenAlex, Crossref and arXiv. You decide which papers to include.

**Compare the methods.** Add a row for validation methods to the evidence matrix. Read across it to compare sampling, date ranges and resolution. Open a cell to inspect the quotation and page. Abstract-only sources are labeled separately.

| Compare papers | Inspect the source |
| --- | --- |
| ![Evidence matrix](docs/showcase/matrix.jpg) | ![Quotation and page](docs/showcase/source.jpg) |

**Write up your findings.** Export a report with references as Markdown. Models can miss or misinterpret details, especially in equations and tables. Check important numbers and conclusions against the source.

## Three ways to work

| First-launch option | What you get |
| --- | --- |
| 在这台 Mac 上运行 · Run on this Mac | Choose a larger Qwen3 model based on memory and free disk space. Downloads resume, files are verified and the engine releases memory after inactivity. |
| 使用自己的模型 · Bring your own model | Connect LM Studio, Ollama, DeepSeek or a compatible endpoint. A stronger model is recommended for complex reviews and cross-paper reasoning. |
| 使用内置模型 · Use the built-in model | Qwen3 0.6B Q8_0 ships with the app for short translations and lightweight text questions. It cannot process images. |

Switch anytime in **Foliara → 运行模式**. Your library, notes and projects live on your Mac. Local inference works offline. Online searches send queries to academic databases. Fetching external PDFs requires internet access. Cloud providers receive the relevant material and may charge for requests.

## Install

1. [Download the DMG](https://github.com/zhaoy6859-svg/PaperCompanion/releases/download/v5.0.1/PaperCompanion-5.0.1.dmg) and drag Foliara into Applications. A ZIP and SHA-256 checksums are on the [release page](https://github.com/zhaoy6859-svg/PaperCompanion/releases/tag/v5.0.1).
2. This build is ad hoc signed and has not been notarized by Apple. If macOS blocks the first launch, verify the source and checksum before choosing **Open Anyway** in **System Settings → Privacy & Security**.
3. Typeset PDF export requires XeLaTeX. Reading, side-by-side translation and questions work without TeX.

To build from source, install Xcode Command Line Tools and run `./install.sh`. The build fetches and verifies llama.cpp and the model weights. App source is licensed under [MIT](LICENSE). The bundled model uses [Apache 2.0](Resources/Licenses/Qwen3.txt). [Third-party components](Resources/Chat/THIRD_PARTY.md)

The demo uses a saved project and skips network and inference wait times.

---

**Your papers stay yours.**<br>
Your thinking is your own.<br>
Every important conclusion deserves a source you can question.
