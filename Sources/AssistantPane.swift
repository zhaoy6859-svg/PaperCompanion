import AppKit
import SwiftUI

protocol AssistantPaneDelegate: AnyObject {
    func assistantDidSubmit(_ text: String)
    func assistantDidTapQuickAsk(_ question: String)
    func assistantDidStop()
    func assistantDidRequestSettings()
    func assistantDidClearQuote()
    func assistantDidRequestReport()
    func assistantDidRequestReadingLevel()
    func assistantDidRequestStudyNotes()
    func assistantDidDeleteHighlight(_ id: UUID)
    func assistantDidJumpToPage(_ page: Int)
}

final class ComposerTextView: NSTextView {
    var onEdit:(()->Void)?
    override func didChangeText() {
        super.didChangeText()
        onEdit?()
    }
    var placeholderString = "" { didSet { needsDisplay = true } }
    override func draw(_ rect:NSRect) {
        super.draw(rect)
        if string.isEmpty && !hasMarkedText() {
            (placeholderString as NSString).draw(at:NSPoint(x:5,y:1),withAttributes:[.font:font ?? Theme.text(14),.foregroundColor:NSColor.secondaryLabelColor])
        }
    }
    var onSubmit: (() -> Void)?
    override func keyDown(with event: NSEvent) {
        let isReturn = event.keyCode == 36 || event.keyCode == 76
        if isReturn, !event.modifierFlags.contains(.shift), !hasMarkedText() {
            onSubmit?()
            return
        }
        super.keyDown(with: event)
    }
}

final class AssistantPane: NSView, NSTextViewDelegate {
    weak var delegate: AssistantPaneDelegate?
    var currentPage: Int = 0 { didSet { book.page = currentPage } }
    var onPickPaper: ((URL) -> Void)?
    var onLounge: (() -> Void)?

    private let header = NSView()
    private let skyline = NSHostingView(rootView:ReadingLandscape(fraction:0))
    private let libraryButton = NSButton()
    let parallel = RichTranscript()
    var onAction: ((String) -> Void)?
    private let settingsButton = NSButton()
    private let content = NSView()

    // Chat
    private let chatContainer = NSView()
    #if STUDIO_TEST
    func previewSources() {
        transcript.previewOpen(".turn:last-of-type details summary")
        transcript.previewEnd()
    }
    #endif
    private let transcript = RichTranscript()
    var onPassage:((Int,String)->Void)? {didSet {transcript.onPassage=onPassage}}
    private var pendingQuestion = ""
    private var pendingPage = 0
    private var failedStream = false

    // Notes
    private let notesContainer = NSView()
    let book = Notebook()
    var onEdit:((String,String)->Void)?
    func setPersonalNotes(_ text:String?) { book.text = text ?? "" }

    private var doc: PaperDoc?
    private var threads: [AskThread] = []
    private var highlights: [PaperHighlight] = []
    private var studyNotes: String?
    private var studyRunning = false

    private var isStreaming = false
    private var streamStart = -1
    private var streamBuffer = ""
    private var streamTimer: Timer?
    private(set) var selectedTab = 0
    var onTab: ((Int)->Void)?
    private let sectionTitle = NSTextField(labelWithString:"")

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false
        build()
    }

    required init?(coder: NSCoder) { fatalError() }

    // MARK: - Build

    private func build() {
        Debug.log("pane: build start")
        wantsLayer = true
        layer?.cornerRadius = Folio.RadiusScale.page
        layer?.masksToBounds = true
        layer?.borderWidth = 0
        layer?.borderColor = Theme.hairline.cgColor
        layer?.backgroundColor = Theme.cardBackground.cgColor

        buildHeader()
        header.translatesAutoresizingMaskIntoConstraints = false
        addSubview(header)
        content.translatesAutoresizingMaskIntoConstraints = false
        addSubview(content)

        Debug.log("pane: chat")
        buildChat()
        Debug.log("pane: notes")
        buildNotes()
        Debug.log("pane: build end")

        NSLayoutConstraint.activate([
            header.leadingAnchor.constraint(equalTo: leadingAnchor),
            header.trailingAnchor.constraint(equalTo: trailingAnchor),
            header.topAnchor.constraint(equalTo: topAnchor),
            header.heightAnchor.constraint(equalToConstant: 56),

            content.leadingAnchor.constraint(equalTo: leadingAnchor),
            content.trailingAnchor.constraint(equalTo: trailingAnchor),
            content.topAnchor.constraint(equalTo: header.bottomAnchor),
            content.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

        for view in [chatContainer, notesContainer, parallel] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
            NSLayoutConstraint.activate([
                view.leadingAnchor.constraint(equalTo: content.leadingAnchor),
                view.trailingAnchor.constraint(equalTo: content.trailingAnchor),
                view.topAnchor.constraint(equalTo: content.topAnchor),
                view.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            ])
        }
        transcript.onAction = { [weak self] in self?.onAction?($0) }
        parallel.onAction = { [weak self] in self?.onAction?($0) }
        parallel.onPage = { [weak self] in self?.delegate?.assistantDidJumpToPage($0) }
        parallel.isHidden = true
        notesContainer.isHidden = true
        updateTabAppearance()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        effectiveAppearance.performAsCurrentDrawingAppearance { layer?.backgroundColor = Folio.page.cgColor }
    }
    private func buildHeader() {
        skyline.translatesAutoresizingMaskIntoConstraints = false
        skyline.sizingOptions = []
        header.addSubview(skyline)
        NSLayoutConstraint.activate([
            skyline.leadingAnchor.constraint(equalTo:header.leadingAnchor),
            skyline.trailingAnchor.constraint(equalTo:header.trailingAnchor),
            skyline.topAnchor.constraint(equalTo:header.topAnchor),
            skyline.bottomAnchor.constraint(equalTo:header.bottomAnchor)
        ])
        libraryButton.iconSetup("clock.arrow.circlepath", tip:"切换会话",target:self,action:#selector(showRoster),size:36)
        settingsButton.iconSetup("xmark",tip:"收起",target:self,action:#selector(closePanel),size:36)
        sectionTitle.font = Theme.text(18,weight:.semibold)
        sectionTitle.translatesAutoresizingMaskIntoConstraints = false
        for view in [libraryButton,sectionTitle,settingsButton] { header.addSubview(view) }
        NSLayoutConstraint.activate([
            libraryButton.leadingAnchor.constraint(equalTo:header.leadingAnchor,constant:12),
            libraryButton.centerYAnchor.constraint(equalTo:header.centerYAnchor),
            settingsButton.trailingAnchor.constraint(equalTo:header.trailingAnchor,constant:-12),
            settingsButton.centerYAnchor.constraint(equalTo:header.centerYAnchor),
            sectionTitle.centerXAnchor.constraint(equalTo:header.centerXAnchor),
            sectionTitle.centerYAnchor.constraint(equalTo:header.centerYAnchor)
        ])
    }
    @objc private func closePanel() { onAction?("closePanel") }
    private func updateTabAppearance() {
        sectionTitle.stringValue = doc == nil ? "书房对话" : ["研读对话","阅读笔记","双语对照"][selectedTab]
        skyline.isHidden = selectedTab == 2
        for button in [libraryButton,settingsButton] {
            button.wantsLayer = true
            button.layer?.cornerRadius = 18
            button.contentTintColor = Folio.ink
            button.layer?.backgroundColor = Folio.page.withAlphaComponent(skyline.isHidden ? 0:0.66).cgColor
        }
        libraryButton.isHidden = selectedTab != 0
        onTab?(selectedTab)
    }

    private func buildChat() {
        transcript.translatesAutoresizingMaskIntoConstraints = false
        chatContainer.addSubview(transcript)
        transcript.onPage = { [weak self] page in self?.delegate?.assistantDidJumpToPage(page) }

        NSLayoutConstraint.activate([
            transcript.leadingAnchor.constraint(equalTo: chatContainer.leadingAnchor),
            transcript.trailingAnchor.constraint(equalTo: chatContainer.trailingAnchor),
            transcript.topAnchor.constraint(equalTo: chatContainer.topAnchor),
            transcript.bottomAnchor.constraint(equalTo: chatContainer.bottomAnchor),
        ])
    }

    func setChatHeading(paper: String?) {
        libraryButton.toolTip = (paper ?? "书房对话") + " · 切换会话"
    }

    @objc private func showRoster() {
        let menu = NSMenu()
        let lounge = NSMenuItem(title: "书房对话", action: #selector(pickLounge), keyEquivalent: "")
        lounge.target = self
        menu.addItem(lounge)
        menu.addItem(.separator())
        let papers = ShelfStore.loadMerged().papers.sorted {
            ($0.lastOpenedAt ?? .distantPast) > ($1.lastOpenedAt ?? .distantPast)
        }
        if papers.isEmpty {
            let empty = NSMenuItem(title: "书库还是空的", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            menu.addItem(empty)
        }
        for paper in papers.prefix(16) {
            let item = NSMenuItem(title: paper.title, action: #selector(pickPaper(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = paper.path
            item.toolTip = paper.path
            menu.addItem(item)
        }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: libraryButton.bounds.height), in: libraryButton)
    }

    @objc private func pickLounge() { onLounge?() }

    @objc private func pickPaper(_ sender: NSMenuItem) {
        guard let path = sender.representedObject as? String else { return }
        onPickPaper?(URL(fileURLWithPath: path))
    }

    private func buildNotes() {
        book.owner = self
        let host = NSHostingView(rootView:NotebookView(book:book))
        host.sizingOptions = []
        host.translatesAutoresizingMaskIntoConstraints = false
        notesContainer.addSubview(host)
        NSLayoutConstraint.activate([
            host.leadingAnchor.constraint(equalTo:notesContainer.leadingAnchor),
            host.trailingAnchor.constraint(equalTo:notesContainer.trailingAnchor),
            host.topAnchor.constraint(equalTo:notesContainer.topAnchor),
            host.bottomAnchor.constraint(equalTo:notesContainer.bottomAnchor)
        ])
        transcript.onNote = { [weak self] value in
            guard let self, self.doc != nil else { return }
            FolioMotion.note(self)
            self.book.append(value)
        }
    }

    // MARK: - Public API

    func setDocument(_ doc: PaperDoc?) {
        streamTimer?.invalidate(); streamTimer = nil
        isStreaming = false
        streamStart = -1
        streamBuffer = ""
        parallel.clearVisuals()
        self.doc = doc
        book.editing = false; book.path = doc?.path ?? ""; book.text = ""; book.query = ""; book.tab = 0; studyRunning = false
        transcript.pageCount = doc?.pageCount ?? 0
        parallel.pageCount = transcript.pageCount
        selectTab(0)
        setChatHeading(paper: doc?.title)
        threads = []
        highlights = []
        studyNotes = nil
        renderChat()
        renderNotes()
    }

    func setThreads(_ threads: [AskThread]) {
        self.threads = threads
        transcript.prepareEvidence(threads,doc:doc)
        streamStart = -1
        renderChat()
        renderNotes()
    }

    func setHighlights(_ highlights: [PaperHighlight]) {
        self.highlights = highlights
        renderNotes()
    }

    func setStudyNotes(_ text: String?) {
        studyNotes = text
        studyRunning = false
        renderNotes()
    }

    func setStudyGenerating(_ generating: Bool) {
        studyRunning = generating
        renderNotes()
    }

    func setStudyDraft(_ markdown: String) {
        studyNotes = markdown
        studyRunning = true
        renderNotes()
    }


    func selectTab(_ index: Int) {
        let index = doc == nil ? 0 : index
        parallel.isHidden = index != 2
        selectedTab = index
        updateTabAppearance()
        chatContainer.isHidden = index != 0
        notesContainer.isHidden = index != 1
        if index == 1 { renderNotes() }
        onAction?(index == 2 ? "refresh" : "leaveParallel")
    }

    var isAnswering: Bool { isStreaming }

    // MARK: - Chat rendering

    private func renderChat() {
        transcript.render(threads: threads, draft: streamBuffer, question: pendingQuestion,
                          pending: streamStart >= 0, streaming: isStreaming, page: pendingPage, error: failedStream)
    }

    func beginAnswer(page: Int?, question: String = "") {
        pendingQuestion = question
        pendingPage = page ?? -1
        streamStart = 0
        streamBuffer = ""
        failedStream = false
        isStreaming = true
        renderChat()
    }
    func appendAnswer(_ delta: String) {
        streamBuffer += delta
        if streamTimer == nil {
            streamTimer = Timer.scheduledTimer(withTimeInterval: 0.12, repeats: true) { [weak self] _ in self?.renderChat() }
        }
    }
    func stopAnswer() {
        finishAnswer(markdown: streamBuffer + "\n\n（已停止）")
    }
    func finishAnswer(markdown: String) {
        streamTimer?.invalidate(); streamTimer = nil
        isStreaming = false
        streamBuffer = markdown
        renderChat()
    }
    func failAnswer(_ message: String) {
        streamTimer?.invalidate(); streamTimer = nil
        isStreaming = false
        streamStart = 0
        streamBuffer = message
        failedStream = true
        renderChat()
    }
    func snapshotChat(to url: URL, completion: @escaping () -> Void) { transcript.snapshot(to: url, completion: completion) }

    // MARK: - Notes rendering

    private func renderNotes() {
        book.study = studyNotes ?? ""
        book.generating = studyRunning
        book.clips = highlights.sorted { $0.page < $1.page }
        book.turns = threads.reversed()
    }
}
