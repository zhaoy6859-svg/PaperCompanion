import AppKit
import PDFKit
import SwiftUI
import UniformTypeIdentifiers

final class MainWindowController: NSWindowController, NSWindowDelegate, AssistantPaneDelegate {
    private lazy var reader = ReaderPane()
    private lazy var assistant = AssistantPane()

    private let header = NSView()
    private let titleLabel = NSTextField(labelWithString: "Foliara")
    private let modes = ReaderModes()
    private var sideBottom:NSLayoutConstraint?
    private var readerTop:NSLayoutConstraint!
    private var readerBottom:NSLayoutConstraint!
    private let more = NSButton()
    private var literatureWindow: LiteratureWindow?
    private let discoverButton = NSButton()
    private let recentsButton = NSButton()
    private let navigatorButton = NSButton()
    private var navigatorOn = false
    private var priorPanels: (sidebar: Bool, navigator: Bool)?
    @objc func toggleFocusMode() {
        guard state != nil else { return }
        if let previous = priorPanels {
            priorPanels = nil
            reader.focusPage(false, navigator: previous.navigator)
            showSidebar(previous.sidebar)
        } else {
            let saved = (sidebarVisible, navigatorOn)
            showSidebar(false)
            priorPanels = saved
            reader.focusPage(true, navigator: false)
        }
        updateMode()
        reader.refitIfNeeded()
    }
    private let regionButton = NSButton()

    private let footer = NSView()
    private lazy var footerHeight = footer.heightAnchor.constraint(equalToConstant:78)
    private let statusLabel = NSTextField(labelWithString: "")
    private let assistantHost = NSView()
    private var assistantWidth: NSLayoutConstraint!
    private var levelPicker: ReadingLevelWindow?
    private var sidebarVisible = true

    private var state: DocState?
    private var lounge = LoungeRecord()
    private var attachedJPEG: Data?
    private var carryQuestion: String?
    private var pdfDocument: PDFDocument?
    private let engine = ChatEngine()
    private let reportEngine = ChatEngine()
    private var reportRunning = false
    private var systemSelection:NSView?
    private let translator = TranslationService()

    private var anchor: AskContext?
    private var currentPage = 0
    private var isLoading = false
    private var studyBuffer = ""

    var onOpenSettings: (() -> Void)?
    private var startupDocument: URL? = nil

    // MARK: - Init

    convenience init(startupDocument: URL? = nil) {
        let visible = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let width = min(visible.width - 24, 1800)
        let height = min(visible.height - 32, 1200)
        let window = NSWindow(contentRect: NSRect(x: visible.midX - width / 2, y: visible.midY - height / 2, width: width, height: height),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered,
                              defer: false)
        window.title = "Foliara"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.minSize = NSSize(width: 900, height: 600)
        window.isReleasedWhenClosed = false
        window.setFrameAutosaveName("PaperCompanion.Reader.v4")
        window.backgroundColor = Theme.paperBackground
        Debug.log("mw: init")
        self.init(window: window)
        Debug.log("mw: init returned")
        self.startupDocument = startupDocument
        Debug.log("mw: startup set")
        window.delegate = self
        Debug.log("mw: delegate set")
        buildUI()
        if let startup = startupDocument {
            open(url: startup)
        } else {
            reader.show(document: nil, empty: true)
            presentLounge()
            showSidebar(false, animated: false)
            setReadingChrome(visible: false)
            updateHeaderAvailability()
        }
    }

    // MARK: - Layout

    private func buildUI() {
        guard let window else { return }
        let root = DropRootView()
        root.onDropFile = { [weak self] url in self?.openOrImport(url) }
        root.wantsLayer = true
        root.layer?.backgroundColor = Theme.paperBackground.cgColor
        root.onAppearance = { [weak self,weak root] in
            root?.layer?.backgroundColor = Theme.paperBackground.cgColor
            self?.header.layer?.backgroundColor = Theme.paperHeader.cgColor
            self?.footer.layer?.backgroundColor = Theme.paperHeader.cgColor
            self?.assistantHost.layer?.backgroundColor = Theme.paperBackground.cgColor
            self?.header.subviews.filter { $0 is NSStackView }.forEach { $0.layer?.backgroundColor = Folio.page.cgColor }
        }
        window.contentView = root

        Debug.log("ui: header")
        buildHeader()
        Debug.log("ui: footer")
        buildFooter()

        reader.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(header)
        root.addSubview(footer)
        root.addSubview(reader)
        assistantHost.wantsLayer = true
        assistantHost.layer?.backgroundColor = Theme.paperBackground.cgColor
        assistantHost.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(assistantHost)
        readerTop = reader.topAnchor.constraint(equalTo:root.topAnchor)
        readerBottom = reader.bottomAnchor.constraint(equalTo:root.bottomAnchor)
        assistantWidth = assistantHost.widthAnchor.constraint(equalToConstant: 468)
        NSLayoutConstraint.activate([
            header.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            header.topAnchor.constraint(equalTo: root.topAnchor),
            header.heightAnchor.constraint(equalToConstant: 60),
            footer.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            footer.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            footer.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            footerHeight,
            reader.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            reader.trailingAnchor.constraint(equalTo: assistantHost.leadingAnchor, constant: -1),
            readerTop, readerBottom,
        ])
        assistant.translatesAutoresizingMaskIntoConstraints = false
        assistantHost.addSubview(assistant)
        let dock = reader.askDock
        dock.isHidden = true
        dock.translatesAutoresizingMaskIntoConstraints = false
        assistantHost.addSubview(dock)
        NSLayoutConstraint.activate([
            dock.leadingAnchor.constraint(equalTo:assistantHost.leadingAnchor,constant:8),
            dock.trailingAnchor.constraint(equalTo:assistantHost.trailingAnchor,constant:-10).priority(.defaultHigh),
            dock.widthAnchor.constraint(greaterThanOrEqualToConstant:320),
            dock.bottomAnchor.constraint(equalTo:assistantHost.bottomAnchor,constant:-6)
        ])
        NSLayoutConstraint.activate([
            assistantHost.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            assistantHost.topAnchor.constraint(equalTo: reader.topAnchor),
            assistantHost.bottomAnchor.constraint(equalTo: reader.bottomAnchor),
            assistantWidth,
        ])
        for inset in [
            assistant.leadingAnchor.constraint(equalTo: assistantHost.leadingAnchor, constant: 8),
            assistant.trailingAnchor.constraint(equalTo: assistantHost.trailingAnchor, constant: -10),
            assistant.topAnchor.constraint(equalTo: assistantHost.topAnchor, constant: 8),
        ] {
            inset.priority = .defaultHigh
            inset.isActive = true
        }
        Debug.log("ui: assistant")
        Debug.log("ui: wire")
        assistant.delegate = self
        wireReader()
        NotificationCenter.default.addObserver(forName: .PDFViewScaleChanged, object: reader.pdfView, queue: .main) { [weak self] _ in self?.updateZoomLabel() }
        Store.onSaveError = { [weak self] message in self?.statusLabel.stringValue = message }
        Debug.log("ui: wired")
        Debug.log("ui: done")
    }

    private func buildHeader() {
        header.wantsLayer = true
        header.layer?.backgroundColor = Theme.paperHeader.cgColor
        header.translatesAutoresizingMaskIntoConstraints = false

        recentsButton.iconSetup("chevron.left",tip:"返回 (⇧⌘L)",target:self,action:#selector(showLibrary),size:38)
        navigatorButton.iconSetup("sidebar.left",tip:"目录与缩略图",target:self,action:#selector(toggleNavigator),size:38)
        discoverButton.iconSetup("magnifyingglass",tip:"在论文中查找",target:self,action:#selector(findHere),size:38)
        regionButton.iconSetup("rectangle.dashed",tip:"框选提问",target:self,action:#selector(toggleRegion),size:38)
        more.iconSetup("ellipsis",tip:"更多操作",target:self,action:#selector(actions),size:38)
        titleLabel.font = Theme.text(15, weight:.semibold)
        titleLabel.lineBreakMode = .byTruncatingMiddle
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for:.horizontal)
        let left = NSStackView(views:[recentsButton,navigatorButton])
        let right = NSStackView(views:[discoverButton,regionButton,more])
        for group in [left,right] {
            group.spacing = 1
            group.wantsLayer = true
            group.layer?.cornerRadius = 19
            group.layer?.backgroundColor = Folio.page.cgColor
        }
        for view in [left,titleLabel,right] {
            view.translatesAutoresizingMaskIntoConstraints = false
            header.addSubview(view)
            view.centerYAnchor.constraint(equalTo:header.centerYAnchor).isActive = true
        }
        NSLayoutConstraint.activate([
            left.leadingAnchor.constraint(equalTo:header.leadingAnchor,constant:88),
            titleLabel.centerXAnchor.constraint(equalTo:header.centerXAnchor).priority(.defaultHigh),
            titleLabel.leadingAnchor.constraint(greaterThanOrEqualTo:left.trailingAnchor,constant:20),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo:right.leadingAnchor,constant:-20),
            right.trailingAnchor.constraint(equalTo:header.trailingAnchor,constant:-20)
        ])
    }
    @objc private func findHere() { reader.beginFind() }
    @objc private func actions() {
        let menu = NSMenu()
        for (label,selector) in [("打开论文…",#selector(pickFile)),("在线检索…",#selector(discover)),("多篇研读…",#selector(showReview)),("全文翻译与导出",#selector(toggleCompare)),("设置…",#selector(openSettings))] {
            menu.addItem(withTitle:label,action:selector,keyEquivalent:"").target = self
        }
        menu.popUp(positioning:nil,at:NSPoint(x:0,y:more.bounds.height),in:more)
    }
    private func selectMode(_ id:Int) {
        guard state != nil else { return }
        if reader.isTranslationVisible && id != 2 { reader.setTranslationVisible(false) }
        if id == -1 { showSidebar(false); window?.makeFirstResponder(reader.pdfView); return }
        if id == 2 {
            showParallel()
        } else {
            showSidebar(true)
            assistant.selectTab(id)
            if id == 0 { reader.askDock.focusComposer() }
        }
        updateMode()
    }
    private func updateMode() {
        modes.selected = sidebarVisible ? assistant.selectedTab : -1
        modes.focused = priorPanels != nil
        if state != nil {
            header.isHidden = modes.focused
            readerTop.constant = modes.focused ? 32 : 60
            readerBottom.constant = modes.focused ? -46 : -78
            footerHeight.constant = modes.focused ? 46:78
        }
        let showComposer = sidebarVisible && assistant.selectedTab == 0
        let dock = reader.askDock
        dock.isHidden = !showComposer
        sideBottom?.isActive = false
        sideBottom = assistant.bottomAnchor.constraint(equalTo:showComposer ? dock.topAnchor : assistantHost.bottomAnchor,constant:showComposer ? -4:-10)
        sideBottom?.isActive = true
        reader.layoutSubtreeIfNeeded()
    }

    private func buildFooter() {
        footer.wantsLayer = true
        footer.layer?.backgroundColor = Theme.paperHeader.cgColor
        footer.translatesAutoresizingMaskIntoConstraints = false

        statusLabel.font = Theme.text(10.5)
        statusLabel.textColor = .tertiaryLabelColor
        statusLabel.lineBreakMode = .byTruncatingTail
        statusLabel.setContentCompressionResistancePriority(.defaultLow, for:.horizontal)
        statusLabel.alignment = .right
        statusLabel.translatesAutoresizingMaskIntoConstraints = false

        footer.addSubview(statusLabel)
        modes.control = { [weak self] key in
            guard let self else { return }
            switch key {
            case "prev": self.prevPage()
            case "next": self.nextPage()
            case "minus": self.zoomOut()
            case "plus": self.zoomIn()
            case "fit": self.fitWidth()
            case "focus": self.toggleFocusMode()
            default: if let number = Int(key) { self.assistantDidJumpToPage(number-1) }
            }
        }
        let dock = NSHostingView(rootView:ReaderDock(modes:modes))
        dock.sizingOptions = []
        dock.translatesAutoresizingMaskIntoConstraints = false
        footer.addSubview(dock)
        modes.choose = { [weak self] in self?.selectMode($0) }
        NSLayoutConstraint.activate([
            dock.leadingAnchor.constraint(equalTo:footer.leadingAnchor),
            dock.trailingAnchor.constraint(equalTo:footer.trailingAnchor),
            dock.topAnchor.constraint(equalTo:footer.topAnchor),
            dock.bottomAnchor.constraint(equalTo:footer.bottomAnchor),
            statusLabel.leadingAnchor.constraint(equalTo:footer.leadingAnchor,constant:16),
            statusLabel.widthAnchor.constraint(lessThanOrEqualTo:footer.widthAnchor,multiplier:0.28),
            statusLabel.bottomAnchor.constraint(equalTo:footer.bottomAnchor,constant:-1)
        ])
    }

    private func setReadingChrome(visible: Bool) {
        header.isHidden = !visible
        footer.isHidden = !visible
        readerTop.constant = visible ? 60:0
        readerBottom.constant = visible ? -78:0
    }

    private func wireReader() {
        assistant.onTab = { [weak self] _ in self?.updateMode() }
        reader.emptyView.model.browser.onRead = { [weak self] url in self?.open(url:url) }
        reader.emptyView.model.onEvidence = { [weak self] url,index,quote in
            self?.open(url:url,at:index) { [weak self] in
                guard let self, !quote.isEmpty,let page=self.pdfDocument?.page(at:index) else {return}
                let lines=page.selection(for:page.bounds(for:.cropBox))?.selectionsByLine() ?? []
                let clean:(String)->String = { $0.lowercased().filter{$0.isLetter || $0.isNumber} }
                let q=clean(quote)
                let hits=lines.filter { line in
                    let t=clean(line.string ?? "")
                    return t.count>7 && (q.contains(t) || t.contains(q) || q.count>16 && t.contains(String(q.prefix(16))))
                }
                if let first=hits.first {
                    self.reader.pdfView.go(to:first.bounds(for:page).insetBy(dx:0,dy:-65).intersection(page.bounds(for:.cropBox)),on:page)
                    self.illuminate(index,rects:hits.map{$0.bounds(for:page)},stroke:true)
                }
            }
        }
        reader.emptyView.model.review.read = { [weak self] url, page in self?.open(url:url, at:page) }
        reader.emptyView.onCommand = { [weak self] key in self?.performReading(key) }
        reader.emptyView.onRecord = { [weak self] record in
            guard let self, !self.review.busy else { return }
            self.showReview()
            self.review.result = record
            self.review.question = record.question
            self.review.selected = Set(record.sources.map(\.id)).intersection(self.review.papers.map(\.id))
        }
        assistant.onEdit = { [weak self] path, text in
            guard let self, var next = self.state, next.doc.path == path else { return }
            next.personalNotes = text
            self.state = next
            self.pendingNotes?.cancel()
            let work = DispatchWorkItem { [weak self] in self?.flushNotes() }
            self.pendingNotes = work
            DispatchQueue.main.asyncAfter(deadline:.now()+0.28,execute:work)
        }
        assistant.onAction = { [weak self] command in self?.performReading(command) }
        reader.onSelectionAction = { [weak self] action, text, page in
            self?.handleSelection(action: action, text: text, page: page)
        }
        reader.onRegionSelected = { [weak self] page, rect in
            self?.handleRegion(page: page, rect: rect)
        }
        reader.onPageChanged = { [weak self] index in
            self?.currentPage = index
            self?.assistant.currentPage = index
            self?.refreshParallel()
            self?.updateFooter()
        }
        assistant.onPassage = { [weak self] index,text in
            guard let self,let page=self.pdfDocument?.page(at:index) else {return}
            self.assistantDidJumpToPage(index)
            let needles=text.split(separator:"\n").map {String($0).trimmingCharacters(in:.whitespaces)}.filter{$0.count>=10}
            let lines=page.selection(for:page.bounds(for:.cropBox))?.selectionsByLine() ?? []
            let hits=lines.filter { line in
                let s=(line.string ?? "").trimmingCharacters(in:.whitespaces)
                return s.count>=10 && needles.contains {s.contains($0) || $0.contains(s)}
            }
            if let first=hits.first {
                self.reader.pdfView.go(to:first.bounds(for:page).insetBy(dx:0,dy:-65).intersection(page.bounds(for:.cropBox)),on:page)
                self.illuminate(index,rects:hits.prefix(5).map{$0.bounds(for:page)},stroke:true)
            }
        }
        reader.onVisual = { [weak self] page,point in
            guard let self,let doc=self.state?.doc,let caption=doc.caption(at:page),!caption.isEmpty else {return}
            DispatchQueue.global(qos:.userInitiated).async {
                let hits=PaperFigures.locate(doc.url,page:page,includeTables:true)
                guard let (id,hit)=hits.first(where:{$0.value.0.contains(point)}) else {return}
                DispatchQueue.main.async {
                    guard self.state?.doc.path == doc.path, self.reader.pdfView.visiblePages.contains(where:{self.pdfDocument?.index(for:$0)==page}) else {return}
                    self.assistant.parallel.inspect(doc,page:page,id:id,data:hit.1,translation:self.state?.translations[page] ?? "")
                }
            }
        }
        assistant.parallel.onInspectAsk = { [weak self] page,caption,labels,data in
            guard let self,let doc=self.state?.doc,doc.pages.indices.contains(page),!self.engine.isStreaming else {return}
            let jpeg = Prefs.shared.usesVision ? data.flatMap { NSBitmapImageRep(data:$0)?.representation(using:.jpeg,properties:[.compressionFactor:0.9]) }:nil
            self.attachedJPEG=nil
            self.reader.askDock.setAttachment(nil)
            self.reader.goTo(page:page)
            let label = "第 " + String(page+1) + " 页 · " + (jpeg == nil ? (labels.isEmpty ? "图表文字与本页原文":"图注与本机 OCR · 未附图"):"原图与本页原文")
            self.anchor=AskContext(kind:.region,page:page,quote:label,caption:caption,ocr:labels,imageJPEG:jpeg)
            self.selectMode(0)
            self.reader.askDock.focus(quote:label)
        }
        reader.onHighlightTapped = { [weak self] id in
            self?.handleHighlightTap(id)
        }
        reader.onDropFile = { [weak self] url in self?.openOrImport(url) }
        reader.onRequestOpen = { [weak self] in self?.pickFile() }
        reader.onRecentPicked = { [weak self] url in self?.open(url: url) }
        reader.onImportFolder = { [weak self] in self?.importFolderPanel() }
        reader.onImportZotero = { [weak self] in self?.importZotero() }
        reader.onRelocatePaper = { [weak self] url in self?.relocatePaper(url) }
        reader.askDock.onModelChanged = { [weak self] in self?.settingsDidChange() }
        reader.askDock.onSubmit = { [weak self] text in self?.assistantDidSubmit(text) }
        reader.askDock.onQuickAsk = { [weak self] question in self?.assistantDidTapQuickAsk(question) }
        reader.askDock.onStop = { [weak self] in self?.assistantDidStop() }
        reader.askDock.onClearQuote = { [weak self] in self?.anchor = nil }
        reader.askDock.onOpenSettings = { [weak self] in self?.onOpenSettings?() }
        reader.askDock.onAttach = { [weak self] in self?.attachFromComposer() }
        reader.askDock.onClearAttachment = { [weak self] in self?.attachedJPEG = nil }
        assistant.onPickPaper = { [weak self] url in self?.open(url: url) }
        assistant.onLounge = { [weak self] in self?.showLibrary() }
        reader.onNavigatorChanged = { [weak self] on in
            self?.navigatorOn = on
            self?.refreshNavigatorButton()
        }
        reader.onLibraryStatus = { [weak self] text, emptyLibrary in
            guard let self else { return }
            self.statusLabel.stringValue = text
            if self.state == nil {
                self.titleLabel.stringValue = "Foliara"
                self.titleLabel.toolTip = nil
                self.window?.title = "Foliara"
            }
        }
        reader.onTranslationLanguageChanged = { [weak self] language in
            Prefs.shared.translationLanguage = language
            self?.settingsDidChange()
        }
        reader.onRetranslate = { [weak self] in
            guard let self else { return }
            if self.translator.isRunning {
                self.translator.cancel()
                self.reader.updateTranslations(self.state?.translations ?? [:])
                self.reader.updateTranslationProgress(nil)
                self.fullPage = nil
                self.fullDraft = ""
                self.refreshParallel()
                self.statusLabel.stringValue = ""
            } else {
                let pages = self.state?.doc.pages.filter { !$0.text.isEmpty }.count ?? 0
                let complete = pages > 0 && self.state?.translations.count == pages
                self.startTranslation(force: complete || NSEvent.modifierFlags.contains(.option))
            }
        }
        reader.onTranslationVisibilityChanged = { [weak self] _ in
            self?.refreshParallel()
            Prefs.shared.sidebarVisible = self?.sidebarVisible ?? true
        }
    }

    // MARK: - Document lifecycle

    private func restoreLastDocument() {
        if let path = Prefs.shared.lastDocPath, FileManager.default.fileExists(atPath: path) {
            open(url: URL(fileURLWithPath: path))
        }
    }

    private var pendingNotes:DispatchWorkItem?
    func flushNotes() {
        reader.askDock.flushDraft()
        guard let pendingNotes else { return }
        pendingNotes.cancel()
        self.pendingNotes = nil
        if let state { Store.save(state) }
    }
    func quickFind(_ seed:String="") {
        guard let parent=window,parent.attachedSheet==nil,!isLoading else {return}
        flushNotes()
        let panel=NSPanel(contentRect:NSRect(x:0,y:0,width:680,height:min(504,parent.frame.height-92)),styleMask:[.titled,.fullSizeContentView],backing:.buffered,defer:false)
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent=true
        let session=FindSession()
        let view=QuickFind(session:session) { [weak self,weak panel] match,command in
            guard let self,let panel else {return}
            parent.endSheet(panel)
            if let match {
                let reveal = {
                    if match.tab == 4 {self.selectMode(2)}
                    else if let tab=match.tab {
                        self.selectMode(1)
                        self.assistant.book.tab = tab == 3 ? 1:tab == 2 ? 2:0
                        if tab == 3 {self.assistant.book.query = command.split(separator:" ").first.map(String.init) ?? ""}
                    } else {self.selectMode(-1)}
                }
                if self.state?.doc.path == match.path {
                    if let page=match.page {self.assistantDidJumpToPage(page)}
                    reveal()
                } else {self.open(url:URL(fileURLWithPath:match.path),at:match.page,after:reveal)}
            } else {
                DispatchQueue.main.async {
                    if command == "打开论文" {self.pickFile()}
                    if command == "查找文献" {self.discover()}
                    if command == "模型设置" {self.onOpenSettings?()}
                }
            }
        }
        panel.contentView=NSHostingView(rootView:view)
        panel.setContentSize(NSSize(width:680,height:min(504,parent.frame.height-92)))
        parent.beginSheet(panel) {_ in session.cancel()}
        session.query=seed
    }

    func open(url: URL, at requestedPage: Int? = nil,after:(()->Void)?=nil) {
        guard !isLoading else { return }
        flushNotes()
        isLoading = true
        statusLabel.stringValue = "正在解析…"
        let target = url.standardizedFileURL

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let cached = Store.load(for: target)
            let doc: PaperDoc?
            if let cached, FileManager.default.fileExists(atPath: cached.doc.path) {
                doc = cached.doc
            } else {
                doc = Library.load(url: target)
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.isLoading = false
                guard let doc else {
                    self.carryQuestion = nil
                    self.statusLabel.stringValue = "读不了这个文件"
                    let alert = NSAlert()
                    alert.messageText = "打不开这篇论文"
                    alert.informativeText = "可能是扫描版 PDF、加密文件，或者格式不受支持。"
                    alert.runModal()
                    return
                }
                let fromHome = self.state == nil
                if fromHome,let card=self.reader.emptyView.cardReference,let root=self.window?.contentView,card.window != nil,!card.isHiddenOrHasHiddenAncestor {
                    FolioMotion.liftLandscape(root,card.convert(card.bounds,to:root))
                }
                self.apply(doc: doc, cached: cached)
                if fromHome {
                    self.window?.contentView?.layoutSubtreeIfNeeded()
                    FolioMotion.entrance(self.reader)
                    FolioMotion.entrance(self.footer,footer:true)
                }
                if let requestedPage { self.assistantDidJumpToPage(requestedPage) }
                after?()
            }
        }
    }

    private func apply(doc: PaperDoc, cached: DocState?) {
        let local = state?.doc.path == doc.path ? state:nil
        flushNotes()
        stopParallel()
        translator.cancel()
        engine.cancel()
        if priorPanels != nil { toggleFocusMode() }
        let pageIndex = ShelfStore.lastPage(for: doc.path)
        state = nil
        anchor = nil
        reportEngine.cancel()
        reportRunning = false
        pdfDocument = PDFDocument(url: doc.url)
        reader.setTranslationVisible(false, animated:false)
        reader.show(document: pdfDocument, empty: false)
        setReadingChrome(visible: true)

        var newState = local ?? cached ?? DocState(doc: doc)
        newState.doc = doc
        selectTranslationCache(&newState)
        state = newState

        window?.title = doc.title
        titleLabel.stringValue = doc.title
        var subtitle = "\(doc.pageCount) 页 · \(doc.charCount) 字 · \(doc.language.label)"
        if doc.needsOCR { subtitle += " · 扫描版" }
        if doc.truncated { subtitle += " · 长文按相关段落回答" }
        titleLabel.toolTip = doc.title + "\n" + subtitle
        Prefs.shared.lastDocPath = doc.path
        ShelfStore.remember(newState)

        reader.askDock.changePaper(doc.path)
        assistant.setDocument(doc)
        assistant.setThreads(newState.threads)
        assistant.setHighlights(newState.highlights)
        assistant.setStudyNotes(newState.studyNotes)
        assistant.setPersonalNotes(newState.personalNotes)
        reader.applyHighlights(newState.highlights)
        reader.configureTranslations(doc: doc, translations: newState.translations, currentPage: 0)

        showSidebar(false, animated: false)
        reader.askDock.clearQuote()
        reader.askDock.setAttachment(nil)
        attachedJPEG = nil
        reader.askDock.setStreaming(false)
        reader.askDock.setConversationCount(newState.threads.count)
        reader.askDock.refreshModelChip()

        if let scale=newState.manualScale { reader.setZoom(scale) }
        if let page = pdfDocument?.page(at: min(pageIndex, max(0, doc.pageCount - 1))) {
            reader.pdfView.go(to: page)
        }
        currentPage = reader.currentPageIndex()
        assistant.currentPage = currentPage
        updateFooter()
        updateZoomLabel()

        reader.setTranslationVisible(false, animated: false)

        if doc.needsOCR {
            statusLabel.stringValue = "扫描版 PDF：没有文字层，可用框选提问"
        } else if !Prefs.shared.canRequest {
            statusLabel.stringValue = Prefs.shared.basic ? "基础模式 · ⌘K 本机搜索 · 系统翻译":"请按 ⌘, 配置模型密钥"
        } else {
            statusLabel.stringValue = ""
        }

        updateHeaderAvailability()
        refreshParallel()

        if let question = carryQuestion {
            carryQuestion = nil
            submit(question: question, page: 0, carried: true)
        }
    }

    // MARK: - Sidebar

    private func showSidebar(_ visible: Bool, animated: Bool = true) {
        if priorPanels != nil {
            let restore = priorPanels?.navigator ?? false
            priorPanels = nil
            reader.focusPage(false, navigator: restore)
        }
        if !visible && reader.isTranslationVisible { reader.setTranslationVisible(false,animated:false) }
        if animated && !visible && sidebarVisible && assistant.selectedTab == 2 {FolioMotion.fold(assistantHost,side:true)}
        sidebarVisible = visible
        assistantHost.isHidden = !visible
        updateMode()
        assistantWidth.constant = visible ? min(560, max(352, (window?.frame.width ?? 1200) * 0.38)) : 0
        window?.contentView?.layoutSubtreeIfNeeded()
        reader.refitIfNeeded()
    }

    @objc private func toggleSidebar() {
        showSidebar(!sidebarVisible)
    }

    private let pageTranslator = TranslationService()
    private var activePage: Int?
    private var partial = ""
    private var parallelError = ""
    private var fullFailed = false
    private var fullPage: Int?
    private var fullDraft = ""

    private func stopParallel() {
        pageTranslator.cancel()
        fullPage = nil
        fullDraft = ""
        activePage = nil
        partial = ""
        parallelError = ""
        fullFailed = false
    }

    @objc private func showParallel() {
        guard state != nil else { return }
        if reader.isShowingTranslation { reader.setTranslationVisible(false) }
        let entering = !sidebarVisible || assistant.selectedTab != 2
        let oldWidth=reader.bounds.width
        showSidebar(true)
        assistant.selectTab(2)
        if entering && oldWidth>reader.bounds.width && FolioMotion.active,let layer=reader.layer {
            FolioMotion.tween(layer,"position.x",layer.position.x+(oldWidth-reader.bounds.width)*0.45,layer.position.x,0.4)
        }
        if entering { FolioMotion.entrance(assistantHost,side:true) }
    }

    private func refreshParallel(preview: String? = nil) {
        guard let state else { return }
        let text = activePage == currentPage ? partial : state.translations[currentPage] ?? ""
        let draft = fullPage == currentPage ? fullDraft : text
        assistant.parallel.parallel(doc:state.doc, pages:state.translations, page: currentPage, text: preview ?? draft, active: activePage ?? fullPage,
                                    error: parallelError, fullFailed: fullFailed, full: translator.isRunning, toolbar: reader.isTranslationVisible)
    }

    private func performReading(_ command: String) {
        switch command {
        case "write": editNotes()
        case "export": exportNotes()
        case "parallel": showParallel()
        case "closePanel":
            if reader.isTranslationVisible { reader.setTranslationVisible(false) }
            showSidebar(false)
        case "favorites": showLiterature(.favorites)
        case "lounge": showSidebar(true); reader.askDock.focusComposer()
        case "refresh": refreshParallel()
        case "leaveParallel": if reader.isTranslationVisible { reader.setTranslationVisible(false) }
        case "localFind": quickFind()
        case "discover": discover()
        case "open": pickFile()
        case "review":
            if !review.busy && state == nil { review.result = nil; review.status = ""; review.selected = [] }
            showReview()
        case "settings": openSettings()
        case "level": assistantDidRequestReadingLevel()
        case "full":
            guard state?.doc.needsOCR == false else {
                parallelError = "本篇没有可提取的文字，请使用框选。"
                refreshParallel()
                return
            }
            reader.showTranslationStrip()
        case "stop":
            if translator.isRunning { reader.onRetranslate?() }
            else { stopParallel(); refreshParallel() }
        case "translate":
            guard let state, activePage == nil else { return }
            let page = currentPage
            guard !translator.isRunning else { parallelError = "全文翻译进行中，完成的页面会自动显示。"; refreshParallel(); return }
            guard !state.doc.text(at: page).isEmpty else { parallelError = "本页没有可提取的文字，请框选图片提问。"; refreshParallel(); return }
            guard Prefs.shared.canRequest || Prefs.shared.basic else { openSettings(); return }
            stopParallel()
            activePage = page
            refreshParallel()
            pageTranslator.onPageDelta = { [weak self] _, text in
                guard let self else { return }
                self.partial = text
                if self.currentPage == page { self.refreshParallel() }
            }
            pageTranslator.onPageDone = { [weak self] index, text in
                guard let self, var current = self.state, current.doc.path == state.doc.path,
                      current.translationTarget == state.translationTarget else { return }
                current.translations[index] = text
                self.state = current
                Store.save(current)
                self.reader.updateTranslations(current.translations)
                self.reader.renderTranslationPDF()
            }
            pageTranslator.onProgress = { [weak self] done, total in
                guard done == total else { return }
                self?.activePage = nil
                self?.refreshParallel()
            }
            pageTranslator.onError = { [weak self] message in
                self?.activePage = nil
                self?.parallelError = message
                self?.refreshParallel()
            }
            pageTranslator.start(doc: state.doc, existing: state.translations, force: true, only: page)
        case "verify","example","limits":
            guard let last = state?.threads.last, !engine.isStreaming else {return}
            reader.askDock.onlyPage = false
            let next = command == "verify" ? "请找出支撑上一条回答的原文，逐条引用并标注页码。" : command == "example" ? "请用具体例子解释上一条回答，区分论文事实和举例。" : "上一条回答中的结论有哪些适用条件和局限？"
            assistantDidTapQuickAsk("关于「" + String(last.question.prefix(54)) + "」：" + next)
        case "overview": reader.askDock.onlyPage = false; assistantDidTapQuickAsk("研究问题是什么？概括方法、关键发现和局限，逐项给出原文页码。")
        case "evidence": reader.askDock.onlyPage = false; assistantDidTapQuickAsk("找出支撑主要结论的实验、对照组和关键数据，附上页码，并指出证据不足之处。")
        case "here": reader.askDock.onlyPage = true; assistantDidTapQuickAsk("解释当前第 \(currentPage + 1) 页的关键概念、符号和论证，给出原文依据。")
        default: break
        }
    }

    @objc private func toggleCompare() {
        guard state?.doc.needsOCR == false else {
            statusLabel.stringValue = "本篇没有可提取的文字，请使用框选。"
            return
        }
        if reader.isShowingTranslation || reader.isTranslationVisible {
            reader.setTranslationVisible(false)
        } else if reader.hasTranslationDocument, let state, state.translations.count == state.doc.pages.filter({ !$0.text.isEmpty }).count {
            reader.showTranslationStrip()
            reader.requestTranslationDisplay()
        } else {
            showParallel()
            reader.showTranslationStrip()
        }
        reader.refitIfNeeded()
    }

    private func updateHeaderAvailability() {
        let hasDoc = state != nil
        for control in [regionButton, navigatorButton] { control.isHidden = !hasDoc }
        regionButton.isEnabled = hasDoc
        navigatorButton.isEnabled = hasDoc
        regionButton.alphaValue = regionButton.isEnabled ? 1 : 0.45
        navigatorButton.alphaValue = hasDoc ? 1 : 0.45
        refreshNavigatorButton()
    }

    private func refreshNavigatorButton() {
        navigatorButton.contentTintColor = (navigatorOn && state != nil) ? Theme.accent : .secondaryLabelColor
    }

    @objc private func toggleNavigator() { reader.toggleNavigator() }

    // MARK: - Actions

    @objc func pickFile() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.pdf]
        panel.message = "选择一篇论文 PDF"
        if panel.runModal() == .OK, let url = panel.url {
            open(url: url)
        }
    }

    func currentPaperPath() -> String? { state?.doc.path }

    @objc func showLibrary() {
        if state != nil { FolioMotion.fold(reader,side:false) }
        flushNotes()
        if let current = state {
            Store.save(current)
        }
        stopParallel()
        translator.cancel()
        engine.cancel()
        reportEngine.cancel()
        reportRunning = false
        state = nil
        pdfDocument = nil
        reader.setTranslationVisible(false, animated: false)
        reader.show(document: nil, empty: true)
        setReadingChrome(visible: false)
        presentLounge()
        showSidebar(false, animated: false)
        updateHeaderAvailability()
    }

    func openOrImport(_ url: URL) {
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
            importFolder(url)
        } else {
            open(url: url)
        }
    }

    @objc func importFolderPanel() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "导入"
        panel.message = "选择存放论文 PDF 的文件夹，文件仍留在原处"
        if panel.runModal() == .OK, let url = panel.url { importFolder(url) }
    }

    private var reviewWindow: NSWindow?
    private var review:ReviewModel { reader.emptyView.model.review }
    @objc func showReview() {
        review.papers = ShelfStore.loadMerged().papers
        if state == nil {
            showSidebar(false)
            reviewWindow?.orderOut(nil)
            reader.emptyView.model.detail = .review
            return
        }
        if reviewWindow == nil {
            let panel = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1020, height: 680),
                                 styleMask: [.titled,.closable,.resizable,.miniaturizable], backing: .buffered, defer: false)
            panel.title = "多篇研读"
            panel.isReleasedWhenClosed = false
            panel.contentView = NSHostingView(rootView:ReviewView(model:review).padding(18).background(StudySky()))
            panel.center()
            reviewWindow = panel
            review.read = { [weak self] url, page in
                self?.window?.makeKeyAndOrderFront(nil)
                self?.open(url: url, at: page)
            }
        }
        reviewWindow?.makeKeyAndOrderFront(nil)
    }

    @objc func discover() { showLiterature(.online) }
    @objc func importZotero() { showLiterature(.zotero) }

    private func showLiterature(_ tab: LiteratureBrowser.Tab) {
        if state == nil {
            showSidebar(false)
            literatureWindow?.window?.orderOut(nil)
            reader.emptyView.model.detail = .literature
            reader.emptyView.model.browser.select(tab)
            return
        }
        if literatureWindow == nil {
            literatureWindow = LiteratureWindow(browser:reader.emptyView.model.browser) { [weak self] url in
                self?.window?.makeKeyAndOrderFront(nil)
                self?.open(url: url)
            }
        }
        guard let panel = literatureWindow else { return }
        panel.browser.select(tab)
        panel.showWindow(nil)
    }

    @objc func importZoteroAttachments() {
        let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Zotero/storage")
        guard FileManager.default.fileExists(atPath: url.path) else {
            statusLabel.stringValue = "没有找到 ~/Zotero/storage"
            return
        }
        importFolder(url)
    }

    func importFolder(_ url: URL) {
        let result = ShelfStore.importFolder(url)
        reader.reloadLibrary()
        if result.added == 0 && result.skipped == 0 {
            statusLabel.stringValue = "这个文件夹里没有 PDF"
        } else if result.added == 0 {
            statusLabel.stringValue = "没有新论文 · \(result.skipped) 篇已经在书房"
        } else {
            statusLabel.stringValue = "已放入书房 · 新增 \(result.added) 篇" + (result.skipped > 0 ? " · \(result.skipped) 篇已在" : "")
        }
        if state == nil {
            reader.emptyView.model.go(.library)
            reader.emptyView.model.filter = .all
            reader.emptyView.model.notice = statusLabel.stringValue
        }
    }

    func relocatePaper(_ url: URL) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.pdf]
        panel.canChooseDirectories = false
        panel.message = "找到这篇论文现在的位置。笔记会跟着走。"
        panel.prompt = "定位"
        guard panel.runModal() == .OK, let picked = panel.url else { return }
        ShelfStore.relocate(from: url, to: picked)
        reader.reloadLibrary()
        statusLabel.stringValue = "已改到新的位置"
    }

    func promptNewShelf(assignCurrent: Bool) {
        guard let name = promptShelfText(title: "新建书架", confirm: "创建") else { return }
        guard let collection = ShelfStore.createCollection(named: name) else {
            statusLabel.stringValue = "已经有同名书架"
            return
        }
        if assignCurrent, let path = state?.doc.path {
            ShelfStore.toggle(path: path, collection: collection.id)
            statusLabel.stringValue = "已放入「\(collection.name)」"
        }
        reader.reloadLibrary()
    }

    func toggleShelf(path: String, collection: UUID) {
        ShelfStore.toggle(path: path, collection: collection)
        reader.reloadLibrary()
    }

    @objc private func toggleRegion() {
        let on = !reader.isRegionMode
        reader.setRegionMode(on)
        regionButton.layer?.backgroundColor = on
            ? NSColor.systemOrange.withAlphaComponent(0.18).cgColor
            : Folio.page.cgColor
        regionButton.contentTintColor = on ? .systemOrange : .secondaryLabelColor
        if on {
            statusLabel.stringValue = "在论文上拖出一个框，松手即可提问"
        } else {
            statusLabel.stringValue = ""
        }
    }

    @objc private func prevPage() { reader.previousPage(); updateFooter() }
    @objc private func nextPage() { reader.nextPage(); updateFooter() }
    private func rememberZoom(_ scale:Double?) {
        if !reader.isShowingTranslation, var current=state {
            current.manualScale=scale;state=current;Store.save(current)
        }
        updateZoomLabel()
    }
    @objc private func zoomIn() { reader.zoom(by: 0.15); rememberZoom(reader.pdfView.scaleFactor) }
    @objc private func zoomOut() { reader.zoom(by: -0.15); rememberZoom(reader.pdfView.scaleFactor) }
    @objc private func fitWidth() { reader.expandToWidth(); rememberZoom(nil) }
    @objc private func openSettings() { onOpenSettings?() }

    private func updateFooter() {
        guard let doc = state?.doc else {
            modes.total = 0
            return
        }
        modes.page = currentPage+1; modes.total = doc.pageCount
        Prefs.shared.lastPage = currentPage
        ShelfStore.notePage(path: doc.path, page: currentPage)
    }

    private func updateZoomLabel() {
        modes.zoom = "\(Int((reader.pdfView.scaleFactor * 100).rounded()))%"
    }

    // MARK: - Selection & region

    private func handleSelection(action: SelectionAction, text: String, page: Int) {
        let rects = currentSelectionRects(page: page)
        switch action {
        case .highlight:
            if reader.isShowingTranslation { statusLabel.stringValue = "已保存译文摘录至笔记" }
            addHighlight(page: page, rects: rects, quote: text, threadID: nil, color: .yellow, style: .text)
        case .ask:
            let id = addHighlight(page: page, rects: rects, quote: text, threadID: nil, color: .yellow, style: .text)
            anchor = AskContext(kind: .selection, page: page, quote: text, rects: rects, highlightID: id)
            showSidebar(true)
            assistant.selectTab(0)
            reader.askDock.focus(quote: text)
        case .explain:
            let id = addHighlight(page: page, rects: rects, quote: text, threadID: nil, color: .yellow, style: .text)
            anchor = AskContext(kind: .selection, page: page, quote: text, rects: rects, highlightID: id)
            submit(question: "解释这段话：它在论文里起什么作用，具体在说什么？", page: page)
        case .translate:
            if Prefs.shared.basic {
                systemSelection?.removeFromSuperview()
                systemSelection=SystemTranslator.start(text){[weak self] result in
                    self?.systemSelection=nil
                    let alert=NSAlert()
                    alert.messageText="系统翻译"
                    switch result {
                    case .success(let translation):alert.informativeText=translation
                    case .failure(let error):alert.informativeText=error.localizedDescription
                    }
                    if let w=self?.window {alert.beginSheetModal(for:w)}
                }
                return
            }
            let id = addHighlight(page: page, rects: rects, quote: text, threadID: nil, color: .green, style: .text)
            anchor = AskContext(kind: .selection, page: page, quote: text, rects: rects, highlightID: id)
            submit(question: "译为" + Prefs.shared.translationLanguage + "，保留公式。若只选中了术语，请解释它在本文中的含义。", page: page)
        }
    }

    private func currentSelectionRects(page: Int) -> [CGRect] {
        guard !reader.isShowingTranslation, let selection = reader.pdfView.currentSelection,
              let pdfPage = pdfDocument?.page(at: page) else { return [] }
        let lines = selection.selectionsByLine()
        if lines.isEmpty {
            let bounds = selection.bounds(for: pdfPage)
            return bounds.isEmpty ? [] : [bounds]
        }
        return lines.map { $0.bounds(for: pdfPage) }.filter { !$0.isEmpty }
    }

    private func handleRegion(page: PDFPage, rect: CGRect) {
        let pageIndex = reader.currentPageIndex()
        regionButton.layer?.backgroundColor = Folio.page.cgColor
        regionButton.contentTintColor = .secondaryLabelColor
        statusLabel.stringValue = "正在识别框选内容…"

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let image = RegionCapture.crop(page: page, rectInPage: rect)
            let jpeg = image.flatMap { RegionCapture.jpegData(from: $0) }
            let ocr = image.map { RegionCapture.ocrText(in: $0) } ?? ""
            let caption = RegionCapture.caption(page: page, near: rect)
            DispatchQueue.main.async {
                self.statusLabel.stringValue = ""
                guard let jpeg else {
                    self.statusLabel.stringValue = "这块区域太小了，重新框一次"
                    return
                }
                let highlightID = self.addHighlight(page: pageIndex, rects: [rect],
                                                    quote: "[框选 p.\(pageIndex + 1)]", threadID: nil,
                                                    color: .blue, style: .region)
                self.anchor = AskContext(kind: .region, page: pageIndex, quote: "[框选 p.\(pageIndex + 1)]",
                                         caption: caption, ocr: ocr,
                                         imageJPEG: Prefs.shared.usesVision ? jpeg : nil, rects: [rect],
                                         highlightID: highlightID)
                self.showSidebar(true)
                self.assistant.selectTab(0)
                self.reader.askDock.focus(quote: Prefs.shared.usesVision ? "已附上框选图片":"仅使用框选文字和图注")
                self.submit(question: "解释我框选的这部分（可能是图、表或公式）：它在展示什么，关键信息是什么？", page: pageIndex)
            }
        }
    }

    // MARK: - Asking

    private func presentLounge() {
        lounge = LoungeStore.load()
        reader.askDock.changePaper("")
        assistant.setDocument(nil)
        assistant.setThreads(lounge.threads)
        reader.askDock.setStreaming(false)
        reader.askDock.clearQuote()
        reader.askDock.setAttachment(nil)
        reader.askDock.refreshModelChip()
        attachedJPEG = nil
        anchor = nil
    }

    private func attachFromComposer() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.image, .pdf]
        panel.message = "图片会附在下一条消息上。选 PDF 则会打开那篇论文。"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if url.pathExtension.lowercased() == "pdf" {
            open(url: url)
            return
        }
        guard let image = NSImage(contentsOf: url), let jpeg = RegionCapture.jpegData(from: image) else {
            statusLabel.stringValue = "这张图片读不了"
            return
        }
        attachedJPEG = jpeg
        reader.askDock.setAttachment(url.deletingPathExtension().lastPathComponent)
        showSidebar(true)
        assistant.selectTab(0)
        reader.askDock.focusComposer()
    }

    private func submit(question: String, page: Int?, carried: Bool = false) {
        if !carried, let paper = ShelfStore.paperToOpen(question, in: ShelfStore.read().papers) {
            if state?.doc.path == paper.path {
                submit(question: question, page: page, carried: true)
            } else {
                carryQuestion = question
                statusLabel.stringValue = "正在打开 " + paper.title
                open(url: URL(fileURLWithPath: paper.path))
            }
            return
        }
        let loungeMode = state == nil
        let boundPath = state?.doc.path
        showSidebar(true)
        assistant.selectTab(0)
        guard Prefs.shared.canRequest else {
            reader.askDock.restoreDraft(question)
            assistant.failAnswer("请在设置中填写当前服务的 Key，或选择本机 LM Studio。")
            onOpenSettings?()
            return
        }

        guard !engine.isStreaming else {
            statusLabel.stringValue = "当前任务尚未完成，请稍后重试"
            reader.askDock.restoreDraft(question)
            return
        }
        var context = anchor ?? AskContext(kind: .general, page: loungeMode ? nil : page)
        if let jpeg = attachedJPEG {
            context.imageJPEG = jpeg
            if context.quote == nil { context.quote = "附件图片" }
        }
        let doc = state?.doc ?? ChatEngine.loungeDocument()
        if !Prefs.shared.usesVision && context.kind == .region {context.imageJPEG=nil}
        context.evidenceMode=loungeMode ? 0:reader.askDock.evidenceMode
        context.onlyPage = !loungeMode && reader.askDock.onlyPage
        let history = context.onlyPage ? [] : (loungeMode ? lounge.threads : (state?.threads ?? []))
        let level = state?.readingLevel ?? .intermediate
        let memory = context.onlyPage ? nil : (loungeMode ? lounge.conversationMemory : state?.conversationMemory)

        var modelQuestion = question
        if carried {
            modelQuestion = "【应用已经打开左侧这篇论文。先用一句话确认已经打开，再回答用户。不要说无法打开本地文件。】\n" + question
        }
        assistant.beginAnswer(page: loungeMode ? nil : page, question: question)
        reader.askDock.setStreaming(true)
        statusLabel.stringValue = ConversationContext.recentStart(history) > (memory?.coveredCount ?? 0) ? "正在整理早期交流，随后回答…" : "回答中…"

        engine.ask(doc: doc, history: history, level: level,
                   detail: Prefs.shared.answerDetail,
                   memory: memory, onMemory: { [weak self] memory in
            guard let self else { return }
            if loungeMode {
                guard self.state == nil else { return }
                self.lounge.conversationMemory = memory
                LoungeStore.save(self.lounge)
            } else if var current = self.state, current.doc.path == boundPath {
                current.conversationMemory = memory
                self.state = current
                Store.save(current)
            }
        }, question: modelQuestion, context: context) { [weak self] delta in
            self?.assistant.appendAnswer(delta)
        } onFinish: { [weak self] result in
            guard let self else { return }
            let stillHere = loungeMode ? self.state == nil : self.state?.doc.path == boundPath
            self.statusLabel.stringValue = ""
            self.reader.askDock.setStreaming(false)
            guard stillHere else { return }
            switch result {
            case let .success(answer):
                self.reader.askDock.clearQuote()
                self.reader.askDock.setAttachment(nil)
                self.attachedJPEG = nil
                self.anchor = nil
                let parsed = ShelfStore.consumeOpens(answer)
                let shown = parsed.text.isEmpty ? "已经按你的要求处理。" : parsed.text
                self.assistant.finishAnswer(markdown: shown)
                if loungeMode {
                    self.recordLounge(question: question, answer: shown, context: context)
                } else {
                    self.recordThread(question: question, answer: shown, context: context)
                }
                if let query = parsed.queries.first,
                   let paper = ShelfStore.best(query, in: ShelfStore.loadMerged().papers),
                   paper.path != self.state?.doc.path {
                    self.open(url: URL(fileURLWithPath: paper.path))
                }
            case let .failure(error):
                let message = (error as? LLMError)?.localizedDescription ?? error.localizedDescription
                self.reader.askDock.restoreDraft(question)
                self.assistant.failAnswer(message)
            }
        }
    }

    private func recordLounge(question: String, answer: String, context: AskContext) {
        var thread = AskThread(kind: context.kind, page: -1, quote: context.quote, question: question, answer: answer)
        if let image = context.imageJPEG,
           let name = Store.saveImage(image, for: URL(fileURLWithPath: ChatEngine.loungePath), suffix: "jpg") {
            thread.imageFile = name
        }
        lounge.threads.append(thread)
        LoungeStore.save(lounge)
        assistant.setThreads(lounge.threads)
    }

    private func recordThread(question: String, answer: String, context: AskContext) {
        guard var state else { return }
        var thread = AskThread(kind: context.kind,
                               page: context.page ?? currentPage,
                               quote: context.quote,
                               question: question,
                               answer: answer)
        let cited=Evidence.citationPages(answer)
        thread.sentPassages=[:]
        for page in cited {
            if let parts=engine.excerpts[page] {
                thread.sentPassages?[page]=engine.checkedQuotes[page] ?? Evidence.excerpt(parts,query:question+" "+String(answer.prefix(650)))
            }
        }
        if let image = context.imageJPEG, let name = Store.saveImage(image, for: state.doc.url, suffix: "jpg") {
            thread.imageFile = name
        }
        if let highlightID = context.highlightID {
            thread.highlightID = highlightID
            if let index = state.highlights.firstIndex(where: { $0.id == highlightID }) {
                state.highlights[index].threadID = thread.id
            }
        }
        state.threads.append(thread)
        Store.save(state)
        self.state = state
        assistant.setThreads(state.threads)
        reader.askDock.setConversationCount(state.threads.count)
        assistant.setHighlights(state.highlights)
        reader.applyHighlights(state.highlights)
    }

    @discardableResult
    private func addHighlight(page: Int, rects: [CGRect], quote: String, threadID: UUID?,
                              color: HighlightColor = .yellow, style: HighlightStyle = .text) -> UUID? {
        guard var state, !rects.isEmpty || reader.isShowingTranslation else { return nil }
        let highlight = PaperHighlight(page: page, rects: reader.isShowingTranslation ? [] : rects, color: color, style: style, quote: quote, threadID: threadID)
        state.highlights.append(highlight)
        self.state = state
        Store.save(state)
        assistant.setHighlights(state.highlights)
        reader.applyHighlights(state.highlights)
        illuminate(page,rects:rects,stroke:true)
        return highlight.id
    }

    private func illuminate(_ index:Int,rects:[CGRect],stroke:Bool) {
        guard FolioMotion.active else {return}
        DispatchQueue.main.asyncAfter(deadline:.now()+(stroke ? 0.01:0.14)) { [weak self] in
            guard let pdf=self?.reader.pdfView,let page=pdf.document?.page(at:index) else {return}
            let shapes = rects.isEmpty ? [page.bounds(for:.cropBox)]:rects
            for rect in shapes.prefix(50) {
                let box = pdf.convert(rect,from:page).intersection(pdf.bounds)
                if !box.isNull { FolioMotion.illuminate(pdf,box,stroke:stroke) }
            }
        }
    }

    private func handleHighlightTap(_ id: UUID) {
        guard let state, let highlight = state.highlights.first(where: { $0.id == id }) else { return }
        reader.goTo(page: highlight.page)
        illuminate(highlight.page,rects:highlight.rects,stroke:false)
        showSidebar(true)
        assistant.selectTab(1)
        statusLabel.stringValue = "p.\(highlight.page + 1) 的标注"
    }

    // MARK: - Translation

    private func selectTranslationCache(_ value: inout DocState) {
        let key = Prefs.shared.translationCacheKey
        guard value.translationTarget != key else { return }
        var caches = value.translationCaches ?? [:]
        if !value.translations.isEmpty { caches[value.translationTarget.isEmpty ? "legacy-simplified-chinese" : value.translationTarget] = value.translations }
        value.translations = caches[key] ?? [:]
        value.translationCaches = caches
        value.translationTarget = key
    }

    private func startTranslation(force: Bool) {
        guard let state, !state.doc.needsOCR else { return }
        stopParallel()
        showParallel()
        refreshParallel()
        guard Prefs.shared.canRequest || Prefs.shared.basic else {
            parallelError = "请先在设置中填写 API Key"
            refreshParallel()
            reader.showTranslationError(parallelError)
            return
        }
        translator.cancel()
        translator.onPageDelta = { [weak self] page, text in
            guard let self else { return }
            self.fullPage = page
            self.fullDraft = text
            if self.currentPage == page { self.refreshParallel(preview: text) }
        }
        translator.onPageDone = { [weak self] page, text in
            guard let self, var current = self.state else { return }
            self.fullPage = nil
            self.fullDraft = ""
            current.translations[page] = text
            self.state = current
            Store.save(current)
            self.reader.updateTranslations(current.translations)
            self.refreshParallel()
        }
        translator.onProgress = { [weak self] done, total in
            guard let self else { return }
            self.reader.updateTranslations(self.state?.translations ?? [:])
            let completed = self.state?.translations.count ?? done
            let all = self.state?.doc.pages.filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count ?? total
            self.reader.updateTranslationProgress(force ? (done,total) : (completed, all))
            if done == total && self.reader.isTranslationVisible && self.assistant.parallel.isHidden { self.reader.requestTranslationDisplay() }
            self.statusLabel.stringValue = ""
            self.refreshParallel()
        }
        translator.onError = { [weak self] message in
            self?.fullPage = nil
            self?.fullDraft = ""
            self?.parallelError = message
            self?.fullFailed = true
            self?.reader.showTranslationStrip()
            self?.showParallel()
            self?.refreshParallel()
            self?.statusLabel.stringValue = ""
            self?.reader.showTranslationError(message)
        }
        translator.start(doc: state.doc, existing: state.translations, force: force)
    }

    // MARK: - Study notes

    private func editNotes() {
        guard state != nil else { return }
        selectMode(1)
        assistant.book.editing = true; assistant.book.tab = 0
    }

    private func exportNotes() {
        flushNotes()
        guard let state, let window else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = state.doc.url.deletingPathExtension().lastPathComponent + " · 笔记.md"
        panel.beginSheetModal(for: window) { result in
            guard result == .OK, let url = panel.url else { return }
            var parts = ["# " + state.doc.title]
            if let text = state.personalNotes, !text.isEmpty { parts += ["## 我的笔记", text] }
            if let text = state.studyNotes, !text.isEmpty { parts += ["## 学习笔记", text] }
            if !state.highlights.isEmpty { parts.append("## 标注") }
            for mark in state.highlights { parts.append("- [p.\(mark.page + 1)] " + mark.quote) }
            for turn in state.threads { parts += ["## [p.\(turn.page + 1)] " + turn.question, turn.answer] }
            do { try parts.joined(separator: "\n\n").write(to: url, atomically: true, encoding: .utf8) }
            catch { NSAlert(error: error).runModal() }
        }
    }

    private func generateStudyNotes() {
        guard let state else { return }
        guard Prefs.shared.canRequest else {
            statusLabel.stringValue = "先填 API Key 才能生成笔记"
            return
        }
        guard !engine.isStreaming else { return }
        studyBuffer = ""
        assistant.setStudyGenerating(true)
        statusLabel.stringValue = "正在整理学习笔记…"

        engine.studyNotes(doc: state.doc, threads: state.threads, level: state.readingLevel ?? .beginner, highlights: state.highlights) { [weak self] delta in
            guard let self else { return }
            self.studyBuffer += delta
            self.assistant.setStudyDraft(self.studyBuffer)
        } onFinish: { [weak self] result in
            guard let self else { return }
            self.statusLabel.stringValue = ""
            switch result {
            case let .success(text):
                if var current = self.state {
                    current.studyNotes = text
                    self.state = current
                    Store.save(current)
                }
                self.assistant.setStudyNotes(text)
            case let .failure(error):
                self.assistant.setStudyGenerating(false)
                let message = (error as? LLMError)?.localizedDescription ?? error.localizedDescription
                self.assistant.setStudyNotes(self.state?.studyNotes)
                self.statusLabel.stringValue = "生成失败：" + message
            }
        }
    }

    func assistantDidRequestReadingLevel() {
        guard let current = state, let window, window.attachedSheet == nil else { return }
        let path = current.doc.path
        let picker = ReadingLevelWindow(title: current.doc.title, selected: current.readingLevel)
        levelPicker = picker
        picker.onCancel = { [weak self,weak window] in
            if let sheet = self?.levelPicker?.window { window?.endSheet(sheet) }
            self?.levelPicker = nil
        }
        picker.onSelect = { [weak self] level in
            guard let self, var value = self.state, value.doc.path == path else { return }
            value.readingLevel = level
            self.state = value
            Store.save(value)
            self.statusLabel.stringValue = "解释深度：" + level.title
            if let sheet = self.levelPicker?.window { window.endSheet(sheet) }
            self.levelPicker = nil
            self.showSidebar(true)

        }
        window.beginSheet(picker.window!)
    }

    func assistantDidRequestReport() {
        guard let snapshot = state, !reportRunning else { return }
        guard !snapshot.threads.isEmpty else {
            statusLabel.stringValue = "先与 AI 交流，再生成学习报告"
            return
        }
        guard !assistant.isAnswering else { statusLabel.stringValue = "请等当前回答完成后生成报告"; return }
        let panel = NSSavePanel()
        panel.title = "导出 LaTeX 学习报告"
        panel.nameFieldStringValue = "学习报告.tex"
        panel.allowedContentTypes = [UTType(filenameExtension: "tex") ?? .plainText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        reportRunning = true
        statusLabel.stringValue = "正在总结交流并排版学习报告…"
        reportEngine.studyNotes(doc: snapshot.doc, threads: snapshot.threads,
                                level: snapshot.readingLevel ?? .beginner, report: true,
                                highlights: snapshot.highlights, onDelta: { _ in }) { [weak self] result in
            guard let self else { return }
            switch result {
            case .failure(let error):
                self.reportRunning = false
                self.statusLabel.stringValue = "报告生成失败：" + error.localizedDescription
            case .success(let summary):
                DispatchQueue.global(qos: .userInitiated).async {
                    let result = LearningReport.export(state: snapshot, summary: summary, to: url)
                    DispatchQueue.main.async {
                        self.reportRunning = false
                        let alert = NSAlert()
                        alert.messageText = result.message.hasPrefix("导出失败") ? "报告导出失败" : (result.pdf == nil ? "LaTeX 源码已导出" : "学习报告已生成")
                        alert.informativeText = result.message
                        alert.runModal()
                        if FileManager.default.fileExists(atPath: url.path) { NSWorkspace.shared.activateFileViewerSelecting([result.pdf ?? url]) }
                        self.statusLabel.stringValue = ""
                    }
                }
            }
        }
    }

    // MARK: - AssistantPaneDelegate

    func assistantDidSubmit(_ text: String) {
        let page = reader.currentPageIndex()
        currentPage = page
        submit(question: text, page: page)
    }

    func assistantDidTapQuickAsk(_ question: String) {
        let page = reader.currentPageIndex()
        anchor = AskContext(kind: .general, page: page)
        submit(question: question, page: page)
    }

    func assistantDidStop() {
        engine.cancel()
        reader.askDock.setStreaming(false)
        assistant.stopAnswer()
        statusLabel.stringValue = "已停止"
        anchor = nil
        reader.askDock.clearQuote()
    }

    func assistantDidRequestSettings() { onOpenSettings?() }

    func assistantDidClearQuote() { anchor = nil }

    func assistantDidRequestStudyNotes() { generateStudyNotes() }

    func assistantDidDeleteHighlight(_ id: UUID) {
        guard var state else { return }
        state.highlights.removeAll { $0.id == id }
        self.state = state
        Store.save(state)
        assistant.setHighlights(state.highlights)
        reader.applyHighlights(state.highlights)
    }

    func assistantDidOpenHighlight(_ id: UUID) { handleHighlightTap(id) }

    func assistantDidJumpToPage(_ page: Int) {
        guard let doc = state?.doc, doc.pages.indices.contains(page) else { statusLabel.stringValue = "引用页码超出原文范围"; return }
        if reader.isShowingTranslation { reader.setTranslationVisible(false) }
        reader.goTo(page: page)
        illuminate(page,rects:[],stroke:false)
        currentPage = page
        updateFooter()
    }

    // MARK: - Automation & menu hooks

    func debugAsk(_ question: String) {
        let page = reader.currentPageIndex()
        currentPage = page
        anchor = AskContext(kind: .general, page: page)
        submit(question: question, page: page)
    }

    func debugSelection(_ text: String, page: Int) {
        handleSelection(action: .explain, text: text, page: page)
    }

    func debugRegion(page: Int, rect: CGRect) {
        guard let pdfPage = pdfDocument?.page(at: page) else { return }
        handleRegion(page: pdfPage, rect: rect)
    }


    func debugSelectTab(_ index: Int) { selectMode(index) }
    #if STUDIO_TEST
    func previewRoute(_ key:String) {
        switch key {
        case "raw44","ask44":
            guard let doc=state?.doc else {return}
            let page=key == "raw44" ? 4:3
            reader.goTo(page:page)
            DispatchQueue.main.asyncAfter(deadline:.now()+0.6) {
                guard let hit=PaperFigures.locate(doc.url,page:page,includeTables:true).values.first else {return}
                self.reader.onVisual?(page,CGPoint(x:hit.0.midX,y:hit.0.midY))
                if key == "ask44" {
                    DispatchQueue.main.asyncAfter(deadline:.now()+1.4) {
                        (self.assistant.parallel.openPanel?.contentView as? RichTranscript)?.previewOpen(".visualTools .solid")
                    }
                }
            }
        case "draft44":
            guard Store.root.path.hasPrefix("/tmp/"),let current=state else {return}
            reader.askDock.restoreDraft("草稿恢复测试")
            zoomIn()
            let scale=reader.pdfView.scaleFactor
            showLibrary()
            apply(doc:current.doc,cached:Store.load(for:current.doc.url))
            selectMode(0)
            assert(state?.manualScale==scale)
        case "open44":
            if let first=reader.emptyView.model.index.papers.first { reader.emptyView.model.open(first) }
        case "quick44": quickFind("CLCD")
        case "gallery45","spin45":
            let home=reader.emptyView.model
            home.spatial=true;home.go(.library)
            if key=="spin45" {DispatchQueue.main.asyncAfter(deadline:.now()+1.25){home.volumeID=home.index.papers.last?.id ?? ""}}
        case "fig645","fig545":
            reader.goTo(page:8);currentPage=8;selectMode(2)
            DispatchQueue.main.asyncAfter(deadline:.now()+1.3) {
                self.assistant.parallel.previewOpen(key=="fig645" ? ".figure:last-of-type":".figure")
            }
        case "sources45":
            selectMode(0)
            DispatchQueue.main.asyncAfter(deadline:.now()+1.3){self.assistant.previewSources()}
        case "answer45": selectMode(0)
        case "covers44": reader.emptyView.model.spatial=false; reader.emptyView.model.go(.library);reader.emptyView.model.grid=true
        case "return44": showLibrary()
        case "library": reader.emptyView.model.go(.library)
        case "search": reader.emptyView.model.search("study")
        case "research": reader.emptyView.model.go(.research)
        case "studio0","studio1","studio2","studio3","studio4","cell46","jump46":
            let home=reader.emptyView.model
            home.go(.research)
            DispatchQueue.main.asyncAfter(deadline:.now()+1.35){
                let page=key.hasSuffix("46") ? "2":String(key.suffix(1))
                home.studio.web.evaluateJavaScript("p=projects[0];move("+page+");null")
                if key.hasSuffix("46") {
                    home.studio.web.evaluateJavaScript("document.querySelector('td button').click();null")
                    if key=="jump46" {
                        DispatchQueue.main.asyncAfter(deadline:.now()+0.4) { home.studio.web.evaluateJavaScript("document.querySelector('dialog .primary').click();null") }
                    }
                }
            }
        case "long43": reader.askDock.restoreDraft("为什么作者选择这几种分类？请结合图表说明它们在不同年份的精度变化，尤其是水体和湿地。")
        case "scope43": reader.askDock.showScope()
        case "model43": reader.askDock.showModels()
        case "form42":
            let home = reader.emptyView.model
            home.go(.library)
            DispatchQueue.main.asyncAfter(deadline:.now()+0.25) {home.edit()}
        case "shelf42":
            let home = reader.emptyView.model
            home.go(.library)
            guard Store.root.path == "/tmp/n42",let p = home.index.papers.first else {return}
            let shelf = home.index.collections.first ?? ShelfStore.createCollection(named:"土壤保持")!
            home.file(p,in:shelf,included:true)
            home.reload()
            assert(ShelfStore.query(home.index.papers,text:"",filter:.collection(shelf.id)).contains(where:{$0.id == p.id}))
            Debug.log("PASS shelf42")
        case "clips42": selectMode(1); assistant.book.tab = 1
        case "table42","figure42":
            selectMode(2)
            DispatchQueue.main.asyncAfter(deadline:.now()+1.4) { self.assistant.parallel.previewOpen(key == "table42" ? ".wide":".figure") }
        case "notebook41":
            guard let current = state, Store.root.path.hasPrefix("/tmp/") else { return }
            let original = current.personalNotes ?? ""
            assistant.book.append("本机保存测试")
            flushNotes()
            assert(Store.load(for:current.doc.url)?.personalNotes?.hasSuffix("本机保存测试") == true)
            showLibrary()
            apply(doc:current.doc,cached:Store.load(for:current.doc.url))
            assert(assistant.book.text.hasSuffix("本机保存测试"))
            assistant.book.update(original)
            selectMode(1)
            Debug.log("PASS notebook restore")
        case "bottom41":
            selectMode(2)
            DispatchQueue.main.asyncAfter(deadline:.now()+1) { self.assistant.parallel.previewEnd() }
        case "depth41": assistantDidRequestReadingLevel()
        case "night41":
            window?.appearance = NSAppearance(named:.darkAqua)
            window?.setContentSize(NSSize(width:900,height:600))
        case "find41":
            discover()
            let browser = reader.emptyView.model.browser
            browser.query = "attention is all you need"
            browser.search()
        case "discover": discover()
        case "lounge": performReading("lounge")
        case "roundtrip":
            let home = reader.emptyView.model
            home.search("land")
            debugGoToPage(4)
            for i in [2,0,1,-1] {
                selectMode(i)
                assert(modes.selected == i)
                assert(reader.askDock.isHidden == (i != 0))
                assert(reader.currentPageIndex() == 4)
            }
            showLibrary()
            assert(home.route == .library && home.query == "land")
            Debug.log("PASS native mode roundtrip")
        case "switch":
            for i in [2,0,1,-1] { selectMode(i) }
            showLibrary()
        case "small": window?.setContentSize(NSSize(width:900,height:600))
        default: break
        }
    }
    #endif

    func debugGoToPage(_ page: Int) {
        guard let doc = state?.doc, doc.pages.indices.contains(page) else { statusLabel.stringValue = "引用页码超出原文范围"; return }
        if reader.isShowingTranslation { reader.setTranslationVisible(false) }
        reader.goTo(page: page)
        illuminate(page,rects:[],stroke:false)
        currentPage = page
        updateFooter()
    }

    func debugToggleCompare() { toggleCompare() }

    func debugToggleSidebar() { toggleSidebar() }

    func debugGenerateStudyNotes() { generateStudyNotes() }

    func keyDidLoad() {
        if !Prefs.shared.canRequest {
            statusLabel.stringValue = Prefs.shared.basic ? "基础模式 · ⌘K 本机搜索 · 系统翻译":"请按 ⌘, 配置模型密钥"
        } else if statusLabel.stringValue.contains("API Key") {
            statusLabel.stringValue = ""
        }
        reader.askDock.refreshModelChip()
    }

    func settingsDidChange() {
        reader.emptyView.model.studio.refreshMode()
        reader.askDock.refreshModelChip()
        if engine.isStreaming {
            engine.cancel()
            if assistant.isAnswering { assistantDidStop() }
            else { assistant.setStudyNotes(state?.studyNotes) }
        }
        if translator.isRunning || pageTranslator.isRunning {
            translator.cancel()
            stopParallel()
            reader.updateTranslations(state?.translations ?? [:])
            reader.updateTranslationProgress(nil)
            refreshParallel()
            statusLabel.stringValue = "设置已变更，翻译已暂停"
        }
        parallelError = ""
        fullFailed = false
        refreshParallel()
        if var current = state, current.translationTarget != Prefs.shared.translationCacheKey {
            translator.cancel()
            stopParallel()
            selectTranslationCache(&current)
            state = current
            Store.save(current)
            reader.configureTranslations(doc: current.doc, translations: current.translations, currentPage: currentPage)
            reader.updateTranslationProgress(nil)
            refreshParallel()
        }

    }

    func findInDocument() { reader.beginFind() }
    func findNextInDocument() { reader.findNext() }
    func findPreviousInDocument() { reader.findPrevious() }
    func toggleNavigatorFromMenu() { reader.toggleNavigator() }
    func debugFind(_ query: String) { reader.beginFind(query) }
    func debugEndFind() { reader.endFind() }
    func debugShowThumbnails() { reader.showThumbnailNavigator() }
    func debugSetLibrarySearch(_ text: String) { reader.debugSetLibrarySearch(text) }
    func debugSelectDetail(detailed: Bool) { reader.askDock.debugSelectDetail(detailed: detailed) }
    func debugSetSidebar(visible: Bool) { showSidebar(visible, animated: false) }
    func debugFocusComposer() {
        window?.makeKeyAndOrderFront(nil)
        reader.askDock.focusComposer()
    }

    /// Fixed frame for README recordings. Drops the user's saved window frame first.
    func prepareShowcaseFrame() {
        window?.setFrameAutosaveName("PaperCompanion.Showcase")
        window?.setFrame(NSRect(x: 48, y: 64, width: 1120, height: 720), display: true, animate: false)
        window?.layoutIfNeeded()
        reader.refitIfNeeded()
    }

    func toggleRegionFromMenu() { toggleRegion() }
    func showTranslationFromMenu() { showParallel() }
    func toggleSidebarFromMenu() { toggleSidebar() }
    func zoomInFromMenu() { zoomIn() }
    func zoomOutFromMenu() { zoomOut() }

    func debugChooseLevel(_ index: Int) {
        Debug.log("debugChooseLevel \(index) picker=\(levelPicker != nil)")
        guard let picker = levelPicker else { return }
        let levels = ReadingLevel.allCases
        guard index >= 0, index < levels.count else { return }
        picker.select(levels[index])
    }

    func snapshotChat(to path: String, completion: @escaping () -> Void) { assistant.snapshotChat(to: URL(fileURLWithPath: path), completion: completion) }

    func snapshot(to path: String) {
        let args = CommandLine.arguments
        if args.contains("--focus-composer") {
            prepareShowcaseFrame()
            NSApp.activate(ignoringOtherApps: true)
            window?.displayIfNeeded()
            let focused = reader.askDock.focusComposer()
            Debug.log("composer focused=\(focused) responder=\(String(describing: type(of: window?.firstResponder)))")
            RunLoop.main.run(until: Date().addingTimeInterval(0.2))
            window?.display()
        }
        let targetWindow = reader.askDock.panelWindow ?? NSApp.modalWindow ?? (args.contains("--review") ? (reviewWindow ?? window) : (assistant.parallel.openPanel ?? window))
        if (args.contains("--native-preview") || args.contains("--frames") || args.contains("--focus-composer") || args.contains("--review")), let window = targetWindow, window.windowNumber > 0 {
            let capture = Process()
            capture.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            capture.arguments = ["-x", "-o", "-l", String(window.windowNumber), path]
            try? capture.run()
            capture.waitUntilExit()
            if capture.terminationStatus == 0,
               let attrs = try? FileManager.default.attributesOfItem(atPath: path),
               (attrs[.size] as? Int ?? 0) > 5000 {
                return
            }
        }
        let selectedWindow = args.contains("--review") ? (reviewWindow ?? window) : (args.contains("--snapshot-level") ? levelPicker?.window : window)
        guard let view = selectedWindow?.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        if let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: URL(fileURLWithPath: path))
        }
        Debug.log("snapshot written: \(path)")
    }

    // MARK: - Window delegate

    func windowDidResize(_ notification: Notification) {

        if sidebarVisible { assistantWidth.constant = min(560, max(352, (window?.frame.width ?? 1200) * 0.38)) }
        reader.refitIfNeeded()
    }

    func windowWillClose(_ notification: Notification) {
        flushNotes()
        engine.cancel()
        translator.cancel()
        stopParallel()
    }
}

// MARK: - Root drop target

final class DropRootView: NSView {
    var onAppearance:(()->Void)?
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        effectiveAppearance.performAsCurrentDrawingAppearance { onAppearance?() }
    }
    var onDropFile: ((URL) -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) { fatalError() }

    private func url(from sender: NSDraggingInfo) -> URL? {
        let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: nil) as? [URL]
        return urls?.first { url in
            if url.pathExtension.lowercased() == "pdf" { return true }
            var isDir: ObjCBool = false
            return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue
        }
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        url(from: sender) != nil ? .copy : []
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let url = url(from: sender) else { return false }
        onDropFile?(url)
        return true
    }
}
