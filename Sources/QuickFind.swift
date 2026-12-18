import SwiftUI

struct LocalMatch:Identifiable {
    let id=UUID()
    let path:String
    let title:String
    let type:String
    let text:String
    let page:Int?
    let tab:Int?
    static func search(_ query:String,papers:[ShelfPaper]) -> [LocalMatch] {
        let terms=query.split(whereSeparator:{$0.isWhitespace}).map(String.init)
        var hits=[LocalMatch]()
        for paper in papers {
            if Task.isCancelled {return []}
            if !paper.fileExists {continue}
            func check(_ type:String,_ text:String,_ page:Int?=nil,_ tab:Int?=nil) {
                guard hits.count<100,terms.allSatisfy({text.localizedCaseInsensitiveContains($0)}) else {return}
                let pos=terms.first.flatMap {text.range(of:$0,options:.caseInsensitive)?.lowerBound} ?? text.startIndex
                let start=text.index(pos,offsetBy:-25,limitedBy:text.startIndex) ?? text.startIndex
                let cut=String(text[start...].prefix(140)).replacingOccurrences(of:"\n",with:" ")
                let pretty=cut.replacingOccurrences(of:"**",with:"").replacingOccurrences(of:#"\[p\.\s*(\d+)\]"#,with:"第 $1 页",options:.regularExpression)
                hits.append(LocalMatch(path:paper.path,title:paper.title,type:type,text:pretty,page:page,tab:tab))
            }
            check("标题",paper.title)
            guard let state=Store.load(for:URL(fileURLWithPath:paper.path)) else {continue}
            check("手记",state.personalNotes ?? "",nil,1)
            check("整理",state.studyNotes ?? "",nil,2)
            for clip in state.highlights {check("划线",clip.quote,clip.page,3)}
            for turn in state.threads {check("问答",turn.question+" "+turn.answer,turn.page,3)}
            for page in state.doc.pages {
                if Task.isCancelled {return []}
                if hits.count>=100 {return hits}
                check("原文",page.text,page.index)
                if let translation=state.translations[page.index] {check("译文",translation,page.index,4)}
            }
        }
        return hits
    }
}

@MainActor final class FindSession:ObservableObject {
    @Published var query="" { didSet { refresh() } }
    @Published var results=[LocalMatch]()
    @Published var busy=false
    @Published var selection=0
    private var task:Task<Void,Never>?
    private var worker:Task<[LocalMatch],Never>?
    let papers=ShelfStore.query(ShelfStore.loadMerged().papers,text:"",filter:.all)
    func cancel() {task?.cancel();worker?.cancel()}
    func refresh() {
        cancel()
        selection=0; results=[]
        let key=query.trimmingCharacters(in:.whitespacesAndNewlines)
        busy = !key.isEmpty
        guard busy else {return}
        task=Task { [weak self,papers] in
            try? await Task.sleep(nanoseconds:180_000_000)
            guard !Task.isCancelled else {return}
            let job=Task.detached(priority:.userInitiated) {LocalMatch.search(key,papers:papers)}
            self?.worker=job
            let list=await job.value
            guard !Task.isCancelled else {return}
            self?.results=list;self?.busy=false
        }
    }
}

struct QuickFind:View {
    @ObservedObject var session:FindSession
    let choose:(LocalMatch?,String)->Void
    @FocusState var focused:Bool
    var body:some View {
        SwiftUI.VStack(spacing:14) {
            HStack(spacing:12) {
                Image(systemName:"magnifyingglass")
                TextField("在书房搜索原文、译文、手记与问答",text:$session.query)
                    .textFieldStyle(.plain).focused($focused)
                    .onSubmit {if session.results.indices.contains(session.selection) {choose(session.results[session.selection],session.query)}}
                if session.busy {ProgressView().controlSize(.small)}
                Button {choose(nil,"")} label:{Image(systemName:"xmark.circle.fill").foregroundStyle(.secondary)}.keyboardShortcut(.cancelAction)
            }.font(.system(size:19)).padding(.horizontal,20).frame(height:54).floatingGlass()
            if session.query.isEmpty {
                HStack(spacing:12) {
                    ForEach(["打开论文","查找文献","模型设置"],id:\.self) { action in
                        Button(action) {choose(nil,action)}.padding(.horizontal,20).frame(height:38).floatingGlass()
                    }
                    Spacer()
                }
            } else {
                ScrollViewReader { proxy in
                    ScrollView(showsIndicators: false) {
                        LazyVStack(spacing:4) {
                            ForEach(Array(session.results.enumerated()),id:\.element.id) { n,m in
                                Button {choose(m,session.query)} label:{
                                    SwiftUI.VStack(alignment:.leading,spacing:5) {
                                        HStack {
                                            Text(m.type+(m.page.map{" · 第 "+String($0+1)+" 页"} ?? "")).foregroundStyle(Color(nsColor:Folio.accent)).fixedSize()
                                            Text(m.title).lineLimit(1).foregroundStyle(.secondary)
                                        }.font(.system(size:12,weight:.medium))
                                        Text(m.text).font(.system(size:15)).lineLimit(2).multilineTextAlignment(.leading)
                                    }.padding(12).frame(maxWidth:.infinity,alignment:.leading)
                                        .background(n==session.selection ? Color(nsColor:Folio.page).opacity(0.8):.clear,in:RoundedRectangle(cornerRadius:17)).contentShape(Rectangle())
                                }.id(n)
                            }
                            if session.results.isEmpty && !session.busy {Text("未找到匹配项，试试更短的关键词。").padding(30)}
                        }
                    }.onChange(of:session.selection) {proxy.scrollTo($0)}
                }
            }
            Spacer(minLength:0)
            HStack {
                Text("本机检索 · 已解析的论文与阅读记录")
                Spacer()
                Text("↑ ↓ 选择     ↩ 打开     esc 关闭")
            }.font(.caption).foregroundStyle(.secondary)
        }.buttonStyle(.plain).padding(20).background(StudySky()).onAppear {focused=true}
        .onMoveCommand { direction in
            if direction == .up || direction == .down {session.selection=max(0,min(session.results.count-1,session.selection+(direction == .up ? -1:1)))}
        }
    }
}
