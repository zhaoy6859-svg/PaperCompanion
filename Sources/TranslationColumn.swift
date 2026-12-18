import AppKit
import SwiftUI

@MainActor private final class TranslationTools:ObservableObject {
    @Published var title = "翻译全文"
    @Published var target = Prefs.shared.translationLanguage
    @Published var custom = false
    @Published var customName = ""
    @Published var busy = false
    @Published var canExport = false
    @Published var status = ""
    @Published var hint:String?
    @Published var failed = false
    weak var owner:TranslationColumn?
}

private struct TranslationStrip:View {
    @ObservedObject var tools:TranslationTools
    var body:some View {
        HStack(spacing:12) {
            Menu {
                ForEach(["简体中文","繁體中文","English","日本語","한국어","Français","Deutsch","Español","Português","Русский","العربية"],id:\.self) { name in
                    Button(name) { tools.target = name; tools.owner?.applyLanguage() }
                }
                Button("自定义…") { tools.customName = tools.target; tools.custom = true }
            } label:{
                HStack(spacing:6) {
                    Image(systemName:"globe")
                    Text(tools.target).lineLimit(1)
                    Image(systemName:"chevron.down").font(.caption2)
                }.padding(.horizontal,14).frame(height:36)
            }.menuStyle(.borderlessButton).menuIndicator(.hidden).frame(width:114,height:36).floatingGlass().disabled(tools.busy)
            .popover(isPresented:$tools.custom) {
                TextField("输入语言，回车应用",text:$tools.customName).onSubmit {
                    let target = tools.customName.trimmingCharacters(in:.whitespacesAndNewlines)
                    guard !target.isEmpty else { return }
                    tools.target = target
                    tools.custom = false
                    tools.owner?.applyLanguage()
                }.frame(width:180).padding()
            }
            Text(tools.status).foregroundStyle(tools.failed ? Color.red:Color.secondary).font(.callout).lineLimit(1).help(tools.hint ?? tools.status)
            Spacer(minLength:0)
            Button { tools.owner?.toggle() } label:{
                Text(tools.title).font(.system(size:13,weight:.medium)).padding(.horizontal,16).frame(height:36)
                    .foregroundStyle(.black).background(Color(nsColor:Folio.glow),in:Capsule())
            }.fixedSize().help("停止或继续，按住 Option 点击重新翻译")
            HStack(spacing:0) {
                Button { tools.owner?.exportPDF() } label:{
                    Image(systemName:"square.and.arrow.up").frame(width:40,height:36).contentShape(Rectangle())
                }.disabled(!tools.canExport).help("导出排版译文")
                Divider().frame(height:14)
                Button { tools.owner?.onClose?() } label:{
                    Image(systemName:"xmark").frame(width:40,height:36).contentShape(Rectangle())
                }.help("收起全文工具")
            }.font(.system(size:15)).floatingGlass()
        }.buttonStyle(.plain).padding(.horizontal,14)
    }
}

import PDFKit
import UniformTypeIdentifiers

/// Completed translation pages are typeset with XeLaTeX, then displayed by PDFKit.
final class TranslationColumn: NSView {
    var onDocumentReady: ((PDFDocument) -> Void)?
    var onJumpToPage: ((Int) -> Void)?
    var onClose: (() -> Void)?
    var onFontSizeChanged: ((CGFloat) -> Void)?
    var onRetranslate: (() -> Void)?
    var onLanguageChanged: ((String) -> Void)?
    private let tools = TranslationTools()
    private let pdfView = PDFView()
    private let meter = NSProgressIndicator()
    private var busy = false
    private var failed = false
    private var doc: PaperDoc?
    private var translations: [Int: String] = [:]
    private var completed: [Int: String] = [:]
    private var pdfURL: URL?
    private var texURL: URL?
    private var generation = UUID()
    private var pending: DispatchWorkItem?
    private let queue = DispatchQueue(label: "PaperCompanion.Typesetting", qos: .userInitiated)
    private var currentLanguage = ""
    private var cacheKey = ""
    private var rendering = false
    private var lastCompile = Date.distantPast
    private var renderedCount = 0
    private var requested: [Int: String] = [:]

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        effectiveAppearance.performAsCurrentDrawingAppearance { layer?.backgroundColor = Folio.canvas.cgColor }
    }
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.backgroundColor = Theme.paperBackground.cgColor
        tools.owner = self
        let row = NSHostingView(rootView:TranslationStrip(tools:tools))
        row.sizingOptions = []
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        meter.isIndeterminate = false
        meter.isHidden = true
        meter.controlSize = .small
        meter.translatesAutoresizingMaskIntoConstraints = false
        addSubview(meter)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo:leadingAnchor),
            row.trailingAnchor.constraint(equalTo:trailingAnchor),
            row.topAnchor.constraint(equalTo:topAnchor),
            row.heightAnchor.constraint(equalToConstant:50),
            meter.leadingAnchor.constraint(equalTo:leadingAnchor),
            meter.trailingAnchor.constraint(equalTo:trailingAnchor),
            meter.bottomAnchor.constraint(equalTo:bottomAnchor),
        ])
        layer?.masksToBounds = true
    }
    required init?(coder: NSCoder) { fatalError() }

    func configure(doc: PaperDoc?, translations: [Int: String], currentPage: Int, fontSize: CGFloat) {
        generation = UUID()
        pending?.cancel()
        self.doc = doc
        self.translations = translations
        self.completed = translations
        currentLanguage = Prefs.shared.translationLanguage
        cacheKey = Prefs.shared.translationCacheKey
        tools.target = currentLanguage
        pdfView.document = nil
        pdfURL = nil
        texURL = nil
        requested = [:]
        rendering = false
        renderedCount = 0
        tools.canExport = false
        busy = false
        failed = false
        meter.isHidden = true
        tools.hint = nil
        tools.failed = false
        tools.busy = false
        tools.status = translations.isEmpty ? "按页保存，可随时暂停" : "已缓存 \(translations.count) 页"
        tools.title = translations.isEmpty ? "翻译全文" : (translations.count == doc?.pages.filter { !$0.text.isEmpty }.count ? "重新翻译" : "继续全文")
        renderPDF()
    }
    func update(translations: [Int: String]) { self.translations = translations }
    func update(currentPage: Int) { /* Original and translated text have independent pagination. */ }
    func setFontSize(_ size: CGFloat) { pdfView.scaleFactor *= size > 13.5 ? 1.1 : 0.9 }
    func showError(_ message: String) {
        busy = false
        failed = true
        meter.isHidden = true
        tools.busy = false
        tools.failed = true
        tools.status = "全文翻译暂停"
        tools.hint = message
        tools.title = "重试全文"
        renderPDF()
    }
    func update(progress: (Int, Int)?) {
        busy = progress.map { $0.0 < $0.1 } ?? false
        failed = false
        tools.failed = false
        tools.hint = nil
        tools.busy = busy
        meter.isHidden = !busy
        let total = doc?.pages.filter { !$0.text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty }.count ?? 0
        if let (done,count) = progress, busy {
            tools.title = "停止翻译"
            tools.status = "正在翻译  ·  已完成 \(done) / \(count) 页"
            meter.maxValue = Double(count)
            meter.doubleValue = Double(done)
            tools.canExport = false
        } else {
            tools.title = translations.isEmpty ? "翻译全文" : translations.count < total ? "继续全文" : "重新翻译"
            tools.status = progress == nil ? "已暂停  ·  已保存 \(translations.count) 页" : "已完成 \(translations.count) 页"
            tools.canExport = texURL != nil && requested == translations
            renderPDF()
        }
    }
    func renderPDF() {
        guard !busy else { return }
        completed = translations
        if requested != completed { tools.canExport = false }
        schedulePDF()
    }
    private func schedulePDF() {
        guard !rendering, !completed.isEmpty, let doc else { return }
        if completed == requested { return }
        pending?.cancel()
        let token = generation
        let pages = completed
        let target = currentLanguage
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.generation == token, !self.busy else { return }
            self.rendering = true
            self.requested = pages
            if !self.failed { self.tools.status = "正在排版 \(pages.count) 页译文…" }
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("PaperCompanion-Translation-" + UUID().uuidString)
            self.queue.async {
                let source = TranslationPDF.source(doc: doc, pages: pages, language: target)
                do { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
                catch { DispatchQueue.main.async { if self.generation == token { self.rendering = false; self.showError(error.localizedDescription) } }; return }
                let tex = folder.appendingPathComponent("translation.tex")
                let result = LearningReport.exportSource(source, to: tex, images:TranslationPDF.images(doc:doc,pages:pages))
                DispatchQueue.main.async {
                    guard self.generation == token else { try? FileManager.default.removeItem(at: folder); return }
                    self.rendering = false
                    self.lastCompile = Date()
                    let oldFolder = self.texURL?.deletingLastPathComponent()
                    self.texURL = tex
                    self.renderedCount = pages.count
                    self.pdfURL = result.pdf
                    self.tools.canExport = !self.busy && self.completed == pages
                    if let url = result.pdf, let document = PDFDocument(url: url) {
                        self.onDocumentReady?(document)
                        if !self.busy && !self.failed {
                            self.tools.status = "已排版 \(pages.count) / \(doc.pageCount) 页"
                        }
                    } else if !self.busy && !self.failed {
                        self.tools.status = "排版失败，可导出 LaTeX 源码"
                        self.tools.hint = result.message
                    }
                    if let oldFolder { try? FileManager.default.removeItem(at: oldFolder) }
                    if self.completed != pages { self.schedulePDF() }
                }
            }
        }
        pending = work
        // Do not rebuild the PDF on every single page: LaTeX compiles the whole document,
        // so coalesce bursts and keep at least 4s between compiles.
        let wait = max(1.2, 4.0 - Date().timeIntervalSince(lastCompile))
        DispatchQueue.main.asyncAfter(deadline: .now() + wait, execute: work)
    }
    fileprivate func applyLanguage() {
        let target = tools.target.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !target.isEmpty else { tools.status = "请输入目标语言"; return }
        if target != currentLanguage { onLanguageChanged?(target) }
    }
    fileprivate func toggle() {
        if !busy && tools.target != currentLanguage {
            guard !tools.target.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else { tools.status = "请输入目标语言"; return }
            applyLanguage()
        }
        onRetranslate?()
    }
    fileprivate func exportPDF() {
        guard let texURL else { return }
        let source = pdfURL ?? texURL
        let panel = NSSavePanel()
        panel.title = pdfURL == nil ? "导出 LaTeX 译文源码" : "导出排版译文 PDF"
        panel.nameFieldStringValue = "译文-\(currentLanguage)." + (pdfURL == nil ? "tex" : "pdf")
        panel.allowedContentTypes = pdfURL == nil ? [UTType(filenameExtension: "tex") ?? .plainText] : [.pdf]
        guard panel.runModal() == .OK, let destination = panel.url else { return }
        do {
            try Data(contentsOf: source).write(to: destination, options: .atomic)
            NSWorkspace.shared.activateFileViewerSelecting([destination])
            tools.status = "已导出 · \(renderedCount) 页译文"
        } catch { tools.status = "导出失败：" + error.localizedDescription }
    }
    static func stripPageEcho(_ text: String) -> String { text }
}
