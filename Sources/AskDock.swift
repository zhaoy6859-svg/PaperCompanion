import AppKit
import SwiftUI

private final class DockButton:NSButton {
    override var alignmentRectInsets:NSEdgeInsets { .init() }
}

/// The question box under the paper. Asking opens the chat sidebar.
final class AskDock: NSView {
    var onModelChanged: (() -> Void)?
    var onSubmit: ((String) -> Void)?
    var onQuickAsk: ((String) -> Void)?
    var onStop: (() -> Void)?
    var onClearQuote: (() -> Void)?
    var onOpenChat: (() -> Void)?
    var onOpenSettings: (() -> Void)?
    var onAttach: (() -> Void)?
    var onClearAttachment: (() -> Void)?

    private let quoteBar = NSView()
    private let quoteLabel = NSTextField(labelWithString: "")
    private var quoteHeight: NSLayoutConstraint!
    private let composerBox = NSView()
    private var inputHeight:NSLayoutConstraint!
    private var shellHeight:NSLayoutConstraint!
    private let composer = ComposerTextView()
    private let scope = DockButton()
    private(set) var evidenceMode=0
    private var pageOnly = false
    var onlyPage:Bool {
        get { pageOnly }
        set { pageOnly = newValue; refreshScope() }
    }
    private let modelButton = DockButton()
    private let sendButton = DockButton()
    private let attachButton = DockButton()
    private let attachmentBar = NSView()
    private let attachmentLabel = NSTextField(labelWithString: "")
    private var attachmentHeight: NSLayoutConstraint!
    private let popover = NSPopover()
    var panelWindow:NSWindow? { popover.isShown ? popover.contentViewController?.view.window:nil }
    private var pendingQuote: String?
    private var streaming = false
    private var compact = false
    func compactForReading(_ value: Bool) {
        compact = value
        scope.isHidden = !paperMode
        fitHeight()
    }
    private var saveWork:DispatchWorkItem?
    private func draftURL(_ key:String)->URL {
        let id=key.isEmpty ? "lounge":Store.key(for:URL(fileURLWithPath:key))
        return Store.root.appendingPathComponent("draft-"+id+".txt")
    }
    private func scheduleDraft() {
        saveWork?.cancel()
        let work=DispatchWorkItem { [weak self] in self?.flushDraft() }
        saveWork=work
        DispatchQueue.main.asyncAfter(deadline:.now()+0.35,execute:work)
    }
    func flushDraft() {
        saveWork?.cancel();saveWork=nil
        let url=draftURL(paperKey)
        if composer.string.isEmpty {try? FileManager.default.removeItem(at:url)}
        else {
            do {try composer.string.write(to:url,atomically:true,encoding:.utf8)}
            catch {Store.onSaveError?(error.localizedDescription)}
        }
    }
    private var paperKey = ""
    func changePaper(_ path:String) {
        guard path != paperKey else { return }
        flushDraft()
        paperKey = path
        composer.string = (try? String(contentsOf:draftURL(path),encoding:.utf8)) ?? ""
        composer.undoManager?.removeAllActions(withTarget:composer)
        evidenceMode=0
        onlyPage = false
        fitHeight()
    }
    private var paperMode = false
    private var dockHeight: NSLayoutConstraint!

    private static let quickAsks: [(String, String)] = [
        ("全文摘要", "用 5 句话概括这篇论文：研究问题、方法、主要结果、贡献、局限。"),
        ("创新点", "这篇论文相对已有工作最实质的新意是什么？具体到机制或假设，不要泛泛而谈。"),
        ("方法可信吗", "这个方法的假设和实验设计有哪些可被质疑的地方？按重要性排序。"),
        ("结论", "作者最终能站得住的结论是什么？哪些只是推测？"),
    ]

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false
        build()
        composer.string = (try? String(contentsOf:draftURL(""),encoding:.utf8)) ?? ""
        fitHeight()
    }

    required init?(coder: NSCoder) { fatalError() }

    func focus(quote: String?) {
        pendingQuote = quote
        updateQuote()
        window?.makeFirstResponder(composer)
    }

    func clearQuote() {
        pendingQuote = nil
        updateQuote()
    }

    func setStreaming(_ streaming: Bool) {
        self.streaming = streaming
        applySendChrome()
        modelButton.isEnabled = !streaming
        if streaming {popover.close()}
        scope.isEnabled = !streaming
    }

    private func applySendChrome() {
        let symbol = streaming ? "stop.fill" : "arrow.up"
        let config = NSImage.SymbolConfiguration(pointSize: 15, weight: .bold)
        sendButton.image = NSImage(systemSymbolName: symbol, accessibilityDescription: streaming ? "停止" : "发送")?
            .withSymbolConfiguration(config)
        sendButton.contentTintColor = streaming ? Folio.page : .black
        sendButton.layer?.backgroundColor = (streaming ? Folio.ink : Folio.glow).cgColor
    }

    func setConversationCount(_ count: Int) {
        composer.placeholderString = paperMode ? (count > 0 ? "继续追问这篇论文…" : "问这篇论文…") : "在书房提问…"
    }

    func restoreDraft(_ text: String) {
        if composer.string.isEmpty { composer.string = text; fitHeight(); scheduleDraft() }
    }

    @discardableResult
    func focusComposer() -> Bool {
        guard let window else { return false }
        window.makeKeyAndOrderFront(nil)
        return window.makeFirstResponder(composer)
    }

    /// Paper mode shows the quick asks. The lounge is an open conversation with no paper open.
    func setMode(paper: Bool) {
        paperMode = paper
        composer.placeholderString = paper ? "问这篇论文…" : "在书房提问…"
        compactForReading(compact && paper)
    }

    func setAttachment(_ name: String?) {
        if let name, !name.isEmpty {
            attachmentLabel.stringValue = "附件 · " + name
            attachmentBar.isHidden = false
            attachmentHeight?.constant = 22
        } else {
            attachmentBar.isHidden = true
            attachmentHeight?.constant = 0
        }
        fitHeight()
    }

    private func fitHeight() {
        var lines:CGFloat = 23
        if !composer.string.isEmpty, let layout = composer.layoutManager, let container = composer.textContainer {
            layout.ensureLayout(for:container)
            lines = min(86,max(lines,ceil(max(layout.usedRect(for:container).height,layout.extraLineFragmentRect.maxY))+2))
        }
        inputHeight?.constant = lines
        shellHeight?.constant = 31 + lines
        var height: CGFloat = 112 + lines - 23

        if (quoteHeight?.constant ?? 0) > 0 { height += 30 }
        if (attachmentHeight?.constant ?? 0) > 0 { height += 28 }
        dockHeight?.constant = height
    }

    func refreshModelChip() {
        let model = Prefs.shared.model
        let short = model.split(separator: "/").last.map(String.init) ?? model
        let mode = ThinkingMode(Prefs.shared.baseURL,model)
        let label = ["deepseek-flash":"Flash","deepseek-v4-pro":"V4 Pro","qwen3.5-9b":"Qwen 9B"][short] ?? String(short.prefix(14))
        let effort = mode == .qwen && mode.selection == .high ? "开启":mode.selection.title
        modelButton.title = "  " + label + (mode.choices.isEmpty ? "":" · " + effort) + "  "
        modelButton.toolTip = model + " · " + Prefs.shared.baseURL
    }

    func debugSelectDetail(detailed: Bool) {
        Prefs.shared.answerDetail = detailed ? .detailed : .concise
        refreshScope()
    }

    private func build() {
        wantsLayer = true
        layer?.backgroundColor = Theme.paperBackground.cgColor

        quoteBar.wantsLayer = true
        quoteBar.layer?.masksToBounds = true
        quoteBar.layer?.cornerRadius = 8
        quoteBar.layer?.backgroundColor = Theme.accent.withAlphaComponent(0.12).cgColor
        quoteBar.translatesAutoresizingMaskIntoConstraints = false
        quoteLabel.font = Theme.text(11)
        quoteLabel.textColor = .secondaryLabelColor
        quoteLabel.lineBreakMode = .byTruncatingTail
        quoteLabel.translatesAutoresizingMaskIntoConstraints = false
        let clear = DockButton()
        clear.iconSetup("xmark.circle.fill", tip: "取消引用", target: self, action: #selector(clearQuoteTapped), size: 18)
        clear.contentTintColor = .tertiaryLabelColor
        quoteBar.addSubview(quoteLabel)
        quoteBar.addSubview(clear)
        quoteHeight = quoteBar.heightAnchor.constraint(equalToConstant: 0)
        quoteHeight.priority = .defaultHigh
        NSLayoutConstraint.activate([
            quoteHeight,
            quoteLabel.leadingAnchor.constraint(equalTo: quoteBar.leadingAnchor, constant: 10),
            quoteLabel.centerYAnchor.constraint(equalTo: quoteBar.centerYAnchor),
            quoteLabel.trailingAnchor.constraint(lessThanOrEqualTo: clear.leadingAnchor, constant: -4),
            clear.trailingAnchor.constraint(equalTo: quoteBar.trailingAnchor, constant: -5),
            clear.centerYAnchor.constraint(equalTo: quoteBar.centerYAnchor),
        ])

        for b in [scope,modelButton,attachButton,sendButton] {
            b.isBordered = false
            b.translatesAutoresizingMaskIntoConstraints = false
            b.wantsLayer = true
            b.font = Theme.text(12,weight:.medium)
            b.contentTintColor = Folio.ink
            b.layer?.cornerRadius = 15
            b.layer?.backgroundColor = Folio.page.cgColor
            b.target = self
            addSubview(b)
        }
        scope.action = #selector(showScope)
        scope.image = NSImage(systemSymbolName:"slider.horizontal.3",accessibilityDescription:"提问选项")
        scope.imagePosition = .imageLeading
        scope.imageHugsTitle = true
        scope.toolTip = "阅读范围、回答篇幅和快捷提问"
        refreshScope()

        attachmentBar.wantsLayer = true
        attachmentBar.layer?.masksToBounds = true
        attachmentBar.layer?.cornerRadius = 11
        attachmentBar.layer?.backgroundColor = Folio.glow.withAlphaComponent(0.17).cgColor
        attachmentBar.translatesAutoresizingMaskIntoConstraints = false
        attachmentLabel.font = Theme.text(11, weight: .medium)
        attachmentLabel.textColor = .secondaryLabelColor
        attachmentLabel.lineBreakMode = .byTruncatingTail
        attachmentLabel.translatesAutoresizingMaskIntoConstraints = false
        let clearAttachment = DockButton()
        clearAttachment.iconSetup("xmark.circle.fill", tip: "移除附件", target: self, action: #selector(clearAttachmentTapped), size: 16)
        clearAttachment.contentTintColor = .tertiaryLabelColor
        attachmentBar.addSubview(attachmentLabel)
        attachmentBar.addSubview(clearAttachment)
        attachmentHeight = attachmentBar.heightAnchor.constraint(equalToConstant: 0)
        attachmentHeight.priority = .defaultHigh
        NSLayoutConstraint.activate([
            attachmentHeight,
            attachmentLabel.leadingAnchor.constraint(equalTo: attachmentBar.leadingAnchor, constant: 10),
            attachmentLabel.centerYAnchor.constraint(equalTo: attachmentBar.centerYAnchor),
            attachmentLabel.trailingAnchor.constraint(lessThanOrEqualTo: clearAttachment.leadingAnchor, constant: -4),
            clearAttachment.trailingAnchor.constraint(equalTo: attachmentBar.trailingAnchor, constant: -4),
            clearAttachment.centerYAnchor.constraint(equalTo: attachmentBar.centerYAnchor),
        ])

        composerBox.wantsLayer = true
        composerBox.layer?.cornerRadius = 27
        composerBox.layer?.backgroundColor = Folio.page.cgColor
        composerBox.layer?.shadowColor = NSColor.black.cgColor
        composerBox.layer?.shadowOffset = CGSize(width:0,height:-3)
        composerBox.layer?.shadowRadius = 8
        composerBox.layer?.shadowOpacity = 0.09
        composerBox.layer?.borderWidth = 0.7
        composerBox.layer?.borderColor = Folio.hairline.cgColor
        composerBox.translatesAutoresizingMaskIntoConstraints = false

        composer.font = Theme.display(15, weight:.regular)
        composer.placeholderString = "在书房提问…"
        composer.drawsBackground = false
        composer.textColor = .labelColor
        composer.isRichText = false
        composer.isVerticallyResizable = true
        composer.isHorizontallyResizable = false
        composer.autoresizingMask = [.width]
        composer.textContainer?.widthTracksTextView = true
        composer.textContainer?.containerSize = NSSize(width:300,height:CGFloat.greatestFiniteMagnitude)
        composer.onEdit = { [weak self] in self?.fitHeight(); self?.scheduleDraft() }
        composer.onSubmit = { [weak self] in self?.submit() }
        composer.toolTip = "回车发送 · Shift 回车换行"
        let field = NSScrollView()
        field.drawsBackground = false
        field.hasVerticalScroller = true
        field.scrollerStyle = .overlay
        field.autohidesScrollers = true
        field.documentView = composer
        field.translatesAutoresizingMaskIntoConstraints = false

        modelButton.action = #selector(showModels)
        modelButton.imagePosition = .imageLeading
        modelButton.imageHugsTitle = true
        modelButton.image = NSImage(systemSymbolName:"cpu",accessibilityDescription:"模型")
        modelButton.cell?.lineBreakMode = .byTruncatingTail
        modelButton.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        refreshModelChip()
        sendButton.imagePosition = .imageOnly
        sendButton.layer?.cornerRadius = 19
        sendButton.action = #selector(sendTapped)
        applySendChrome()
        attachButton.image = NSImage(systemSymbolName:"plus",accessibilityDescription:"添加附件")?.withSymbolConfiguration(.init(pointSize:16,weight:.medium))
        attachButton.toolTip = "添加图片，或打开一篇论文"
        attachButton.action = #selector(attachTapped)
        addSubview(quoteBar)
        addSubview(attachmentBar)
        addSubview(composerBox)
        composerBox.addSubview(field)
        composerBox.addSubview(sendButton)
        composerBox.addSubview(attachButton)
        inputHeight = field.heightAnchor.constraint(equalToConstant:23)
        shellHeight = composerBox.heightAnchor.constraint(equalToConstant:54)
        dockHeight = heightAnchor.constraint(equalToConstant:112)
        NSLayoutConstraint.activate([
            quoteBar.leadingAnchor.constraint(equalTo:leadingAnchor,constant:14),
            quoteBar.trailingAnchor.constraint(equalTo:trailingAnchor,constant:-14),
            quoteBar.topAnchor.constraint(equalTo:topAnchor,constant:4),
            attachmentBar.leadingAnchor.constraint(equalTo:quoteBar.leadingAnchor),
            attachmentBar.trailingAnchor.constraint(equalTo:quoteBar.trailingAnchor),
            attachmentBar.topAnchor.constraint(equalTo:quoteBar.bottomAnchor,constant:3),
            composerBox.leadingAnchor.constraint(equalTo:leadingAnchor,constant:6),
            composerBox.trailingAnchor.constraint(equalTo:trailingAnchor,constant:-6),
            composerBox.bottomAnchor.constraint(equalTo:bottomAnchor,constant:-6),
            shellHeight,
            scope.bottomAnchor.constraint(equalTo:composerBox.topAnchor,constant:-9),
            scope.leadingAnchor.constraint(equalTo:composerBox.leadingAnchor,constant:5),
            scope.heightAnchor.constraint(equalToConstant:30),
            scope.widthAnchor.constraint(equalToConstant:132),
            modelButton.centerYAnchor.constraint(equalTo:scope.centerYAnchor),
            modelButton.trailingAnchor.constraint(equalTo:composerBox.trailingAnchor,constant:-5),
            modelButton.leadingAnchor.constraint(greaterThanOrEqualTo:scope.trailingAnchor,constant:6),
            modelButton.heightAnchor.constraint(equalToConstant:30),
            modelButton.widthAnchor.constraint(greaterThanOrEqualToConstant:124),
            attachButton.leadingAnchor.constraint(equalTo:composerBox.leadingAnchor,constant:9),
            attachButton.centerYAnchor.constraint(equalTo:composerBox.centerYAnchor),
            attachButton.widthAnchor.constraint(equalToConstant:34),
            attachButton.heightAnchor.constraint(equalToConstant:34),
            field.leadingAnchor.constraint(equalTo:attachButton.trailingAnchor,constant:1),
            field.trailingAnchor.constraint(equalTo:sendButton.leadingAnchor,constant:-6),
            field.centerYAnchor.constraint(equalTo:composerBox.centerYAnchor),
            inputHeight,
            sendButton.trailingAnchor.constraint(equalTo:composerBox.trailingAnchor,constant:-8),
            sendButton.centerYAnchor.constraint(equalTo:composerBox.centerYAnchor),
            sendButton.widthAnchor.constraint(equalToConstant:38),
            sendButton.heightAnchor.constraint(equalToConstant:38),
            dockHeight
        ])
        popover.behavior = .transient
        paint()
        updateQuote()
        setAttachment(nil)
        setMode(paper: false)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        paint()
    }
    private func paint() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = Folio.canvas.cgColor
            for b in [scope,modelButton] { b.layer?.backgroundColor = Folio.page.cgColor }
            composerBox.layer?.backgroundColor = Folio.page.cgColor
            composerBox.layer?.borderColor = Folio.hairline.cgColor
            attachButton.layer?.backgroundColor = Folio.glow.withAlphaComponent(0.16).cgColor
            attachButton.layer?.cornerRadius = 17
            attachmentBar.layer?.backgroundColor = Folio.glow.withAlphaComponent(0.17).cgColor
            applySendChrome()
            composer.needsDisplay = true
        }
    }

    private func saveChoice(providerID: String, model: String) {
        let provider = LLMProviders.provider(providerID)
        let saved = Prefs.shared.savedConfig(providerID)
        let base = saved?.baseURL ?? (provider.baseURL.isEmpty ? Prefs.shared.baseURL : provider.baseURL)
        guard !["basic","managed"].contains(providerID) else {return}
        if !Prefs.shared.basic && !Prefs.shared.managed {Prefs.shared.saveConfig(Prefs.shared.providerID, baseURL: Prefs.shared.baseURL, model: Prefs.shared.model)}
        Prefs.shared.launchMode="external"
        Prefs.shared.providerID = providerID
        if !base.isEmpty { Prefs.shared.baseURL = base }
        let chosen = model.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolved = chosen.isEmpty ? (provider.models.first ?? Prefs.shared.model) : chosen
        if !resolved.isEmpty { Prefs.shared.model = resolved }
        Prefs.shared.saveConfig(providerID, baseURL: Prefs.shared.baseURL, model: Prefs.shared.model)
        refreshModelChip()
        onModelChanged?()
    }

    private func updateQuote() {
        if let quote = pendingQuote, !quote.isEmpty {
            let flat = quote.replacingOccurrences(of: "\n", with: " ")
            quoteLabel.stringValue = "❝ " + (flat.count > 42 ? String(flat.prefix(42)) + "…" : flat)
            quoteBar.isHidden = false
            quoteHeight.constant = 26
        } else {
            quoteBar.isHidden = true
            quoteHeight.constant = 0
        }
        fitHeight()
    }

    private func refreshScope() {
        let detailed = Prefs.shared.answerDetail == .detailed
        scope.title = (pageOnly ? "本页":"整篇") + " · " + ["原文","扩展","联网","推演"][evidenceMode] + (detailed ? " · 详":" · 简")
    }
    private func submit() {
        guard !streaming else { return }
        let text = composer.string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        composer.string = ""
        flushDraft()
        fitHeight()
        onSubmit?(text)
    }

    @objc private func sendTapped() {
        if streaming { onStop?() } else { submit() }
    }

    @objc private func clearQuoteTapped() {
        clearQuote()
        onClearQuote?()
    }

    @objc private func attachTapped() { onAttach?() }

    @objc private func clearAttachmentTapped() {
        setAttachment(nil)
        onClearAttachment?()
    }

    @objc func showScope() { presentPanel(false) }
    @objc func showModels() { presentPanel(true) }

    private func presentPanel(_ models:Bool) {
        if popover.isShown {popover.close(); return}
        guard !streaming else {return}
        let button = models ? modelButton:scope
        let options = AskOptions()
        options.page = pageOnly
        options.evidence=evidenceMode
        options.update = { [weak self, weak options] in
            guard let options, let self else {return}
            self.evidenceMode=options.evidence
            self.onlyPage = options.page
            self.refreshModelChip()
        }
        options.choose = { [weak self] id,name in self?.saveChoice(providerID:id,model:name) }
        options.settings = { [weak self] in self?.popover.close(); self?.onOpenSettings?() }
        options.ask = { [weak self] index in
            self?.popover.close()
            self?.onlyPage = false
            self?.onQuickAsk?(Self.quickAsks[index].1)
        }
        let host = NSHostingController(rootView:AskSheet(options:options,models:models,questions:Self.quickAsks.map{$0.0}))
        popover.contentViewController = host
        popover.contentSize = host.view.fittingSize
        popover.show(relativeTo:button.bounds,of:button,preferredEdge:.minY)
    }
}
