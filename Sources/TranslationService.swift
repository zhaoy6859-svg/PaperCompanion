import AppKit
import PDFKit

/// Translates an English paper page by page, streaming each page as it lands.
final class TranslationService {
    var onPageDelta: ((Int, String) -> Void)?
    var onPageDone: ((Int, String) -> Void)?
    var onProgress: ((Int, Int) -> Void)?
    var onError: ((String) -> Void)?

    private var systemView:NSView?
    private let client = LLMClient()
    private(set) var isRunning = false
    private var generation = UUID()
    private var instructions = ""
    private var cancelled = false
    private var queue: [Int] = []
    private var total = 0
    private var doc: PaperDoc?

    private var runningHeads=Set<String>()
    private var terminology=[String:String]()

    static func marginKey(_ line:String)->String {
        let key=line.trimmingCharacters(in:.whitespacesAndNewlines)
            .replacingOccurrences(of:#"^\d{1,5}\s+|\s+\d{1,5}$"#,with:"",options:.regularExpression)
        guard (20...180).contains(key.count), !key.contains("://"),
              key.range(of:#"(?i)^(?:fig(?:ure)?\.?|table|图|表)\s*\d|[。.!?]$"#,options:.regularExpression)==nil else {return ""}
        return key.lowercased()
    }

    static func headers(_ pages:[PaperPage])->Set<String> {
        var counts=[String:Int]()
        for page in pages {
            let lines=page.text.split(separator:"\n")
            guard lines.count>4 else {continue}
            for key in Set([lines.first!,lines.last!].map{marginKey(String($0))}) where !key.isEmpty {
                counts[key,default:0]+=1
            }
        }
        return Set(counts.filter{$0.value>=3}.keys)
    }

    static func prepare(_ raw:String, page:Int, heads:Set<String>)->String {
        var lines=raw.split(separator:"\n",omittingEmptySubsequences:false).map(String.init)
        let indices=lines.indices.filter{!lines[$0].trimmingCharacters(in:.whitespaces).isEmpty}
        if indices.count>4,let first=indices.first,let last=indices.last {
            if page>0 && heads.contains(marginKey(lines[first])) {lines[first]=""}
            if heads.contains(marginKey(lines[last])) {lines[last]=""}
        }
        return lines.joined(separator:"\n").replacingOccurrences(of:"\u{ad}\n",with:"")
            .trimmingCharacters(in:.whitespacesAndNewlines)
    }

    static func terms(_ text:String)->[String:String] {
        let re=try! NSRegularExpression(pattern:#"([\p{Han}]{2,14})[（(]([A-Z][A-Z0-9_\-]{1,13})[）)]"#)
        let s=text as NSString
        var result=[String:String]()
        for m in re.matches(in:text,range:NSRange(location:0,length:s.length)) {
            result[s.substring(with:m.range(at:2))]=s.substring(with:m.range(at:1))
        }
        return result
    }

    func cancel() {
        generation = UUID()
        cancelled = true
        systemView?.removeFromSuperview();systemView=nil
        client.cancel()
        isRunning = false
    }

    /// Translates pages that do not have a cached translation yet.
    func start(doc: PaperDoc, existing: [Int: String], force: Bool = false, only: Int? = nil) {
        guard !isRunning else { return }
        guard Prefs.shared.canRequest || Prefs.shared.basic else { onError?("请在设置中填写 API Key"); return }
        generation = UUID()
        instructions = Prefs.shared.translationPrompt.replacingOccurrences(of: "【目标语言】", with: Prefs.shared.translationLanguage) + "\n目标语言：" + Prefs.shared.translationLanguage + "\n保留原文的文章标题、作者、章节编号、标题级别（用 Markdown # / ## / ###）、段落、列表、表格和公式编号，依照原文顺序。不要添加页标题、不要重复页眉页脚；跨页段落自然衔接。必须使用 $...$ 和 $$...$$ 表达全部数学公式；若图片和文字均无法可靠识别，写【公式识别待核对，参见原文该页】，不得猜测符号或输出乱码方框。\n排版补充：每张图单独一行写成 ![图注](figure)，只翻译图注，不要用文字复述图中内容，也不要猜测图的坐标。宽表格保持 Markdown 表格，单元格写完整句子。跨栏内容按阅读顺序书写，不要为了模仿原版分栏而拆开段落。"

        instructions += "\n遵循提取文字的先后顺序。若未附页面图片，直接翻译文本，不要补写缺失内容。"
        instructions += "\n逐段核对否定、比较方向、置信区间、单位、百分比与百分点。相关不等于因果，区分 r 和 R²。保留数据集标识和缩写。只合并排版产生的行末断词，保留术语连字符。图注和正文明确分段，图注保留统计尺度及每个子图编号。"
        runningHeads=Self.headers(doc.pages)
        terminology=[:]
        if only == nil && !force {
            for i in existing.keys.sorted() { terminology.merge(Self.terms(existing[i] ?? "")){a,_ in a} }
        }
        self.doc = doc
        let pending = doc.pages
            .filter { $0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false }
            .map(\.index)
            .filter { only == nil || $0 == only }
            .filter { force || existing[$0] == nil }

        guard !pending.isEmpty else {
            onProgress?(existing.count, existing.count)
            return
        }
        queue = pending
        total = pending.count
        cancelled = false
        isRunning = true
        onProgress?(0, total)
        next()
    }

    private func next() {
        guard !cancelled, isRunning, !queue.isEmpty, let doc else {
            isRunning = false
            return
        }
        let page = queue.removeFirst()
        let text = Self.prepare(doc.text(at: page),page:page,heads:runningHeads)
        let docURL = doc.url
        // Local text models often reorder page halves. Keep selectable text in PDF order.
        let useVision = Prefs.shared.usesVision && !Prefs.isLoopback(Prefs.shared.baseURL)
            && URL(string:Prefs.shared.baseURL)?.host?.lowercased() != "api.deepseek.com"
        let token = generation
        onPageDelta?(page, "")
        if Prefs.shared.basic {
            systemView=SystemTranslator.start(text){[weak self] result in
                guard let self,self.generation==token,!self.cancelled else{return}
                self.systemView=nil
                switch result {
                case .success(let translated):
                    self.onPageDone?(page,translated)
                    if self.queue.isEmpty {self.isRunning=false}
                    self.onProgress?(self.total-self.queue.count,self.total)
                    self.next()
                case .failure(let error):
                    self.isRunning=false
                    self.onError?(error.localizedDescription)
                }
            }
            return
        }

        // The page image lets the model reconstruct formulas instead of copying the
        // garbled glyph soup that PDF text extraction produces.
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var images: [Data] = []
            if useVision, let pdf = PDFDocument(url: docURL), let pageObject = pdf.page(at: page) {
                images = RegionCapture.pageHalves(page: pageObject)
            }
            DispatchQueue.main.async {
                guard let self else { return }
                guard self.generation == token, self.isRunning, !self.cancelled else { return }
                let chunks = Prefs.isLoopback(Prefs.shared.baseURL) ? Self.localChunks(text) : [text]
                self.send(page:page, text:chunks[0], images:images, token:token, remaining:chunks.dropFirst())
            }
        }
    }

    // Keep a full page as the unit of persistence even when a local context is small.
    static func localChunks(_ text: String) -> [String] {
        var rest = text[...]
        var parts = [String]()
        while rest.count > 4200 {
            let half = min(3800, rest.count / 2)
            let area = rest.prefix(half)
            let boundary = area.suffix(600).lastIndex(where: { ".!?。！？".contains($0) })
                ?? area.suffix(600).lastIndex(where: { $0.isWhitespace })
            let end = boundary.map { rest.index(after:$0) } ?? area.endIndex
            parts.append(String(rest[..<end]))
            rest = rest[end...]
        }
        return parts + [String(rest)]
    }

    private func send(page: Int, text: String, images: [Data], token: UUID,
                      remaining: ArraySlice<String>, prefix: String = "") {
        Debug.log("translate page \(page + 1): images=\(images.count) bytes=\(images.reduce(0) { $0 + $1.count }) text=\(text.count)")
        let header = "【原文文本（PDF 提取，公式可能乱码）】\n"
        let hints=terminology.keys.sorted().filter{text.range(of:"\\b"+NSRegularExpression.escapedPattern(for:$0)+"\\b",options:.regularExpression) != nil}.prefix(12).map{$0+" ≈ "+terminology[$0]!}
        let terms=hints.isEmpty ? "":"【同篇既有译法，仅供参考，按语境校正，不要复述】"+hints.joined(separator:"；")+"\n"
        let body = terms + header + text + (images.isEmpty ? "" : "\n\n【页面图片】依次为该页上半页、下半页。")
        let prompt = images.isEmpty && Prefs.shared.translationPrompt == Prefs.defaultTranslationPrompt ? instructions.components(separatedBy:"\n").filter {
            !$0.contains("随附") && !$0.contains("附页面图片")
        }.joined(separator:"\n") + "\n本次仅翻译提取的文字。请直接输出译文，不要补写缺失内容。" : instructions
        var content: [[String: Any]] = [["type": "text", "text": body]]
        for image in images {
            content.append([
                "type": "image_url",
                "image_url": [
                    "url": "data:image/jpeg;base64," + image.base64EncodedString(),
                    "detail": "high",
                ],
            ])
        }

        let userContent: Any = images.isEmpty ? body as Any : content as Any
        var buffer = prefix
        var lastPreview = Date.distantPast
        client.stream(apiKey: Prefs.shared.apiKey,
                      baseURL: Prefs.shared.baseURL,
                      model: Prefs.shared.model,
                      messages: [["role": "system", "content": prompt + "\n论文标题独立写为 # 标题。摘要、引言等各节标题用 ## 独立成行，正文按自然段分段，段间留空行。略过重复的页眉、印刷页码和期刊页脚。图注另起一段，以图号开头，保留原图编号。表格内的公式也必须用行内 LaTeX，分式用 \\frac。正文内的链接、参考文献、脚注和数据来源必须保留。"],
                                 ["role": "user", "content": userContent]],
                      translation: true,
                      temperature: 0.1,
                      maxTokens: 6000,
                      timeout: 300,
                      onDelta: { [weak self] delta in
                          guard let self, self.generation == token, !self.cancelled else { return }
                          buffer += delta
                          if Date().timeIntervalSince(lastPreview) > 0.12 {
                              lastPreview = Date()
                              self.onPageDelta?(page, buffer)
                          }
                      },
                      onFinish: { [weak self] result in
                          guard let self, self.generation == token, !self.cancelled else { return }
                          switch result {
                          case let .success(text):
                              let cleaned = Self.stripPageEcho(text)
                              guard !cleaned.isEmpty else {
                                  self.isRunning = false
                                  self.onError?("第 \(page+1) 页未收到译文，请重试。")
                                  return
                              }
                              if let next = remaining.first {
                                  self.send(page:page, text:next, images:[], token:token,
                                            remaining:remaining.dropFirst(), prefix:prefix + cleaned + "\n\n")
                                  return
                              }
                              self.terminology.merge(Self.terms(prefix + cleaned)){a,_ in a}
                              self.onPageDone?(page, prefix + cleaned)
                              if self.queue.isEmpty { self.isRunning = false }
                              self.onProgress?(self.total - self.queue.count, self.total)
                              self.next()
                          case let .failure(error):
                              self.isRunning = false
                              let message = (error as? LLMError)?.localizedDescription ?? error.localizedDescription
                              self.onError?("第 \(page+1) 页 · " + message)
                          }
                      })
    }

    private static func stripPageEcho(_ text: String) -> String {
        var lines = text.components(separatedBy: "\n")
        while let first = lines.first {
            let trimmed = first.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasPrefix("【第") && trimmed.hasSuffix("页】") {
                lines.removeFirst()
            } else {
                break
            }
        }
        return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

}
