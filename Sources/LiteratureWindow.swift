import SwiftUI
import AppKit

@MainActor
final class LiteratureBrowser: ObservableObject {
    enum Tab: String, CaseIterable { case online = "在线检索", zotero = "Zotero 文献库" }
    @Published var tab = Tab.online
    @Published var query = ""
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
        guard tab == .zotero else { return hits }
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
        run("正在检索 OpenAlex…") {
            let items = try await Literature.search(text)
            try Task.checkCancellation()
            self.hits = items
            self.status = items.isEmpty ? "没有匹配结果，请换一个检索词。" : "OpenAlex · \(items.count) 条结果"
        }
    }

    private func snapshot() async throws -> [LiteratureItem] {
        let folder = directory
        return try await ZoteroCatalog.sync(folder)
    }

    func select(_ target: Tab) {
        if tab != target { cancel(); tab = target }
        if target == .zotero { refresh() }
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
    @ObservedObject var browser: LiteratureBrowser
    var body: some View {
        SwiftUI.VStack(alignment: .leading, spacing: 14) {
            Picker("来源", selection: Binding(get: { browser.tab }, set: { browser.select($0) })) {
                ForEach(LiteratureBrowser.Tab.allCases, id: \.self) { tab in Text(tab.rawValue).tag(tab) }
            }.pickerStyle(.segmented).labelsHidden()
            if browser.tab == .online {
                HStack {
                    TextField("输入论文标题或研究主题", text: $browser.query).onSubmit { browser.search() }
                    Button("检索", action: browser.search).disabled(browser.busy || browser.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            } else {
                HStack {
                    TextField("筛选标题、作者或 DOI", text: $browser.filter)
                    Button("刷新同步", action: browser.refresh)
                    Button("数据目录…", action: browser.chooseDirectory)
                }.disabled(browser.busy)
            }
            List(browser.rows) { item in
                SwiftUI.VStack(alignment: .leading, spacing: 5) {
                    Text(item.title).font(.headline).textSelection(.enabled)
                    if !item.citation.isEmpty { Text(item.citation).font(.caption).foregroundColor(.secondary) }
                    HStack {
                        if browser.hasFile(item) {
                            Button("阅读本地 PDF") { browser.open(item) }
                        } else if !item.pdfs.isEmpty {
                            Button("获取全文并阅读") { browser.open(item) }
                        } else { Text("暂无可直接读取的 PDF").font(.caption).foregroundColor(.secondary) }
                        if let url = item.source { Link("来源页", destination: url) }
                        if browser.tab == .online { Button("存入 Zotero 题录") { browser.save(item) } }
                    }.buttonStyle(.bordered).controlSize(.small).disabled(browser.busy)
                }.padding(.vertical, 6)
            }
            HStack {
                if browser.busy { ProgressView().controlSize(.small) }
                Text(browser.status).foregroundColor(.secondary).font(.callout).textSelection(.enabled)
            }.frame(minHeight: 20)
        }
        .padding(18)
        .frame(minWidth: 580, minHeight: 380)
    }
}

@MainActor
final class LiteratureWindow: NSWindowController, NSWindowDelegate {
    let browser = LiteratureBrowser()
    init(onOpen: @escaping (URL) -> Void) {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 810, height: 580),
                              styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        super.init(window: window)
        window.delegate = self
        window.title = "查文献与 Zotero"
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: LiteratureView(browser: browser))
        window.center()
        browser.onRead = { [weak window] url in window?.orderOut(nil); onOpen(url) }
    }
    func windowWillClose(_ notification: Notification) { browser.cancel() }
    required init?(coder: NSCoder) { fatalError() }
}
