import SwiftUI

@MainActor final class Notebook: ObservableObject {
    @Published var editing = false
    @Published var tab = 0
    @Published var text = ""
    @Published var query = ""
    @Published var study = ""
    @Published var generating = false
    @Published var page = 0
    @Published var path = ""
    @Published var clips = [PaperHighlight]()
    @Published var turns = [AskThread]()
    weak var owner:AssistantPane?
    var entries:[[String:Any]] {
        if tab != 1 { return [["text":tab == 2 ? study:text,"page":-1,"title":tab == 2 ? "学习笔记":"我的手记"]] }
        var list = [[String:Any]]()
        for clip in clips {
            let value = clip.quote.isEmpty ? "框选区域":clip.quote
            list.append(["text":value,"page":clip.page,"title":"原文摘录","saved":"[p.\(clip.page+1)] "+value])
        }
        for turn in turns {
            list.append(["text":turn.answer,"page":turn.page,"title":turn.question,"saved":"### "+turn.question+"\n\n[p.\(turn.page+1)] "+turn.answer])
        }
        return list.filter { entry in
            query.isEmpty || ["text","title"].compactMap {entry[$0] as? String}.joined().localizedCaseInsensitiveContains(query)
        }
    }
    func update(_ value:String) {
        guard value != text else { return }
        text = value
        owner?.onEdit?(path,value)
    }
    func append(_ value:String) { update(text + (text.isEmpty ? "":"\n\n") + value) }
}

struct NotebookView: View {
    @ObservedObject var book:Notebook
    private let accent = Color(nsColor:Folio.accent)
    @FocusState private var writing:Bool
    var body:some View {
        SwiftUI.VStack(spacing:14) {
            HStack(spacing:0) {
                ForEach(0..<3,id:\.self) { index in
                    Button { book.tab = index } label:{
                        Text(["手记","摘录","整理"][index]).font(.system(size:14,weight:.medium)).frame(maxWidth:.infinity,minHeight:34)
                            .background(book.tab == index ? Color(nsColor:Folio.page):.clear,in:Capsule()).contentShape(Capsule())
                    }
                }
            }.padding(4).background(Color(nsColor:Folio.glow).opacity(0.19),in:Capsule())
            if book.tab == 0 && !book.editing && !book.text.isEmpty {
                NotePages(book:book)
                Button { book.editing = true; writing = true } label:{
                    Label("编辑手记",systemImage:"square.and.pencil").frame(maxWidth:.infinity,minHeight:38).floatingGlass()
                }
            } else if book.tab == 0 {
                HStack {
                    Button { book.editing = true; book.append("[p.\(book.page+1)] "); writing = true } label:{ Label("插入第 \(book.page+1) 页",systemImage:"plus.circle") }.foregroundStyle(accent)
                    Spacer()
                    Button("完成") { writing = false; book.editing = false }.foregroundStyle(accent).disabled(book.text.isEmpty)
                }
                ZStack(alignment:.topLeading) {
                    if book.text.isEmpty { Text("记下想法、疑问或论据…").foregroundStyle(.secondary).padding(.leading,5) }
                    TextEditor(text:Binding(get:{book.text},set:book.update)).scrollContentBackground(.hidden).focused($writing)
                        .id(book.path).onChange(of:writing) { if $0 {book.editing = true} }
                }.font(.system(size:16)).lineSpacing(6).padding(14).background(Color.primary.opacity(0.025),in:RoundedRectangle(cornerRadius:18))
            } else if book.tab == 1 {
                HStack { Image(systemName:"magnifyingglass");TextField("搜索划线和问答",text:$book.query).textFieldStyle(.plain) }.padding(12).background(Color(nsColor:Folio.glow).opacity(0.19),in:Capsule())
                NotePages(book:book)
            } else {
                if book.study.isEmpty {
                    Spacer()
                    Text("把论文、划线和问答整理成学习笔记。手记会单独保留。").foregroundStyle(.secondary).padding()
                    Spacer()
                } else { NotePages(book:book) }
                Button { book.owner?.delegate?.assistantDidRequestStudyNotes() } label:{
                    Label(book.generating ? "正在整理…":book.study.isEmpty ? "生成学习笔记":"重新整理",systemImage:"wand.and.stars").frame(maxWidth:.infinity,minHeight:42).background(Color(nsColor:Folio.glow),in:Capsule()).foregroundStyle(.black)
                }.disabled(book.generating)
            }
            HStack {
                Text(book.tab == 0 ? "Markdown · 自动保存到本机":"阅读笔记").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button { book.owner?.onAction?("export") } label:{ Image(systemName:"square.and.arrow.up").frame(width:32,height:32) }.help("导出 Markdown")
                Menu {
                    Button("生成学习报告") { book.owner?.delegate?.assistantDidRequestReport() }
                    Button("调整解释深度") { book.owner?.delegate?.assistantDidRequestReadingLevel() }
                } label:{ Image(systemName:"ellipsis.circle").frame(width:32,height:32) }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            }.font(.system(size:17))
        }.padding(.horizontal,18).padding(.bottom,12).buttonStyle(.plain).tint(accent)
    }
}

private struct NotePages:NSViewRepresentable {
    @ObservedObject var book:Notebook
    func makeNSView(context:Context)->RichTranscript { RichTranscript() }
    func updateNSView(_ view:RichTranscript,context:Context) {
        let path = book.path
        view.onPage = { [weak book] page in book?.owner?.delegate?.assistantDidJumpToPage(page) }
        view.onNote = { [weak book] text in
            guard let book, book.path == path else {return}
            if let owner=book.owner {FolioMotion.note(owner)}
            book.append(text);book.editing = false;book.tab = 0
        }
        view.notebook(book.entries,count:book.owner?.parallel.pageCount ?? 0)
    }
    static func dismantleNSView(_ view:RichTranscript,coordinator:()) { view.detach() }
}
