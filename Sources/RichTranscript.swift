import AppKit
import WebKit

final class RichTranscript: NSView, WKNavigationDelegate, WKScriptMessageHandler {
    private let web: WKWebView
    private var ready = false
    private var payload: [String: Any] = [:]
    var onSource: ((Int,Int) -> Void)?
    func detach() { (inspector?.contentView as? RichTranscript)?.detach(); inspector?.close(); inspector = nil; web.configuration.userContentController.removeScriptMessageHandler(forName: "chat") }
    func review(_ record: ReviewRecord) {
        payload = ["review": true, "title": record.question, "sources": record.sources.map(\.title), "text":record.answer]
        update()
    }
    var onNote:((String)->Void)?
    var onAction: ((String) -> Void)?
    var pageCount = 0
    var onPage: ((Int) -> Void)?
    override init(frame frameRect: NSRect) {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        web = WKWebView(frame: .zero, configuration: configuration)
        super.init(frame: frameRect)
        configuration.userContentController.add(self, name: "chat")
        web.navigationDelegate = self
        web.setValue(false, forKey: "drawsBackground")
        web.translatesAutoresizingMaskIntoConstraints = false
        addSubview(web)
        NSLayoutConstraint.activate([web.leadingAnchor.constraint(equalTo: leadingAnchor),web.trailingAnchor.constraint(equalTo: trailingAnchor),web.topAnchor.constraint(equalTo: topAnchor),web.bottomAnchor.constraint(equalTo: bottomAnchor)])
        let candidates = [Bundle.main.resourceURL, URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Resources")].compactMap { $0 }
        if let root = candidates.first(where: { FileManager.default.fileExists(atPath: $0.appendingPathComponent("Chat/index.html").path) }) {
            web.loadFileURL(root.appendingPathComponent("Chat/index.html"), allowingReadAccessTo: root)
        }
    }
    required init?(coder: NSCoder) { fatalError() }
    var onPassage:((Int,String)->Void)?
    private var sources=[UUID:[[String:Any]]]()
    func prepareEvidence(_ turns:[AskThread],doc:PaperDoc?) {
        guard let doc else {sources=[:];return}
        var next=[UUID:[[String:Any]]]()
        for turn in turns {
            if let cached=sources[turn.id] {next[turn.id]=cached;continue}
            next[turn.id]=Evidence.citationPages(turn.answer).map { i in
                let sent=turn.sentPassages?[i]
                let valid=doc.pages.indices.contains(i)
                let status = !valid ? "页码超出范围":sent != nil ? "本次提供的原文节选":turn.sentPassages == nil ? "历史回答 · 引用页检索":"未在本次正文节选中 · 请核对"
                let quote=sent ?? (valid ? Evidence.excerpt([doc.text(at:i)],query:turn.question+" "+String(turn.answer.prefix(650))):"")
                return ["page":i,"status":status,"quote":quote,"valid":valid] as [String:Any]
            }
        }
        sources=next
    }
    func render(threads: [AskThread], draft: String = "", question: String = "", pending: Bool = false, streaming: Bool = false, page: Int = 0, error: Bool = false) {
        payload = ["count": pageCount, "threads": threads.map { ["evidence":sources[$0.id] ?? [],"question": $0.question, "answer": $0.answer, "quote": $0.quote ?? "", "page": $0.page, "created": $0.createdAt.timeIntervalSince1970] as [String: Any] }, "draft": draft, "question": question, "pending": pending, "streaming": streaming, "page": page, "error": error]
        update()
    }
    private var visualKey = ""
    private var figures = [String:String]()
    func clearVisuals() {
        if let sheet=inspector {sheet.sheetParent?.endSheet(sheet)}
        visualKey="";figures=[:];sourceDocument=nil
    }
    private var sourceDocument:PaperDoc?
    private func references(_ id:String,table:Bool)->[[String:Any]] {
        guard !id.isEmpty,id.allSatisfy({$0.isNumber}),let document=sourceDocument else {return []}
        let pattern=(table ? #"(?:\bTable|表)"#:#"(?:\bFig(?:ure)?\.?|图)"#) + #"\s*"# + id + #"(?!\d)"#
        guard let matcher=try? NSRegularExpression(pattern:pattern,options:.caseInsensitive) else {return []}
        var matches=[[String:Any]]()
        for page in document.pages {
            let body=page.text.replacingOccurrences(of:#"(?im)^[ \t]*(?:Figure|Fig\.?|Table|图|表)\s*\d+[.:：。]\s+[^\n]*"#,with:"",options:.regularExpression)
            let text=body as NSString
            var end=0
            for hit in matcher.matches(in:body,range:NSRange(location:0,length:text.length)) where hit.range.location >= end {
                let start=max(0,hit.range.location-170)
                let before=text.substring(with:NSRange(location:start,length:hit.range.location-start))
                let after=text.substring(from:NSMaxRange(hit.range))
                let left=before.range(of:#"[.!?。！？]\s+"#,options:[.regularExpression,.backwards])?.upperBound ?? before.startIndex
                let right=after.range(of:#"[.!?。！？](?=\s|$)"#,options:.regularExpression)?.upperBound ?? after.endIndex
                let tail=String(after[..<right].prefix(250))
                end=NSMaxRange(hit.range)+tail.utf16.count
                let part=String(before[left...])+text.substring(with:hit.range)+tail
                matches.append(["page":page.index,"text":part.replacingOccurrences(of:"\n",with:" ")])
                if matches.count==6 {return matches}
            }
        }
        return matches
    }
    var onInspectAsk:((Int,String,String,Data?)->Void)?
    private var origin:NSPoint?
    private func closeVisual() {
        guard let sheet=window,let parent=sheet.sheetParent else {return}
        guard let origin,FolioMotion.active else {parent.endSheet(sheet);return}
        FolioMotion.glide(self,from:origin,reverse:true)
        DispatchQueue.main.asyncAfter(deadline:.now()+0.18) {
            if sheet.sheetParent === parent {parent.endSheet(sheet)}
        }
    }
    private var inspector:NSWindow?
    private var visualOCR=""
    private var askFromPanel:((String)->Void)?
    func inspect(_ doc:PaperDoc,page:Int,id:String,data:Data,translation:String) {
        sourceDocument=doc
        var snapshot:[String:Any]=["parallel":true,"count":doc.pageCount,"text":translation,"page":page,"rawID":id,"rawPNG":data.base64EncodedString(),"original":doc.text(at:page),"toolbar":true]
        snapshot["figures"]=[String:String]()
        expand(-1,snapshot:snapshot)
    }
    var openPanel:NSWindow? { inspector?.isVisible == true ? inspector:nil }
    func parallel(doc:PaperDoc, pages:[Int:String], page: Int, text: String, active: Int?, error: String, fullFailed: Bool, full: Bool, toolbar: Bool) {
        sourceDocument=doc
        let display = ReadingPage(text,page:page,pages:pages)
        let key = doc.path + "#" + String(page)
        if visualKey != key {
            figures = [:]
            visualKey = key
            if doc.text(at:page).range(of:#"(?:Figure|Fig\.?|图)\s*\d+"#,options:[.regularExpression,.caseInsensitive]) != nil {
                DispatchQueue.global(qos:.userInitiated).async { [weak self] in
                    let images = PaperFigures.read(doc.url,page:page).mapValues { $0.base64EncodedString() }
                    DispatchQueue.main.async {
                        guard let self,self.visualKey == key else { return }
                        self.figures = images
                        self.payload["figures"] = images
                        self.update()
                    }
                }
            }
        }
        payload = ["original":doc.text(at:page),"figures":figures,"imprint":display.imprint, "parallel": true, "page": page, "count": pageCount, "text": display.text,
                   "fullFailed":fullFailed, "full": full, "toolbar":toolbar, "model": Prefs.shared.model, "active": active ?? -1, "errorText": error, "language": Prefs.shared.translationLanguage]
        update()
    }
    func notebook(_ entries:[[String:Any]], count:Int) {
        payload = ["notebook":entries,"count":count]
        update()
    }
    private func expand(_ index:Int,snapshot:[String:Any]?=nil) {
        guard let parent=window,parent.attachedSheet == nil else {return}
        let capture=snapshot ?? payload
        let viewer = RichTranscript()
        viewer.payload = capture
        viewer.payload["expanded"] = index
        let refID = (capture["rawID"] as? String) ?? (index < 0 ? String(-index):"")
        viewer.payload["references"] = references(String(refID.filter(\.isNumber)),table:refID.hasPrefix("T"))
        viewer.onPage = { [weak self,weak viewer] page in
            if let sheet=viewer?.window {sheet.sheetParent?.endSheet(sheet)}
            self?.onPage?(page)
        }
        viewer.onNote = onNote
        viewer.onSource = onSource
        viewer.onAction = onAction
        let panel = NSWindow(contentRect:NSRect(x:0,y:0,width:1100,height:740),styleMask:[.closable,.titled,.resizable,.miniaturizable],backing:.buffered,defer:false)
        viewer.origin=NSEvent.mouseLocation
        panel.title = "图表研读"
        panel.contentView = viewer
        panel.isReleasedWhenClosed = false
        panel.setContentSize(NSSize(width:min(1160,parent.frame.width-56),height:min(790,parent.frame.height-112)))
        let png=(capture["rawPNG"] as? String) ?? (capture["figures"] as? [String:String])?[String(-index)]
        let boundPath=sourceDocument?.path
        if let png {
            DispatchQueue.global(qos:.userInitiated).async { [weak viewer] in
                guard let data=Data(base64Encoded:png),let image=NSImage(data:data) else {return}
                let text=String(RegionCapture.chartText(in:image).prefix(1200))
                DispatchQueue.main.async {viewer?.visualOCR=text}
            }
        }
        viewer.askFromPanel = { [weak self,weak panel,weak viewer] quote in
            let labels=viewer?.visualOCR ?? ""
            guard let self,let panel,let page=capture["page"] as? Int else {return}
            panel.sheetParent?.endSheet(panel)
            guard self.sourceDocument?.path==boundPath else {return}
            self.onInspectAsk?(page,quote,labels,png.flatMap{Data(base64Encoded:$0)})
        }
        inspector = panel
        parent.beginSheet(panel) { [weak self,weak panel] _ in
            (panel?.contentView as? RichTranscript)?.detach()
            if self?.inspector === panel {self?.inspector=nil}
        }
        if let point=viewer.origin { FolioMotion.glide(viewer,from:point,reverse:false) }
    }
    private func update() {
        guard ready, !payload.isEmpty else { return }
        web.callAsyncJavaScript("window.renderMessages(payload)", arguments: ["payload": payload], in: nil, in: .page) { result in
            if case .failure(let error) = result { Debug.log("chat render: \(error)") }
        }
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        Debug.log("chat webview loaded")
        ready = true
        update()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        Debug.log("chat webview failed: \(error.localizedDescription)")
    }
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let action = body["action"] as? String else { return }
        if action=="passage",let value=body["value"] as? [String:Any],let page=value["page"] as? Int,let text=value["quote"] as? String {
            onPassage?(page,text)
        }
        else if action == "dismiss" {closeVisual()}
        else if action == "askVisual",let text=body["value"] as? String {askFromPanel?(String(text.prefix(5000)))}
        else if action == "expand", let index = body["value"] as? Int { expand(index) }
        else if action == "excerpt", let i = body["value"] as? Int, let list = payload["notebook"] as? [[String:Any]], list.indices.contains(i),let text = list[i]["saved"] as? String { onNote?(text) }
        else if action == "source", let pair = body["value"] as? [Int], pair.count == 2 { onSource?(pair[0],pair[1]) }
        else if action == "command", let value = body["value"] as? String { onAction?(value) }
        else if action == "note", let value = body["value"] as? String,
                let turns = payload["threads"] as? [[String:Any]],
                let turn = turns.last(where:{ $0["answer"] as? String == value }),
                let page = turn["page"] as? Int, let question = turn["question"] as? String {
            onNote?("### [p.\(page+1)] "+question+"\n\n"+value)
        }
        else if action == "copy", let text = body["value"] as? String {
            NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string)
        } else if action == "page", let page = body["value"] as? Int, page >= 0 { onPage?(page) }
    }
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if navigationAction.navigationType == .linkActivated {
            if let url = navigationAction.request.url, ["https", "http"].contains(url.scheme ?? "") { NSWorkspace.shared.open(url) }
            decisionHandler(.cancel)
        } else { decisionHandler(navigationAction.request.url?.isFileURL == true ? .allow : .cancel) }
    }
    #if STUDIO_TEST
    func previewOpen(_ selector:String) {web.evaluateJavaScript("document.querySelector('\(selector)').click()")}
    func previewEnd() { web.evaluateJavaScript("scrollTo(0,document.documentElement.scrollHeight)") }
    #endif
    func snapshot(to url: URL, completion: @escaping () -> Void) {
        Debug.log("chat snapshot requested bounds=\(web.bounds) ready=\(ready)")
        web.takeSnapshot(with: nil) { image, error in
            Debug.log("chat snapshot done image=\(image != nil) error=\(error?.localizedDescription ?? "-")")
            if let image {
                let width = max(1, Int(image.size.width * 2))
                let height = max(1, Int(image.size.height * 2))
                if let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
                                              bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                              isPlanar: false, colorSpaceName: .deviceRGB,
                                              bytesPerRow: 0, bitsPerPixel: 0) {
                    NSGraphicsContext.saveGraphicsState()
                    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
                    image.draw(in: NSRect(x: 0, y: 0, width: width, height: height))
                    NSGraphicsContext.restoreGraphicsState()
                    if let png = rep.representation(using: .png, properties: [:]) {
                        try? png.write(to: url)
                    }
                }
            }
            completion()
        }
    }
}
