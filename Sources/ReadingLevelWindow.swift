import SwiftUI

final class ReadingLevelWindow: NSWindowController {
    var onSelect: ((ReadingLevel) -> Void)?
    var onCancel: (() -> Void)?
    init(title: String, selected: ReadingLevel?) {
        let window = NSWindow(contentRect:NSRect(x:0,y:0,width:500,height:416),styleMask:[.titled,.fullSizeContentView],backing:.buffered,defer:false)
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        super.init(window:window)
        let hints = ["从背景和术语讲起，用例子解释概念","梳理研究方法、推理过程和关键证据","深入推导，检查假设与研究局限"]
        let sheet = ZStack {
            StudySky()
            SwiftUI.VStack(alignment:.leading,spacing:16) {
                HStack {
                    Text("解释深度").font(.system(size:24,weight:.bold))
                    Spacer()
                    Button { [weak self] in self?.onCancel?() } label:{
                        Image(systemName:"xmark").frame(width:36,height:36)
                    }.keyboardShortcut(.cancelAction).floatingGlass()
                }
                Text(title).lineLimit(2).foregroundStyle(.secondary)
                SwiftUI.VStack(spacing:0) {
                    ForEach(ReadingLevel.allCases.indices,id:\.self) { [weak self] i in
                        let level = ReadingLevel.allCases[i]
                        if i > 0 { Divider().padding(.leading,52) }
                        Button { [weak self] in self?.select(level) } label:{
                            HStack(spacing:14) {
                                Image(systemName:level == (selected ?? .beginner) ? "checkmark.circle.fill":"circle").font(.title2).foregroundStyle(Color(nsColor:Folio.accent))
                                SwiftUI.VStack(alignment:.leading,spacing:6) {
                                    Text(level.title).font(.system(size:16,weight:.medium))
                                    Text(hints[i]).foregroundStyle(.secondary)
                                }
                                Spacer()
                            }.padding(18).contentShape(Rectangle())
                        }
                    }
                }.frost(22)
                Text("选择后立即生效，仅用于这篇论文。").font(.callout).foregroundStyle(.secondary)
            }.padding(26)
        }.buttonStyle(.plain).frame(width:500,height:416)
        window.contentView = NSHostingView(rootView:sheet)
    }
    required init?(coder:NSCoder) { fatalError() }
    func select(_ level:ReadingLevel) { onSelect?(level) }
}
