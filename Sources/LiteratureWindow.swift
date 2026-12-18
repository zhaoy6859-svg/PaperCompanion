import SwiftUI
import AppKit

@MainActor
final class LiteratureBrowser: ObservableObject {
    enum Tab: String, CaseIterable { case online = "在线检索", favorites = "我的收藏", zotero = "Zotero 文献库" }
    @Published var tab = Tab.online
    private struct Collection: Codable {
        var favorites = [LiteratureItem]()
        var tracked = [String: Set<String>]()
    }
    private static let file = Store.root.appendingPathComponent("discovery.json")
    @Published private var saved: Collection = {
        guard let data = try? Data(contentsOf: LiteratureBrowser.file) else { return Collection() }
        return (try? JSONDecoder().decode(Collection.self, from: data)) ?? Collection()
    }()
    @Published var unseen = Set<String>()
    @Published var query = ""
    @Published var lastSearch = ""
    var topics: [String] { saved.tracked.keys.sorted() }
    func favorite(_ item: LiteratureItem) -> Bool { saved.favorites.contains { $0.id == item.id } }
    private func persist(_ updated: Collection) {
        do {
            try JSONEncoder().encode(updated).write(to: Self.file, options: .atomic)
            saved = updated
        } catch { status = error.localizedDescription }
    }
    func toggleFavorite(_ item: LiteratureItem) {
        var next = saved
        if favorite(item) { next.favorites.removeAll { $0.id == item.id } }
        else { next.favorites.insert(item, at: 0) }
        persist(next)
    }
    func toggleTracking() {
        guard !busy, !lastSearch.isEmpty else { return }
        var next = saved
        if next.tracked[lastSearch] != nil { next.tracked.removeValue(forKey: lastSearch) }
        else { next.tracked[lastSearch] = Set(hits.map(\.id)) }
        unseen = []
        persist(next)
    }
    @Published var recent = UserDefaults.standard.stringArray(forKey:"Literature.history") ?? []
    @Published var newest = false
    @Published var fullOnly = false
    @Published var retry = false
    func clearRecent() { recent = []; UserDefaults.standard.removeObject(forKey:"Literature.history") }
    @Published var filter = ""
    @Published var hits: [LiteratureItem] = []
    @Published var records: [LiteratureItem] = []
    @Published var status = ""
    @Published var busy = false
    var onRead: ((URL) -> Void)?
    private var pending: Task<Void, Never>?
    private var revision = UUID()
    private let cache = Store.root.appendingPathComponent("downloads", isDirectory: true)
    private var directory: URL {
        if let path = UserDefaults.standard.string(forKey: "Literature.ZoteroData") { return URL(fileURLWithPath: path) }
        return ZoteroCatalog.defaultDirectory
    }
    var rows: [LiteratureItem] {
        if tab == .favorites {
            return saved.favorites.filter { filter.isEmpty || ($0.title + " " + $0.citation + " " + $0.doi).localizedCaseInsensitiveContains(filter) }
        }
        guard tab == .zotero else {
            let list = fullOnly ? hits.filter { !$0.pdfs.isEmpty || hasFile($0) }:hits
            return newest ? list.sorted { $0.date > $1.date }:list
        }
        let q = filter.trimmingCharacters(in: .whitespacesAndNewlines)
        return q.isEmpty ? records : records.filter { ($0.title + " " + $0.citation + " " + $0.doi).localizedCaseInsensitiveContains(q) }
    }

    func run(_ progress: String, action: @escaping @MainActor () async throws -> Void) {
        guard !busy else { return }
        busy = true
        status = progress
        let token = UUID()
        revision = token
        pending = Task {
            do { try await action() }
            catch { if revision == token { status = error.localizedDescription } }
            if revision == token { busy = false; pending = nil }
        }
    }

    func cancel() {
        pending?.cancel()
        pending = nil
        revision = UUID()
        busy = false
        status = ""
    }

    func search() {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        cancel()
        hits = []; lastSearch = ""; retry = false; fullOnly = false; newest = false
        recent = Array(([text] + recent.filter { $0 != text }).prefix(10))
        UserDefaults.standard.set(recent,forKey:"Literature.history")
        run("正在查找论文…") {
            let items:[LiteratureItem]
            do { items = try await Literature.search(text) }
            catch { try Task.checkCancellation(); self.retry = true; throw error }
            try Task.checkCancellation()
            self.hits = items
            self.lastSearch = text
            self.unseen = []
            if let seen = self.saved.tracked[text] {
                let ids = Set(items.map(\.id))
                self.unseen = ids.subtracting(seen)
                var next = self.saved
                next.tracked[text] = seen.union(ids)
                self.persist(next)
                self.status = "本次返回 \(items.count) 篇 · 新出现 \(self.unseen.count) 篇"
                return
            }
            self.status = items.isEmpty ? "没有匹配结果，请换一个检索词。" : "\(items.count) 条结果"
        }
    }

    private func snapshot() async throws -> [LiteratureItem] {
        let folder = directory
        return try await ZoteroCatalog.sync(folder)
    }

    func select(_ target: Tab) {
        if tab != target { cancel(); filter = ""; tab = target }
        if target == .zotero { refresh() }
        else if target == .online && !hits.isEmpty { status = "\(hits.count) 条结果" }
    }

    func refresh() {
        run("正在读取本机 Zotero…") {
            let result = try await self.snapshot()
            try Task.checkCancellation()
            self.records = result
            self.status = "已同步 \(result.count) 条题录 · \(result.filter { $0.attachment != nil }.count) 条有本地 PDF"
        }
    }

    func chooseDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "使用此数据目录"
        if panel.runModal() == .OK, let folder = panel.url {
            UserDefaults.standard.set(folder.path, forKey: "Literature.ZoteroData")
            records = []
            refresh()
        }
    }

    func hasFile(_ item: LiteratureItem) -> Bool {
        item.attachment != nil || Literature.cached(item, in: cache) != nil
    }

    func open(_ item: LiteratureItem) {
        run("正在准备全文…") {
            let url = try await Literature.acquire(item, in: self.cache)
            try Task.checkCancellation()
            self.status = "已打开全文"
            self.onRead?(url)
        }
    }

    func save(_ item: LiteratureItem) {
        run("正在保存题录…") {
            let records = try await self.snapshot()
            try Task.checkCancellation()
            if ZoteroCatalog.contains(item, in: records) {
                self.status = "Zotero 已有这条题录"
                return
            }
            try await ZoteroCatalog.save(item)
            try Task.checkCancellation()
            self.status = "题录已存入 Zotero 当前选中的文献库"
        }
    }
}

struct LiteratureView: View {
    @AppStorage("FolioStill") private var still=false
    @Environment(\.accessibilityReduceMotion) private var reduce
    @ObservedObject var browser: LiteratureBrowser
    @FocusState private var typing:Bool
    private var online:Bool { browser.tab == .online }
    private let gold = Color(nsColor:Folio.accent)
    var body: some View {
        SwiftUI.VStack(spacing:16) {
            HStack(spacing:2) {
                ForEach(LiteratureBrowser.Tab.allCases,id:\.self) { t in
                    Button { browser.select(t); typing = true } label:{
                        Label(t.rawValue,systemImage:t == .online ? "globe":t == .favorites ? "bookmark":"books.vertical")
                            .font(.system(size:14,weight:.medium)).padding(.horizontal,20).frame(height:38)
                            .background(browser.tab == t ? Color(nsColor:Folio.glow).opacity(0.19):.clear,in:Capsule())
                            .foregroundStyle(browser.tab == t ? gold:Color.primary).contentShape(Capsule())
                    }
                }
            }.padding(4).floatingGlass()
            HStack(spacing:12) {
                Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
                TextField(online ? "论文标题、主题或 DOI":"筛选标题、作者或 DOI", text:online ? $browser.query:$browser.filter)
                    .textFieldStyle(.plain).focused($typing).onSubmit { if online { browser.search() } }
                if online {
                    if !browser.query.isEmpty {
                        Button { browser.cancel(); browser.query = ""; browser.hits = []; browser.lastSearch = ""; browser.retry = false; typing = true } label:{ Image(systemName:"xmark.circle.fill").foregroundStyle(.secondary) }.help("清除搜索")
                    }
                    Button { browser.search() } label:{ Image(systemName:"arrow.right").foregroundStyle(.black).frame(width:36,height:36).background(Color(nsColor:Folio.glow),in:Circle()) }.help("检索")
                } else if browser.tab == .zotero {
                    Button("同步",action:browser.refresh).disabled(browser.busy)
                    Button("数据目录…",action:browser.chooseDirectory).disabled(browser.busy)
                }
            }.font(.system(size:17)).padding(.leading,20).padding(.trailing,10).frame(height:56).frost(28)
            if browser.busy || !browser.status.isEmpty || (online && !browser.lastSearch.isEmpty) {
                HStack(spacing:14) {
                    if browser.busy { ProgressView().controlSize(.small); Button("取消",action:browser.cancel) }
                    Text(browser.status).foregroundStyle(.secondary).textSelection(.enabled)
                    Spacer()
                    if online && browser.retry { Button("重试",action:browser.search).foregroundStyle(gold) }
                    if online && !browser.lastSearch.isEmpty {
                        Button(browser.fullOnly ? "✓ 有全文":"有全文") { browser.fullOnly.toggle() }
                        Button(browser.newest ? "✓ 最新优先":"最新优先") { browser.newest.toggle() }
                        Button(browser.topics.contains(browser.lastSearch) ? "取消追踪":"追踪主题",action:browser.toggleTracking).foregroundStyle(gold).help(browser.lastSearch).disabled(browser.busy)
                    }
                }.padding(.horizontal,14)
            }
            ScrollView(showsIndicators: false) {
                LazyVStack(alignment:.leading,spacing:12) {
                    if online && browser.hits.isEmpty {
                        if !browser.busy {
                            history("追踪的主题",browser.topics)
                            history("最近搜索",browser.recent)
                            Text("检索 arXiv、OpenAlex 和 Crossref。可直接阅读有开放全文的论文。").foregroundStyle(.secondary).padding(18)
                        }
                    } else if browser.rows.isEmpty {
                        Text(browser.fullOnly ? "未找到可直接阅读的全文，点击「有全文」取消筛选。":browser.tab == .favorites ? "点论文旁的书签，收藏的文章会保存在本机。":"未找到匹配的文献").padding(22).foregroundStyle(.secondary)
                    } else { ForEach(browser.rows) { item in result(item) } }
                }.padding(.horizontal,4).padding(.bottom,20)
            }.id(browser.lastSearch + browser.tab.rawValue)
        }.padding(.horizontal,20).frame(maxWidth:920).frame(maxWidth:.infinity,maxHeight:.infinity)
            .buttonStyle(.plain).tint(gold).onAppear { typing = true }
    }
    @ViewBuilder private func history(_ title:String,_ terms:[String]) -> some View {
        if !terms.isEmpty {
            SwiftUI.VStack(spacing:0) {
                HStack { Text(title).font(.headline); Spacer(); if title == "最近搜索" { Button("清空",action:browser.clearRecent).foregroundStyle(.secondary) } }.padding(.vertical,12)
                ForEach(terms,id:\.self) { q in
                    Button { browser.query = q; browser.search() } label:{
                        HStack { Image(systemName:"clock").foregroundStyle(.secondary); Text(q); Spacer(); Image(systemName:"arrow.up.left") }.padding(.vertical,10).contentShape(Rectangle())
                    }
                }
            }.padding(.horizontal,20).padding(.vertical,6).frost()
        }
    }
    private func result(_ i:LiteratureItem)->some View {
        let local = browser.hasFile(i)
        return SwiftUI.VStack(alignment:.leading,spacing:10) {
            HStack(alignment:.top) {
                SwiftUI.VStack(alignment:.leading,spacing:6) {
                    Text(i.title).font(.system(size:19,weight:.semibold)).textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
                    Text(i.citation).foregroundStyle(.secondary).textSelection(.enabled)
                }
                Spacer()
                Button { browser.toggleFavorite(i) } label:{ ZStack {
                    Image(systemName:"bookmark").opacity(browser.favorite(i) ? 0:1)
                    if browser.favorite(i) {Image(systemName:"bookmark.fill").transition(.move(edge:.top).combined(with:.opacity))}
                }.font(.title3).frame(width:36,height:36).clipped().animation(still || reduce ? nil:.spring(response:0.4,dampingFraction:0.62),value:browser.favorite(i)) }.foregroundStyle(gold).help("收藏或取消收藏")
            }
            HStack(spacing:18) {
                if online && browser.unseen.contains(i.id) { Text("新出现").foregroundStyle(.green) }
                if local || !i.pdfs.isEmpty {
                    Button { browser.open(i) } label:{ Label(local ? "继续阅读":"获取全文",systemImage:"book").font(.headline).padding(.horizontal,16).frame(height:34).background(Color(nsColor:Folio.glow),in:Capsule()).foregroundStyle(.black) }
                }
                if let url = i.source { Link(destination:url) { Label(i.id.hasPrefix("arXiv:") ? "arXiv":"来源",systemImage:"arrow.up.right") } }
                if browser.tab != .zotero { Button("存入 Zotero") { browser.save(i) } }
                Spacer()
                Text(i.doi).lineLimit(1).foregroundStyle(.secondary).textSelection(.enabled)
            }.disabled(browser.busy)
        }.padding(20).frost(22)
    }
}

@MainActor
final class LiteratureWindow: NSWindowController, NSWindowDelegate {
    let browser:LiteratureBrowser
    init(browser:LiteratureBrowser, onOpen: @escaping (URL) -> Void) {
        self.browser = browser
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 810, height: 580),
                              styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        super.init(window: window)
        window.delegate = self
        window.minSize = NSSize(width:640,height:460)
        window.title = "查文献与 Zotero"
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView:LiteratureView(browser:browser).padding(.vertical,20).background(StudySky()))
        window.center()
        browser.onRead = { [weak window] url in window?.orderOut(nil); onOpen(url) }
    }
    func windowWillClose(_ notification: Notification) { browser.cancel() }
    required init?(coder: NSCoder) { fatalError() }
}
