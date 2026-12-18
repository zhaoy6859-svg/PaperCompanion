import AppKit

import SwiftUI

@MainActor private final class ShelfDraft:ObservableObject {
    @Published var name = ""
}
private struct ShelfForm:View {
    @ObservedObject var draft:ShelfDraft
    let title:String
    let confirm:String
    let finish:(Bool)->Void
    @FocusState private var focused:Bool
    var body:some View {
        ZStack(alignment:.bottom) {
            ReadingLandscape(fraction:0)
            SwiftUI.VStack(alignment:.leading,spacing:14) {
                HStack {
                    Text(title).font(.system(size:26,weight:.bold))
                    Spacer()
                    Button {finish(false)} label:{Image(systemName:"xmark").frame(width:34,height:34)}.floatingGlass().keyboardShortcut(.cancelAction)
                }
                HStack {
                    Image(systemName:"folder").foregroundStyle(Color(nsColor:Folio.accent))
                    TextField("书架名称",text:$draft.name).focused($focused).textFieldStyle(.plain)
                }.padding(.horizontal,16).frame(height:46).background(Color(nsColor:Folio.page).opacity(0.8),in:Capsule())
                Button {finish(true)} label:{
                    Text(confirm).font(.system(size:16,weight:.semibold)).frame(maxWidth:.infinity,minHeight:44).background(Color(nsColor:Folio.glow),in:Capsule()).foregroundStyle(.black)
                }.disabled(draft.name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty).keyboardShortcut(.defaultAction)
            }.padding(21).frost(26).padding(18)
        }.frame(width:420,height:386).ignoresSafeArea().buttonStyle(.plain).onAppear { focused = true }
    }
}

@MainActor func promptShelfText(title:String,confirm:String,value:String = "") -> String? {
    let draft = ShelfDraft()
    draft.name = value
    let panel = NSPanel(contentRect:NSRect(x:0,y:0,width:420,height:386),styleMask:[.titled,.fullSizeContentView],backing:.buffered,defer:false)
    panel.titlebarAppearsTransparent = true
    panel.isReleasedWhenClosed = false
    panel.contentView = NSHostingView(rootView:ShelfForm(draft:draft,title:title,confirm:confirm) { ok in NSApp.stopModal(withCode:ok ? .OK:.cancel) })
    (panel.contentView as? NSHostingView<ShelfForm>)?.sizingOptions = []
    panel.setFrame(NSRect(x:0,y:0,width:420,height:386),display:false)
    panel.center()
    defer {panel.orderOut(nil)}
    guard NSApp.runModal(for:panel) == .OK else {return nil}
    let name = draft.name.trimmingCharacters(in:.whitespacesAndNewlines)
    return name.isEmpty ? nil:name
}

enum StudyRoute: String, CaseIterable {
    case reading = "阅读", library = "书房", research = "研究"
    var symbol: String {
        switch self { case .reading: return "book.fill"; case .library: return "books.vertical.fill"; case .research: return "point.3.connected.trianglepath.dotted" }
    }
}

@MainActor final class StudyState: ObservableObject {
    weak var owner: LibraryHomeView?
    enum Detail { case literature, review }
    @Published var detail: Detail?
    let browser = LiteratureBrowser()
    let review = ReviewModel()
    var onEvidence:((URL,Int,String)->Void)?
    lazy var studio:StudioSession = {let s=StudioSession();s.home=self;return s}()
    @Published var hovering:UUID?
    @Published var volumeID=""
    @Published var spatial = (UserDefaults.standard.object(forKey:"FolioSpatial") as? Bool) ?? true {
        didSet { UserDefaults.standard.set(spatial,forKey:"FolioSpatial") }
    }
    @Published var grid = UserDefaults.standard.bool(forKey:"FolioGrid") { didSet {UserDefaults.standard.set(grid,forKey:"FolioGrid")} }
    @Published var foreground = true
    @Published var visible = true
    @Published var route = StudyRoute.reading
    @Published var index = ShelfIndex()
    @Published var query = ""
    @Published var searching = false
    @Published var filter = ShelfFilter.all
    @Published var notice = ""
    @Published var records: [ReviewRecord] = []
    func reload() {
        let value = ShelfStore.loadMerged()
        if case let .collection(id) = filter, !value.collections.contains(where: { $0.id == id }) { filter = .all }
        index = value
        if let data = try? Data(contentsOf: Store.root.appendingPathComponent("reviews.json")) {
            records = (try? JSONDecoder().decode([ReviewRecord].self, from:data)) ?? []
        }
        owner?.onStatus?("", value.papers.isEmpty)
    }
    func go(_ target: StudyRoute) {
        detail = nil
        searching = false
        query = ""
        route = target
        if target == .research { reload() }
    }
    func search(_ value: String = "") { detail = nil; route = .library; filter = .all; query = value; searching = true }
    func open(_ paper: ShelfPaper) {
        let url = URL(fileURLWithPath:paper.path)
        if paper.fileExists { owner?.onOpenPaper?(url) } else { owner?.onRelocate?(url) }
    }
    @Published var filed = ""
    func file(_ p:ShelfPaper, in shelf:ShelfCollection, included:Bool) {
        guard ShelfStore.setMembership(path:p.path,collection:shelf.id,included:included) else {
            notice = "书架更新失败，请检查存储空间或重新打开书房。";reload();return
        }
        reload()
        filed = (included ? "已加入":"已移出") + "「" + shelf.name + "」"
        let text = filed
        DispatchQueue.main.asyncAfter(deadline:.now()+2.4) { [weak self] in if self?.filed == text {self?.filed = ""} }
    }
    func edit(_ shelf: ShelfCollection? = nil, adding paper:ShelfPaper? = nil) {
        guard let name = promptShelfText(title:shelf == nil ? "新建书架" : "重命名书架", confirm:"保存", value:shelf?.name ?? "") else { return }
        if let shelf {
            if !ShelfStore.renameCollection(id:shelf.id,to:name) { notice = "已有同名书架" }
        } else if let created = ShelfStore.createCollection(named:name) {
            if let paper {file(paper,in:created,included:true)}
            query = "";filter = .collection(created.id)
        }
        else { notice = "已有同名书架" }
        reload()
    }
    func remove(_ shelf: ShelfCollection) {
        let alert = NSAlert()
        alert.messageText = "删除书架「" + shelf.name + "」？"
        alert.informativeText = "论文将保留在书房。"
        alert.addButton(withTitle:"删除")
        alert.addButton(withTitle:"取消")
        if alert.runModal() == .alertFirstButtonReturn { ShelfStore.deleteCollection(id:shelf.id); reload() }
    }
}

final class LibraryHomeView: NSView {
    var onOpen: (() -> Void)?
    var onResume: (() -> Void)?
    var onOpenPaper: ((URL) -> Void)?
    var onImportFolder: (() -> Void)?
    var onImportZotero: (() -> Void)?
    var onRelocate: ((URL) -> Void)?
    var onStatus: ((String, Bool) -> Void)?
    var onCommand: ((String) -> Void)?
    var onRecord: ((ReviewRecord) -> Void)?
    weak var cardReference:NSView?
    let model = StudyState()
    override init(frame: NSRect) {
        super.init(frame:frame)
        model.owner = self
        let host = NSHostingView(rootView: StudyHome(model:model))
        host.sizingOptions = []
        host.translatesAutoresizingMaskIntoConstraints = false
        addSubview(host)
        NSLayoutConstraint.activate([host.topAnchor.constraint(equalTo:topAnchor), host.bottomAnchor.constraint(equalTo:bottomAnchor), host.leadingAnchor.constraint(equalTo:leadingAnchor), host.trailingAnchor.constraint(equalTo:trailingAnchor)])
    }
    required init?(coder:NSCoder) { fatalError() }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        let center=NotificationCenter.default
        center.removeObserver(self,name:NSWindow.didChangeOcclusionStateNotification,object:nil)
        center.removeObserver(self,name:NSWindow.didBecomeKeyNotification,object:nil)
        center.removeObserver(self,name:NSWindow.didResignKeyNotification,object:nil)
        if let window {
            for event in [NSWindow.didChangeOcclusionStateNotification,NSWindow.didBecomeKeyNotification,NSWindow.didResignKeyNotification] {
                center.addObserver(self,selector:#selector(checkVisibility),name:event,object:window)
            }
        }
        checkVisibility()
    }
    @objc private func checkVisibility() {
        model.foreground=window?.isKeyWindow == true && window?.occlusionState.contains(.visible) == true
    }
    func focusSearch() { model.search() }
    func debugSetSearch(_ text:String) { model.search(text) }
    func reload() { model.reload() }
}

struct ReadingLandscape: View {
    let fraction: Double
    @Environment(\.colorScheme) var scheme
    var body: some View {
        Canvas { c,s in
            let w = s.width, h = s.height
            let dark = scheme == .dark
            let center = CGPoint(x:w*0.79,y:h*0.33)
            c.fill(Path(CGRect(origin:.zero,size:s)),with:.linearGradient(Gradient(colors:[Color(nsColor:Folio.mist),Color(nsColor:Folio.canvas)]),startPoint:.zero,endPoint:CGPoint(x:0,y:h)))
            c.fill(Path(CGRect(origin:.zero,size:s)),with:.radialGradient(Gradient(colors:[Color(nsColor:Folio.glow).opacity(dark ? 0.42:0.72),.clear]),center:center,startRadius:0,endRadius:w*0.48))
            let sun = min(17,h*0.19)
            let sunX = h > 200 ? w*0.48 : center.x
            c.fill(Path(ellipseIn:CGRect(x:sunX-sun,y:center.y-sun,width:2*sun,height:2*sun)),with:.color(.white.opacity(0.91)))
            for i in 0..<4 {
                var ridge = Path()
                ridge.move(to:CGPoint(x:0,y:h))
                for x in stride(from:CGFloat(0),through:w+2,by:2) {
                    let t = x/w
                    let k = CGFloat(i)
                    let wave = sin(7*t+2*k)*0.045 + cos(12*t+k)*0.017 + sin(29*t+k)*0.009
                    ridge.addLine(to:CGPoint(x:x,y:h*(0.48+k*0.075+wave)))
                }
                ridge.addLine(to:CGPoint(x:w,y:h))
                ridge.closeSubpath()
                c.fill(ridge,with:.color(Color(red:0.38,green:0.49,blue:0.51).opacity(0.12+Double(i)*0.045)))
            }
            let lineY = h*0.41
            guard fraction > 0 else { return }
            let pad:CGFloat = 30
            let position = pad + (w-2*pad)*fraction
            func line(_ x:CGFloat,_ end:CGFloat,_ color:Color,_ dashed:Bool) {
                var path = Path()
                path.move(to:CGPoint(x:x,y:lineY)); path.addLine(to:CGPoint(x:end,y:lineY))
                c.stroke(path,with:.color(color),style:StrokeStyle(lineWidth:2,lineCap:.round,dash:dashed ? [1,6]:[]))
            }
            line(pad,position,Color(nsColor:Folio.accent),false)
            line(position,w-pad,Color.secondary.opacity(0.48),true)
            for r:CGFloat in [12,7,5] {
                c.fill(Path(ellipseIn:CGRect(x:position-r,y:lineY-r,width:2*r,height:2*r)),with:.color(r==12 ? Color(nsColor:Folio.glow).opacity(0.44) : r==7 ? .white : Color(nsColor:Folio.accent)))
            }
        }
    }
}

private struct CardReference:NSViewRepresentable {
    let model:StudyState
    func makeNSView(context:Context)->NSView {
        let view=NSView()
        model.owner?.cardReference=view
        return view
    }
    func updateNSView(_ view:NSView,context:Context) {}
}

private struct StudyHome: View {
    @ObservedObject var model: StudyState
    @FocusState private var typing: Bool
    @AppStorage("FolioStill") private var still = false
    @Environment(\.accessibilityReduceMotion) var reduce
    private let amber = Color(nsColor:Folio.accent)
    private var papers: [ShelfPaper] { ShelfStore.query(model.index.papers,text:"",filter:.all) }
    private var current: ShelfPaper? { papers.first { $0.fileExists } }
    private func send(_ key:String) { model.owner?.onCommand?(key) }
    private func circle(_ icon:String,_ label:String,_ action:@escaping ()->Void) -> some View {
        Button(action:action) { Image(systemName:icon).font(.system(size:18,weight:.medium)).frame(width:44,height:44).contentShape(Circle()) }
            .floatingGlass().help(label).accessibilityLabel(label)
    }
    var body: some View {
        GeometryReader { proxy in
            ZStack {
                StudySky()
                if let detail = model.detail {
                    detailPage(detail)
                } else {
                SwiftUI.VStack(spacing:0) {
                    top.padding(.bottom,20)
                    Group {
                        switch model.route {
                        case .reading: dashboard
                        case .library: library
                        case .research: research
                        }
                    }.id(model.route).transition(.opacity)
                    .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.top)
                    dock.padding(.top,24)
                }
                .frame(maxWidth:1110).padding(.horizontal,proxy.size.width<820 ? 22:54)
                .padding(.top,proxy.size.height<650 ? 38:48).padding(.bottom,22)
                }
            }
        }.foregroundStyle(Color(nsColor:Folio.ink)).buttonStyle(.plain)
        .animation(reduce || still ? nil:.easeInOut(duration:0.2),value:model.detail)
        .tint(amber).animation(reduce || still ? nil:.easeInOut(duration:0.2),value:model.route)
        .alert(model.notice,isPresented:Binding(get:{!model.notice.isEmpty},set:{if !$0 {model.notice=""}})) { Button("好") { model.notice="" } }
    }
    private func detailPage(_ detail: StudyState.Detail) -> some View {
        SwiftUI.VStack(spacing:16) {
            HStack {
                Button { model.detail = nil; model.reload() } label:{
                    Label(model.route.rawValue,systemImage:"chevron.left").font(.system(size:15,weight:.medium)).padding(.horizontal,18).frame(height:42)
                }.floatingGlass().keyboardShortcut(.cancelAction)
                Spacer()
                Text(detail == .literature ? "查找文献":"多篇研读").font(.system(size:22,weight:.bold))
                Spacer()
                Color.clear.frame(width:170,height:1)
            }.padding(.leading,74)
            Group {
                if detail == .literature { LiteratureView(browser:model.browser) }
                else { ReviewView(model:model.review) }
            }.buttonStyle(.automatic)
        }.padding(.horizontal,24).padding(.top,12).padding(.bottom,22)
    }
    private func greeting(_ now:Date)->(String,String) {
        let h = LivingLandscape.hour(now)
        let day = Calendar.current.ordinality(of:.day,in:.year,for:now) ?? 1
        let words:(String,[String])
        switch h {
        case 5..<11: words = ("早上好",["晨光落在书页上，新的问题也醒了。","今天的第一行，或许是明天的序言。","好奇心比晨光更早抵达远方。"])
        case 11..<14: words = ("午安",["在两行字之间，留一点阳光给自己。","让思绪散个步，答案有时会跟上来。","把脚步放慢，才听得见自己的疑问。"])
        case 14..<18: words = ("下午好",["读得慢一点，才看得见两件事之间的桥。","理解一片叶子，也在靠近整座森林。","有些路，读到一半才知道通向哪里。"])
        case 18..<23: words = ("晚上好",["窗外渐暗，心里有一盏灯慢慢亮起来。","一页读完，世界又多了一个看法。","山影渐长，白日里的疑问也有了轮廓。"])
        default: words = ("夜深了",["书签替你记得路，安心把余下的交给明天。","让今天的问题，在梦里长一会儿。","星光走了很远，抵达也不必着急。"])
        }
        return (words.0,words.1[day % words.1.count])
    }
    private var top:some View {
        HStack(spacing:12) {
            TimelineView(.everyMinute) { time in
                let phrase = greeting(time.date)
                SwiftUI.VStack(alignment:.leading,spacing:5) {
                    HStack(alignment:.firstTextBaseline,spacing:14) {
                        Text(model.route == .reading ? phrase.0:model.route == .research ? "研究工作台":model.route.rawValue).font(.system(size:32,weight:.bold))
                        if model.route == .research { Text("Research Studio").font(.system(size:18,design:.serif).italic()).foregroundStyle(.secondary) } else {Text(time.date,format:.dateTime.month().day().weekday(.wide).locale(Locale(identifier:"zh_CN"))).font(.system(size:14,weight:.medium)).foregroundStyle(.secondary) }
                    }
                    if model.route == .reading {
                        Text(phrase.1).font(.system(size:16,design:.serif)).foregroundStyle(.secondary)
                    }
                }
            }
            Spacer()
            if model.route == .reading {
                SwiftUI.VStack(alignment:.trailing,spacing:4) {
                    Text("Foliara").font(.system(size:19,weight:.semibold))
                    Text("Read deeply. Think freely.").font(.system(size:15,design:.serif).italic())
                    Text("静心阅读，自由思考。").font(.system(size:12)).foregroundStyle(.secondary)
                }.padding(.trailing,10)
            }
            if model.route == .research {
                Menu {
                    Button("在线检索"){send("discover")}
                    Button("文献收藏"){send("favorites")}
                    Button("Zotero"){model.owner?.onImportZotero?()}
                    Button("书房对话"){send("lounge")}
                    Button("多篇研读"){send("review")}
                    ForEach(model.records) { record in Button(record.question){model.owner?.onRecord?(record)} }
                } label:{Label("文献工具",systemImage:"books.vertical")}.fixedSize().menuStyle(.borderlessButton)
            }
            circle("plus","打开 PDF") { model.owner?.onOpen?() }
            circle("gearshape","设置") { send("settings") }
        }
    }
    private var dock:some View {
        HStack(spacing:12) {
            HStack(spacing:1) {
                ForEach(StudyRoute.allCases,id:\.self) { route in
                    let active = model.route == route
                    Button { model.go(route) } label:{
                        SwiftUI.VStack(spacing:3) {
                            Image(systemName:route.symbol).font(.system(size:19,weight:.medium)).frame(height:22)
                            Text(route.rawValue).font(.system(size:11,weight:.semibold))
                        }.frame(width:92,height:50).foregroundStyle(active ? amber:Color(nsColor:Folio.ink))
                        .background(active ? Color(nsColor:Folio.glow).opacity(0.19):.clear,in:Capsule()).contentShape(Capsule())
                    }
                }
            }.padding(5).floatingGlass()
            Button { model.search(); typing = true } label:{ Image(systemName:"magnifyingglass").font(.system(size:21,weight:.medium)).frame(width:58,height:58).contentShape(Circle()) }
                .floatingGlass().help("搜索书房 ⌘F").accessibilityLabel("搜索书房")
        }
    }
    private var dashboard: some View {
        GeometryReader { g in
            HStack(spacing:22) {
                hero(compact:g.size.height<385).frame(width:g.size.width*0.48)
                SwiftUI.VStack(spacing:16) {
                    HStack(spacing:14) {
                        stat("论文",papers.count,"篇",.all)
                        stat("划线",papers.reduce(0){$0+$1.highlightCount},"条",.highlighted)
                        stat("提问",papers.reduce(0){$0+$1.threadCount},"次",.asked)
                    }
                    SwiftUI.VStack(spacing:8) {
                        HStack {
                            Text("最近阅读").font(.system(size:19,weight:.semibold))
                            Spacer()
                            Button("查看全部  ›") {model.filter = .all; model.go(.library)}.foregroundStyle(.secondary)
                        }.padding(.horizontal,20).padding(.top,18)
                        if papers.isEmpty {
                            actionRow("folder","导入文件夹","保留 PDF 原位置"){ model.owner?.onImportFolder?() }
                            actionRow("magnifyingglass","查找文献","搜索标题、作者或研究主题"){send("discover")}
                            Spacer()
                        } else { rows(Array(papers.prefix(12))) }
                    }.frost()
                }
            }.frame(height:g.size.height)
        }
    }
    private func hero(compact:Bool)->some View {
        let paper = current
        let count = paper?.pageCount ?? 0
        let page = min(count,(paper?.lastPage ?? 0)+1)
        return ZStack {
            LivingLandscape(fraction:Double(page)/Double(max(1,count)),visible:model.visible && model.foreground)
            SwiftUI.VStack(alignment:.leading,spacing:0) {
                Text(count>0 ? "上次读到" : "Foliara").font(.system(size:16,weight:.medium)).foregroundStyle(.secondary)
                if count>0 {
                    HStack(alignment:.firstTextBaseline,spacing:8) {
                        Text("\(page)").font(.system(size:compact ? 54:74,weight:.medium))
                        Text("/ \(count) 页").font(.system(size:compact ? 21:27,weight:.medium)).foregroundStyle(.secondary)
                    }.lineLimit(1).minimumScaleFactor(0.48).frame(maxWidth:compact ? 142:190,alignment:.leading)
                } else { Text("开始阅读").font(.system(size:compact ? 29:35,weight:.semibold)).padding(.top,10) }
                Spacer(minLength:8)
                SwiftUI.VStack(alignment:.leading,spacing:14) {
                    Text(paper?.title ?? "打开第一篇论文").font(.system(size:compact ? 17:21,weight:.semibold)).lineLimit(compact ? 2:3).fixedSize(horizontal:false,vertical:true)
                    if paper == nil { Text("拖入 PDF，或从书房导入文件夹。").foregroundStyle(.secondary) }
                    Button {
                        if let paper { model.open(paper) } else {model.owner?.onOpen?()}
                    } label:{
                        Label(count>0 ? "继续阅读":"打开论文",systemImage:"book.fill").font(.system(size:16,weight:.semibold))
                        .frame(maxWidth:.infinity,minHeight:46).background(Color(nsColor:Folio.glow),in:Capsule()).foregroundStyle(.black)
                    }
                }.foregroundStyle(Color(nsColor:Folio.ink)).padding(compact ? 12:18).frost(24)
            }.padding(18).padding(.top,8).foregroundStyle((LivingLandscape.hour(Date()) < 5 || LivingLandscape.hour(Date()) >= 20) ? Color.white:Color(nsColor:Folio.ink))
        }.background(CardReference(model:model)).clipShape(RoundedRectangle(cornerRadius:28,style:.continuous)).shadow(color:.black.opacity(0.06),radius:15,y:6)
    }
    private func stat(_ label:String,_ value:Int,_ unit:String,_ filter:ShelfFilter) -> some View {
        Button { model.filter = filter; model.go(.library) } label:{
            SwiftUI.VStack(alignment:.leading,spacing:6) {
                Text(label).foregroundStyle(.secondary).font(.system(size:14,weight:.medium))
                HStack(alignment:.firstTextBaseline,spacing:4) {
                    Text("\(value)").font(.system(size:34,weight:.medium)).minimumScaleFactor(0.5).lineLimit(1)
                    Text(unit).font(.system(size:14)).foregroundStyle(.secondary)
                }
            }.padding(16).frame(maxWidth:.infinity,alignment:.leading).frost(24).contentShape(Rectangle())
        }
    }
    private var library:some View {
        SwiftUI.VStack(spacing:16) {
            HStack(spacing:16) {
                Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
                TextField("搜索标题、笔记和提问",text:$model.query).textFieldStyle(.plain).font(.system(size:16))
                    .focused($typing).onAppear { typing = model.searching }.onChange(of:model.searching){typing = $0}
                if !model.query.isEmpty { Button { model.query="" } label:{Image(systemName:"xmark.circle.fill")} }
                if !model.filed.isEmpty {Label(model.filed,systemImage:"checkmark.circle.fill").lineLimit(1).foregroundStyle(amber)}
                HStack(spacing:2) {
                    ForEach(0..<3,id:\.self) { i in
                        let active = model.spatial ? i==0:(model.grid ? i==1:i==2)
                        Button {
                            model.spatial = i==0
                            if i>0 {model.grid = i==1}
                        } label:{
                            Image(systemName:["cube","square.grid.2x2","list.bullet"][i]).frame(width:34,height:32)
                                .background(active ? amber.opacity(0.18):.clear,in:Capsule())
                                .foregroundStyle(active ? amber:Color.secondary)
                        }.help(["立体书房","论文封面","列表"][i])
                    }
                }
                Menu("导入") {
                    Button("打开 PDF"){model.owner?.onOpen?()}
                    Button("导入文件夹"){model.owner?.onImportFolder?()}
                    Button("Zotero 文献库"){model.owner?.onImportZotero?()}
                }.menuStyle(.borderlessButton).tint(Color(nsColor:Folio.accent)).fixedSize()
            }.padding(.horizontal,20).frame(height:52).frost()
            HStack(spacing:16) {
                ScrollView(showsIndicators: false) {
                    SwiftUI.VStack(alignment:.leading,spacing:3) {
                        filterRow("全部论文","books.vertical",.all)
                        filterRow("有笔记","pencil.line",.noted)
                        filterRow("有划线","highlighter",.highlighted)
                        filterRow("有提问","bubble.left",.asked)
                        Divider().padding(8)
                        ForEach(model.index.collections) { item in
                            filterRow(item.name+"  "+String(papers.filter{$0.collectionIDs.contains(item.id)}.count),"folder",.collection(item.id))
                            .scaleEffect(model.hovering == item.id && FolioMotion.active ? 1.06:1)
                            .rotation3DEffect(.degrees(model.hovering == item.id && FolioMotion.active ? -12:0),axis:(1,0,0))
                            .background(model.hovering == item.id ? amber.opacity(0.21):.clear,in:Capsule())
                            .animation(FolioMotion.active ? .spring(response:0.28):nil,value:model.hovering)
                            .dropDestination(for:String.self) { ids,_ in
                                let chosen = papers.filter { ids.contains("paper:"+$0.id) }
                                for p in chosen { model.file(p,in:item,included:true) }
                                return !chosen.isEmpty
                            } isTargeted: { over in
                                if over {model.hovering=item.id} else if model.hovering == item.id {model.hovering=nil}
                            }.contextMenu {
                                Button("重命名"){model.edit(item)}
                                Button("删除书架",role:.destructive){model.remove(item)}
                            }
                        }
                        Button {model.edit()} label:{Label("新建书架",systemImage:"plus").padding(12)}.foregroundStyle(amber)
                    }.padding(12)
                }.frame(width:208).frost()
                let items=ShelfStore.query(papers,text:model.query,filter:model.filter)
                if model.spatial && !items.isEmpty { gallery(items) }
                else {rows(items).frost()}
            }
        }
    }
    private func gallery(_ items:[ShelfPaper])->some View {
        let index=items.firstIndex(where:{$0.id==model.volumeID}) ?? 0
        let p=items[index]
        let step:(Int)->Void = {delta in model.volumeID=items[(index+delta+items.count)%items.count].id}
        return SwiftUI.VStack(spacing:4) {
            ZStack {
                VolumeGallery(papers:items,current:p.id,choose:{ id in
                    if id==p.id {model.open(p)} else {model.volumeID=id}
                },advance:step)
                if items.count>1 {
                    HStack {
                        Button {step(-1)} label:{Image(systemName:"chevron.left").frame(width:36,height:36)}.floatingGlass().help("上一本")
                        Spacer()
                        Button {step(1)} label:{Image(systemName:"chevron.right").frame(width:36,height:36)}.floatingGlass().help("下一本")
                    }.padding(.horizontal,16)
                }
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
            HStack(spacing:14) {
                SwiftUI.VStack(alignment:.leading,spacing:5) {
                    Text(p.title).font(.system(size:16,weight:.semibold)).lineLimit(2)
                    Text(String(index+1)+" / "+String(items.count)+"   ·   "+meta(p)).foregroundStyle(.secondary).lineLimit(1)
                }.draggable("paper:"+p.id).help("拖动标题到左侧书架归类")
                Spacer(minLength:0)
                Menu {actions(p);Button("新建书架并加入…"){model.edit(adding:p)}} label:{Image(systemName:"ellipsis").frame(width:32,height:30)}.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                Button {model.open(p)} label:{
                    Text(p.fileExists ? "阅读":"定位").font(.system(size:15,weight:.semibold)).frame(width:76,height:40)
                        .background(Color(nsColor:Folio.glow),in:Capsule()).foregroundStyle(.black)
                }
            }.padding(15).frost(22).padding(12)
        }.background(StudySky()).clipShape(RoundedRectangle(cornerRadius:27,style:.continuous))
    }
    private func filterRow(_ label:String,_ icon:String,_ key:ShelfFilter) -> some View {
        Button {model.filter = key} label:{
            Label(label,systemImage:icon).font(.system(size:14,weight:.medium)).lineLimit(1).padding(12)
                .frame(maxWidth:.infinity,alignment:.leading).background(model.filter==key ? Color(nsColor:Folio.glow).opacity(0.19):.clear,in:Capsule()).contentShape(Rectangle())
        }
    }
    private func rows(_ items:[ShelfPaper]) -> some View {
        ScrollView(showsIndicators: false) {
            LazyVStack(spacing:0) {
                if case .collection(let id) = model.filter, let shelf = model.index.collections.first(where:{$0.id == id}) {
                    HStack {
                        Text(shelf.name).font(.title2.bold())
                        Spacer()
                        Menu("添加论文") {
                            ForEach(papers.filter{!$0.collectionIDs.contains(id)}) { p in
                                Button(p.title) {model.query = "";model.file(p,in:shelf,included:true)}
                            }
                        }.menuStyle(.borderlessButton).tint(Color(nsColor:Folio.accent)).fixedSize().disabled(papers.allSatisfy{$0.collectionIDs.contains(id)})
                    }.padding(20)
                }
                if items.isEmpty { Text("暂无符合条件的论文").foregroundStyle(.secondary).padding(34) }
                if model.route == .library && model.grid {
                    LazyVGrid(columns:[GridItem(.adaptive(minimum:154,maximum:202),spacing:24)],spacing:28) {
                        ForEach(items) { p in
                            Button {model.open(p)} label:{CoverTile(paper:p)}
                                .draggable("paper:"+p.id) { CoverTile(paper:p).frame(width:160).rotationEffect(.degrees(5)) }
                                .help(p.title).contextMenu {actions(p)}
                        }
                    }.padding(26)
                } else {
                ForEach(items) { p in
                    HStack(spacing:12) {
                        Button { model.open(p) } label:{
                            HStack(spacing:16) {
                                Image(systemName:p.fileExists ? "doc.text":"exclamationmark.triangle").font(.system(size:19)).frame(width:28)
                                    .foregroundStyle(p.id==items.first?.id ? amber:Color.secondary)
                                SwiftUI.VStack(alignment:.leading,spacing:5) {
                                    Text(p.title).font(.system(size:15,weight:.medium)).lineLimit(2)
                                    Text(meta(p)).font(.system(size:12)).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer(minLength:0)
                            }.contentShape(Rectangle())
                        }.help(p.path).draggable("paper:"+p.id)
                        Menu {
                            ForEach(model.index.collections) { shelf in
                                let member = p.collectionIDs.contains(shelf.id)
                                Button {model.file(p,in:shelf,included:!member)} label:{
                                    Label(shelf.name,systemImage:member ? "checkmark.circle.fill":"circle")
                                }
                            }
                            Divider()
                            Button("新建书架并加入…") {model.edit(adding:p)}
                        } label:{
                            Label("归类",systemImage:p.collectionIDs.isEmpty ? "folder.badge.plus":"folder.fill")
                        }.menuStyle(.borderlessButton).fixedSize().help("将论文加入或移出书架")
                        Menu { actions(p) } label:{Image(systemName:"ellipsis").frame(width:28,height:30)}.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    }.padding(.horizontal,20).padding(.vertical,14).contextMenu {actions(p)}
                    if p.id != items.last?.id { Divider().padding(.leading,62) }
                }
                }
            }.padding(.vertical,6)
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
    }
    private func meta(_ p:ShelfPaper)->String {
        if !p.fileExists {return "文件已移动，点此重新定位"}
        var values = [p.pageCount>0 ? "第 \(p.lastPage+1) / \(p.pageCount) 页":"未读"]
        if p.highlightCount>0 {values.append("\(p.highlightCount) 条划线")}
        if p.threadCount>0 {values.append("\(p.threadCount) 次提问")}
        if let raw=p.readingLevel, let level=ReadingLevel(rawValue:raw) {values.append(level.title)}
        values += model.index.collections.filter {p.collectionIDs.contains($0.id)}.map(\.name)
        return values.joined(separator:"  ·  ")
    }
    @ViewBuilder private func actions(_ p:ShelfPaper)->some View {
        Button(p.fileExists ? "打开":"重新定位…"){model.open(p)}
        if p.fileExists {Button("在访达中显示"){NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath:p.path)])}}
        Divider()
        ForEach(model.index.collections) { item in
            Button((p.collectionIDs.contains(item.id) ? "✓  ":"")+item.name){model.file(p,in:item,included:!p.collectionIDs.contains(item.id))}
        }
        Divider()
        Button("移出书房",role:.destructive){ShelfStore.removePaper(path:p.path);model.reload()}
    }
    private func actionRow(_ icon:String,_ name:String,_ sub:String,_ action:@escaping ()->Void) -> some View {
        Button(action:action) {
            HStack(spacing:16) {
                Image(systemName:icon).font(.system(size:20)).frame(width:28)
                SwiftUI.VStack(alignment:.leading,spacing:5) {
                    Text(name).font(.system(size:16,weight:.medium)).lineLimit(2)
                    Text(sub).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Image(systemName:"chevron.right").foregroundStyle(.tertiary)
            }.padding(.horizontal,20).padding(.vertical,15).contentShape(Rectangle())
        }
    }
    private var research:some View {
        StudioSurface(session:model.studio).clipShape(RoundedRectangle(cornerRadius:28,style:.continuous))
    }
}

@MainActor final class ReaderModes: ObservableObject {
    @Published var selected = -1
    @Published var focused = false
    @Published var page = 1
    @Published var total = 0
    @Published var zoom = "100%"
    @Published var jump = false
    @Published var number = ""
    var control:((String)->Void)?
    var choose: ((Int) -> Void)?
}
struct ReaderDock:View {
    @ObservedObject var modes:ReaderModes
    private func tool(_ symbol:String,_ title:String,_ key:String)->some View {
        Button { modes.control?(key) } label:{
            Image(systemName:symbol).font(.system(size:15,weight:.medium)).frame(width:34,height:34).contentShape(Circle())
        }.help(title).accessibilityLabel(title)
    }
    var body:some View {
        ZStack {
            if !modes.focused { tabs }
            HStack {
                HStack(spacing:1) {
                    tool("chevron.left","上一页","prev").disabled(modes.page <= 1)
                    Button("\(modes.page) / \(modes.total)") { modes.number = ""; modes.jump = true }
                        .font(.system(size:13,weight:.medium)).monospacedDigit().frame(minWidth:62)
                        .popover(isPresented:$modes.jump) {
                            TextField("前往页码",text:$modes.number).frame(width:110).padding().onSubmit {
                                if let n = Int(modes.number), n > 0, n <= modes.total { modes.control?(modes.number); modes.jump = false }
                            }
                        }
                    tool("chevron.right","下一页","next").disabled(modes.page >= modes.total)
                }.padding(.horizontal,6).padding(.vertical,3).floatingGlass()
                Spacer()
                if !modes.focused {
                    HStack(spacing:0) {
                        tool("minus","缩小","minus")
                        Button(modes.zoom) { modes.control?("fit") }.monospacedDigit().frame(width:50).help("恢复适宽")
                        tool("plus","放大","plus")
                        tool("arrow.left.and.right","适宽","fit")
                    }.padding(4).floatingGlass()
                }
                tool(modes.focused ? "arrow.down.right.and.arrow.up.left":"arrow.up.left.and.arrow.down.right",modes.focused ? "退出专注":"专注阅读 ⇧⌘I","focus").padding(4).floatingGlass()
            }.padding(.horizontal,20)
        }.buttonStyle(.plain).foregroundStyle(Color(nsColor:Folio.ink))
    }
    private var tabs:some View {
        HStack(spacing:0) {
            ForEach([-1,2,0,1],id:\.self) { id in
                let active = modes.selected == id
                Button { modes.choose?(id) } label:{
                    SwiftUI.VStack(spacing:2) {
                        Image(systemName:["book","bubble.left.and.text.bubble.right","square.and.pencil","character.book.closed"][id+1]).font(.system(size:17,weight:.medium)).frame(height:21)
                        Text(["原文","提问","笔记","翻译"][id+1]).font(.system(size:11,weight:.medium))
                    }.frame(width:78,height:46).foregroundStyle(active ? Color(nsColor:Folio.accent):Color(nsColor:Folio.ink))
                        .background(active ? Color(nsColor:Folio.glow).opacity(0.19):.clear,in:Capsule()).contentShape(Capsule())
                }.buttonStyle(.plain)
            }
        }.padding(5).floatingGlass().padding(6).opacity(modes.focused ? 0:1).allowsHitTesting(!modes.focused)
    }
}
