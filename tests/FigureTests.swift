import PDFKit
import CoreText

@main struct FigureTests {
    static func main() throws {
        let url=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".pdf")
        defer {try? FileManager.default.removeItem(at:url)}
        var rect=CGRect(x:0,y:0,width:600,height:800)
        let ctx=CGContext(url as CFURL,mediaBox:&rect,nil)!
        ctx.beginPDFPage(nil)
        func caption(_ x:Int,_ y:Int,_ text:String) {
            ctx.textPosition=CGPoint(x:x,y:y)
            let line=NSAttributedString(string:text,attributes:[.font:NSFont.monospacedSystemFont(ofSize:10,weight:.regular)])
            CTLineDraw(CTLineCreateWithAttributedString(line),ctx)
        }
        ctx.stroke(CGRect(x:44,y:510,width:508,height:210))
        caption(44,480,"Figure 5. Nine panels span both columns of this example page.")
        ctx.stroke(CGRect(x:320,y:330,width:220,height:120))
        caption(320,305,"Figure 6. Correlation.")
        ctx.endPDFPage()
        ctx.closePDF()
        let images=PaperFigures.locate(url,page:0)
        let a=images["5"]!, b=images["6"]!
        precondition(!a.0.intersects(b.0) && b.0.height<180 && b.0.height>120)
        precondition(NSImage(data:b.1) != nil && NSImage(data:a.1) != nil)
        print("PASS: spanning figure followed by right-column chart")
    }
}
