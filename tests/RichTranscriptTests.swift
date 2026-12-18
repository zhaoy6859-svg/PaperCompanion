import AppKit
import WebKit

@main struct RichTranscriptTests {
    static func main() throws {
        _ = NSApplication.shared
        let web = WKWebView(frame: NSRect(x: 0, y: 0, width: 420, height: 900))
        let window = NSWindow(contentRect: web.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = web
        window.makeKeyAndOrderFront(nil)
        let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Resources")
        web.loadFileURL(root.appendingPathComponent("Chat/index.html"), allowingReadAccessTo: root)
        func evaluate(_ script: String) -> Any? {
            var done = false
            var output: Any?
            web.evaluateJavaScript(script) { value, error in
                output = value
                if let error { print(error) }
                done = true
            }
            let deadline = Date().addingTimeInterval(10)
            while !done && Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
            assert(done)
            return output
        }
        RunLoop.main.run(until: Date().addingTimeInterval(2))
        let answer = #"""
        ## 经验风险
        **平均损失**与参数 $\theta$。
        $$\widehat R_n=\frac{1}{n}\sum_{i=1}^n \ell_i$$

        | 符号 | 含义 |
        | --- | --- |
        | $n$ | 样本数 |

        ```python
        risk = sum(loss) / n
        ```
        <img src=x onerror="window.compromised=true"><script>window.compromised=true</script>
        """#
        let data = try JSONSerialization.data(withJSONObject: ["threads": [["question": "解释公式", "answer": answer, "page": 0]], "pending": false])
        let json = String(data: data, encoding: .utf8)!
        _ = evaluate("window.renderMessages(\(json)); null")
        assert(evaluate("document.querySelectorAll('.katex').length >= 3") as? Bool == true)
        assert(evaluate("document.querySelectorAll('table').length === 1 && document.querySelectorAll('.code-copy').length === 1") as? Bool == true)
        assert(evaluate("!window.compromised && !document.querySelector('.answer img') && !document.querySelector('.answer script')") as? Bool == true)
        assert(evaluate("document.querySelector('pre code').classList.contains('hljs')") as? Bool == true)
        _ = evaluate("scrollTo(0,0); null")
        var captured = false
        web.takeSnapshot(with: nil) { image, _ in
            if let data = image?.tiffRepresentation, let rep = NSBitmapImageRep(data: data) {
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "/tmp/pc-rich-test.png"))
            }
            captured = true
        }
        while !captured { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
        _ = evaluate("window.native=(a,v)=>window.hit=[a,v];renderMessages({count:2,threads:[{page:0,answer:'[p.2] [p.3] `[p.1]`'}]});null")
        assert(evaluate("document.querySelectorAll('.citation').length === 1") as? Bool == true)
        assert(evaluate("document.querySelector('.citation').click(); hit[0]==='page' && hit[1]===1") as? Bool == true)
        assert(evaluate("document.querySelector('.actions button:last-child').click(); hit[0]==='note'") as? Bool == true)
        _ = evaluate("renderMessages({parallel:true,page:2,count:19,text:'正文\\n\\n### 3.2 输入特征\\n\\n第二段',imprint:['https://doi.org/10.5194/example'],active:-1});null")
        assert(evaluate("!document.querySelector('.imprint').open && !document.querySelector('.translation .answer').innerText.includes('doi.org') && getComputedStyle(document.querySelector('.translation')).whiteSpace==='normal'") as? Bool == true)
        _ = evaluate("renderMessages({review:true,title:'Test',sources:['A','B'],text:'[S2 p.3]'});null")
        assert(evaluate("document.querySelector('.citation').click(); hit[0]==='source' && hit[1][0]===1 && hit[1][1]===2") as? Bool == true)
        _ = evaluate("renderMessages({parallel:true,page:0,count:2,text:'Test',language:'中文',active:-1});null")
        assert(evaluate("document.querySelector('.nav button:last-child').click(); hit[0]==='page' && hit[1]===1") as? Bool == true)
        _ = evaluate("renderMessages({parallel:true,page:0,count:19,text:'题名\\n摘要。研究结果',language:'中文',active:-1});null")
        assert(evaluate("document.querySelector('.frontMatter') && document.querySelector('.translation h2').textContent==='摘要'") as? Bool == true)
        _ = evaluate("renderMessages({parallel:true,page:0,count:19,text:'译文',fullFailed:true,errorText:'第 2 页已达到上限',toolbar:true,active:-1});null")
        assert(evaluate("document.querySelector('.translationError').innerText.includes('第 2 页') && !document.body.innerText.includes('停止翻译')") as? Bool == true)
        _ = evaluate("renderMessages({parallel:true,page:3,count:19,text:'![图1. 流程](figure)\\n\\n|类别|说明|数据|备注|\\n|---|---|---|---|\\n|指数|Index1=(SWIR2−NIR)/(SWIR2+NIR)|30 m|测试|',figures:{1:'abc'},active:-1});null")
        assert(evaluate("document.querySelectorAll('.figure img').length===1 && document.querySelectorAll('.records .katex').length===1") as? Bool == true)
        assert(evaluate("document.querySelector('.wide').click();hit[0]==='expand'&&hit[1]===0") as? Bool == true)
        _ = evaluate("renderMessages({count:19,notebook:[{title:'分类',page:3,text:'**耕地** [p.3]'}]});null")
        assert(evaluate("document.querySelector('.leaf strong').innerText==='耕地' && document.querySelector('.leaf .citation').innerText.includes('3')") as? Bool == true)
        assert(evaluate("getComputedStyle(document.querySelector('.citation')).verticalAlign==='baseline'") as? Bool == true)
        _ = evaluate("renderMessages({parallel:true,page:3,count:19,expanded:-1,text:'![图1. 流程](figure)',original:'Figure 1. Test',figures:{1:'abc'},references:[{page:7,text:'See Fig. 1'}],active:-1});null")
        assert(evaluate("document.querySelector('.visualCaption').textContent.includes('流程')") as? Bool == true)
        assert(evaluate("[...document.querySelectorAll('.visualTools button')].find(b=>b.textContent==='原文').click();document.querySelector('.visualCaption').textContent.includes('Test')") as? Bool == true)
        assert(evaluate("[...document.querySelectorAll('.visualTools button')].find(b=>b.textContent==='正文出处').click();document.querySelector('.visualCaption button').click();hit[0]==='page'&&hit[1]===7") as? Bool == true)
        assert(evaluate("document.querySelector('.visualTools .solid').click();hit[0]==='askVisual'&&hit[1].includes('流程')") as? Bool == true)
        _ = evaluate(#"renderMessages({parallel:true,page:8,count:19,expanded:-6,text:'图 6. $0.05^{\\circ}\\times 0.05^{\\circ}$',original:'Figure 6. Grid',figures:{6:'abc'},active:-1});null"#)
        assert(evaluate("document.querySelector('.visualCaption .katex')!==null && !document.querySelector('.visualCaption .katex-error')") as? Bool == true)
        _ = evaluate("renderMessages({count:19,threads:[{page:8,answer:'依据 [p.9]',evidence:[{page:8,quote:'Figure 6.',valid:true,status:'原文'}]}]});null")
        assert(evaluate("document.querySelector('.actions button').title==='复制回答' && !document.querySelector('.actions button').textContent") as? Bool == true)
        assert(evaluate("document.querySelector('.evidence summary').click();document.querySelector('.evidence button').click();hit[0]==='passage' && hit[1].page===8 && hit[1].quote==='Figure 6.'") as? Bool == true)
        assert(evaluate("auditTranslation('Figure 6. 0.05° and 78%','图 6. 0.05').join()==='78%'") as? Bool == true)
        print("PASS: expanded grid units, answer icons and evidence jump")
        print("PASS: baseline citation, bilingual captions, source jump and figure question")
        print("PASS: inline figures, wide tables, fractions, notes")
        print("PASS: inline citations, multi-source jumps, parallel navigation")
        print("PASS: offline Markdown, KaTeX, tables, syntax highlighting, unsafe HTML removal")
    }
}
