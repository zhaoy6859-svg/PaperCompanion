import SwiftUI
import PDFKit

private final class CoverState:ObservableObject {
    @Published var image:NSImage?
    @Published var look = CGPoint.zero
    static let cache = NSCache<NSString,NSImage>()
    static let queue = DispatchQueue(label:"Folio.covers",qos:.utility)
    func load(_ path:String) {
        if let hit = Self.cache.object(forKey:path as NSString) { image=hit;return }
        Self.queue.async { [weak self] in
            guard self != nil,let page=PDFDocument(url:URL(fileURLWithPath:path))?.page(at:0) else {return}
            let thumbnail=page.thumbnail(of:CGSize(width:310,height:390),for:.cropBox)
            Self.cache.countLimit=64
            Self.cache.setObject(thumbnail,forKey:path as NSString)
            DispatchQueue.main.async { [weak self] in self?.image=thumbnail }
        }
    }
}
struct CoverTile:View {
    let paper:ShelfPaper
    @StateObject private var state = CoverState()
    @Environment(\.accessibilityReduceMotion) var reduce
    @AppStorage("FolioStill") var still=false
    var body:some View {
        let pointer = still || reduce ? CGPoint.zero:state.look
        let raised = pointer != .zero
        return SwiftUI.VStack(alignment:.leading,spacing:7) {
            ZStack {
                ForEach([6,3],id:\.self) { depth in
                    RoundedRectangle(cornerRadius:5).fill(.white).shadow(color:.black.opacity(0.13),radius:1)
                        .offset(x:CGFloat(depth),y:CGFloat(depth)).rotationEffect(.degrees(raised ? Double(depth):0))
                }
                RoundedRectangle(cornerRadius:5).fill(.white)
                if let image=state.image {
                    Image(nsImage:image).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius:5))
                } else {Image(systemName:"doc.text").font(.largeTitle).foregroundStyle(.gray)}
                if raised {
                    LinearGradient(colors:[.clear,.white.opacity(0.28),.clear],startPoint:.topLeading,endPoint:.bottomTrailing)
                        .offset(x:pointer.x*0.55).clipped()
                }
            }.frame(width:130,height:175)
            .shadow(color:.black.opacity(0.16),radius:raised ? 13:5,y:raised ? 12:4)
            .rotation3DEffect(.degrees(-pointer.y*0.09),axis:(1,0,0))
            .rotation3DEffect(.degrees(pointer.x*0.15),axis:(0,1,0))
            .offset(y:raised ? -5:0)
            .animation(reduce || still ? nil:.spring(response:0.32,dampingFraction:0.82),value:pointer)
            .onContinuousHover { phase in
                if case .active(let p)=phase {state.look=CGPoint(x:p.x-65,y:p.y-87)}
                else {state.look = .zero}
            }.frame(maxWidth:.infinity).padding(.bottom,9)
            Text(paper.title).font(.system(size:14,weight:.medium)).lineLimit(2,reservesSpace:true)
            Text("第 \(paper.lastPage+1) / \(paper.pageCount) 页").font(.caption).foregroundStyle(.secondary)
        }.onAppear {state.load(paper.path)}.contentShape(Rectangle())
    }
}
