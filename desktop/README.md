# Windows desktop · 2.5.1 preview

`Sources/` is the native macOS app. This directory is the Electron preview for Windows 10/11 x64. The published files are on the prerelease tag [`v2.5.1-windows-beta.1`](https://github.com/zhaoy6859-svg/PaperCompanion/releases/tag/v2.5.1-windows-beta.1):

- [PaperCompanion-2.5.1-windows-x64.exe](https://github.com/zhaoy6859-svg/PaperCompanion/releases/download/v2.5.1-windows-beta.1/PaperCompanion-2.5.1-windows-x64.exe) (166,190,457 bytes)
- [PaperCompanion-2.5.1-windows-x64.zip](https://github.com/zhaoy6859-svg/PaperCompanion/releases/download/v2.5.1-windows-beta.1/PaperCompanion-2.5.1-windows-x64.zip) (211,711,645 bytes)
- [SHA256SUMS.txt](https://github.com/zhaoy6859-svg/PaperCompanion/releases/download/v2.5.1-windows-beta.1/SHA256SUMS.txt)

That Release's title still says "Paper Companion 2.4 · Windows Preview". The installer filename and `package.json` `"version"` are 2.5.1. Use the filename.

## For users

Unzip the entire portable archive before running `PaperCompanion.exe`. No Node.js or Python installation is needed. The package is unsigned. SmartScreen may show an unknown publisher: More info → Run anyway, after the checksum matches.

The download has no API key. Open 设置 and paste your own. The packaged build's default Base URL is `https://api.deepseek.com`. Keys are stored per origin (`scheme://host:port`) with Electron safeStorage (Windows DPAPI). Changing the Base URL does not send another origin's key. A public address with no saved key fails with `NO_KEY`; localhost / Ollama may stay keyless. A key encrypted for one Windows account cannot be copied to another account. Settings and paper histories live under `%APPDATA%/paper-companion-desktop/`. Text and optional page images are sent only to the endpoint you configured. Chat rendering has no CDN dependencies.

Import a PDF, choose your familiarity, and ask. Importing a paper makes no model request. Translation starts from 精翻全文. Any target-language name can be entered. Enable page images only for a model that accepts images. DeepSeek's default text model leaves this option off.

The distribution includes Tectonic 0.15.0 and a Noto CJK font. First PDF compilation downloads TeX packages over the internet; later runs reuse Tectonic's cache. Reading and chat work before that download. Keep the original PDF when checking formulas. Translation does not reproduce the source page.

This preview supports PDF text selection, continuous reading, three familiarity levels, multi-language translation, LaTeX PDF/TeX export, right-hand AI chat, persisted conversation summaries, learning reports, highlight notes, and region capture.

Region capture (框选) rasterizes the selected part of the page and, when page images are enabled, asks the configured vision model to transcribe it. The crop is also attached to the next question. It is not offline OCR: enable "发送论文页面图片" and use a vision-capable model. Without vision, the crop is kept and no text is extracted.

Highlights are stored with the paper, drawn over the page, and can carry a note. The right sidebar has a 笔记 tab.

The reader and chat columns can be resized by dragging the divider; the width is remembered. Math validation accepts Babel-style commands such as `\top`.

Tables: the translation prompt requires Markdown pipe tables (outer pipes and a `| --- |` separator). A page whose translated table still looks like space-aligned rows goes through one extra "reshape into a Markdown table" pass before typesetting. The translation cache key was bumped, so existing papers translate again. For table-heavy pages, enable page images and use a vision-capable model; without an image the model only sees flattened PDF text.

There is no migration of a macOS library into this data folder. Scan-only PDFs need an image-capable model. Mixed-column figures and exact source-page alignment are not reconstructed. Rare scripts can need extra fonts.

The 2.4.1 preview was demoed on a real Windows 10/11 machine by an early tester on 2026-11-15. That session is not a second hardware pass of the 2.5.1 installer. CI builds 2.5.1 on windows-2022 and runs the unit tests, Electron UI, LaTeX, packaging, and packaged-app check there.

`main` adds a launch splash and changes the welcome illustration. Those two visuals are absent from the 2.5.1 installer. The splash commit does not change reading, notes, region capture, or chat behavior.

### Code signing

A trusted signature needs a Windows code-signing certificate; there is no way to remove the SmartScreen warning without one. Once you have an OV/EV certificate (`.pfx`) or Azure Trusted Signing, add repository secrets:

- `WINDOWS_CSC_LINK` — base64 of the `.pfx` (or a URL electron-builder can read)
- `WINDOWS_CSC_KEY_PASSWORD` — its password

The Windows workflow passes them to electron-builder, which signs the `.exe` and the installer automatically. Until then, testers should verify `SHA256SUMS.txt` from the release and use "More info → Run anyway".

## Development

Node.js 22+ and npm:

```sh
cd desktop
npm ci
npm test
npm start
```

On Windows, fetch the pinned engine and font before integration tests or packaging:

```sh
npm run fetch:tex
npm run test:e2e
npm run build:win
```

On macOS, the same integration test can use an installed `/Library/TeX/texbin/xelatex`; macOS production builds continue to use `../build.sh` and the Swift app.

The test opens an actual Electron window, uses an ephemeral local mock SSE model server, and creates isolated data under a temporary directory. It does not access real API keys or send papers to an external AI service. `PC_E2E`, `PC_TEST_HOME` and `PC_TEST_PDF` are ignored by packaged applications.

Windows CI runs unit tests, actual UI tests, TeX compilation and export, then builds an NSIS installer and ZIP and verifies the packaged welcome artwork and settings UI. Screenshots, Playwright traces on failure, and reports are uploaded as Actions artifacts. A `v*-windows*` tag publishes a prerelease only after the Windows job succeeds.

## Reliability and read-only tools

- **Credentials are bound to an origin.** Keys are stored per `scheme://host:port`; changing the Base URL (or a provider preset) never reuses a key saved for another service. A public address without a saved key fails with `NO_KEY`; localhost/Ollama may stay keyless. Covered by [`test/keys.spec.cjs`](test/keys.spec.cjs) (two real local servers; asserts service B never receives service A's `Authorization` header) and [`test/reliability.test.cjs`](test/reliability.test.cjs).
- **Read-only tool calling.** The model may call `get_paper_page({page_number})`. The app validates the integer, checks `1..N`, reads the page text from the current PDF and sends it back as a `tool` message. The model decides *whether* to call; the app decides *what is allowed*. Covered by [`test/tool.test.cjs`](test/tool.test.cjs) (normal call, out-of-range page, fragmented arguments, cancellation) and the tool case in [`test/desktop.spec.cjs`](test/desktop.spec.cjs).
- **Failure recovery.** 429/5xx/network failures are retried only while no text has been streamed (3 attempts total by default, configurable via `retries`), honouring `Retry-After` with exponential backoff and jitter. 401/403 are never retried. A stream that already displayed text is never replayed: the partial answer stays in the chat with a "重新生成" button. Covered by [`test/reliability.test.cjs`](test/reliability.test.cjs) and the failure cases in [`test/desktop.spec.cjs`](test/desktop.spec.cjs).

## Dependencies and licenses

- Electron (MIT), PDF.js (Apache-2.0), electron-builder (MIT), Playwright (Apache-2.0). Versions are pinned in `package-lock.json`; build tools are not shipped as application runtime code.
- Shared Marked, DOMPurify, KaTeX and highlight.js: see `../Resources/Chat/THIRD_PARTY.md` and bundled vendor license files.
- Tectonic 0.15.0: downloaded from its official release, archive SHA-256 checked; upstream license included in `resources/tex/TECTONIC-LICENSE.txt`.
- Noto Sans CJK SC, Sans2.004: font SHA-256 checked; SIL Open Font License included in `resources/tex/NOTO-LICENSE.txt`.
- Artwork remains the existing project's companion assets, unchanged.
