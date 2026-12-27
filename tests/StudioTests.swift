import Foundation
enum Debug { static func log(_ message: String) {} }
@main struct StudioTests {
    static func main() {
        let pages = (0..<100).map { index in
            PaperPage(index: index, text: String(repeating:"data ", count:200) + (index == 56 ? " entropy" : ""))
        }
        let doc = PaperDoc(path: "/tmp/paper.pdf", title: "Paper", pages: pages, language: .english, needsOCR: false, truncated: true, fullText: "", charCount: 100000, captions: [:])
        assert(Evidence.citationPages("[p.9] [p.10] [p.9]")==[8,9])
        var test=doc
        test.pages[56].text="Fig. 6 shows a comparison."
        var sent=[Int:String]()
        let found=Evidence.select(test,query:"图6是什么",budget:600,record:{sent[$0]=$1})
        assert(found.contains("[p.57]") && sent[56]?.contains("Fig. 6")==true)
        assert(ChatEngine.matches("Results in China",in:["Results in\nChina"]))
        assert(!ChatEngine.matches("Results in Canada",in:["Results in China"]))
        assert(ChatEngine.expandPageRanges("[p.4–p.5] [pp.8-9]")=="[p.4] [p.5] [p.8] [p.9]")
        assert(ChatEngine.matches("final results",in:["ﬁnal results"]))
        assert(!ChatEngine.matches("h = 16 parallel heads",in:["h = 8 parallel heads"]))
        assert(!ChatEngine.matches("first second",in:["first","second"]))
        let check=ChatEngine.ReviewCheck(matches:[],concerns:[],limitations:["表格缺列"])
        let note=ChatEngine.reviewText(check,pages:[3,4],checked:[3:"sample"])
        assert(note.contains("1 / 2") && note.contains("第 5 页") && note.contains("材料限制") && !note.contains("需核对的结论"))
        let wrong=ChatEngine.ReviewCheck(matches:[],concerns:["头数错误"],limitations:nil)
        assert(ChatEngine.reviewText(wrong,pages:[4],checked:[4:"a quote"]).contains("需核对的结论"))
        let single = ChatEngine.systemPrompt(doc:doc,query:"entropy",page:8,onlyPage:true)
        assert(single.contains("[p.9]") && !single.contains("entropy"))
        let heads = [2:"# 试验区年度土地覆盖动态变化\n\n第一段",3:"# 甲乙与丙丁：试验区年度土地覆盖动态变化\n\n第二段"]
        assert(ReadingPage(heads[2]!,page:2,pages:heads).text == "第一段")
        assert(ReadingPage(heads[3]!,page:3,pages:heads).text == "第二段")
        assert(ReadingPage("# 试验方法\n\n正文",page:4,pages:heads).text.hasPrefix("# 试验方法"))
        let printPage = ReadingPage("J. Yang 和 X. Huang：年度土地覆盖\n\n第一段\n3909\n\n第二段 https://doi.org/10.1234/link\n\nhttps://doi.org/10.5194/essd-13-3907-2021 Earth Syst. Sci. Data, 13, 3907–3925, 2021",page:2)
        assert(printPage.imprint.count == 3 && !printPage.text.contains("3909") && printPage.text.contains("10.1234/link"))
        assert(ReadingPage("正文\n\nhttps://doi.org/10.1234/source",page:3).imprint.isEmpty)
        let result = Evidence.select(doc, query:"entropy", focus: 93, budget: 5200, source:2)
        assert(result.contains("[S2 p.57]") && result.contains("entropy") && result.contains("[S2 p.94]"))
        assert(result.count <= 5200)
        assert(Prefs.isLoopback("http://127.0.0.1:1234/v1"))
        assert(Prefs.isLoopback("http://localhost:11434/v1"))
        assert(!Prefs.isLoopback("https://localhost.example"))
        assert(!Prefs.isLoopback("https://localhost@external.example"))
        let prefs = Prefs.shared
        prefs.baseURL = "http://127.0.0.1:1234/v1"
        assert(prefs.apiKey.isEmpty && prefs.canRequest)
        prefs.baseURL = "https://other.example"
        assert(prefs.apiKey.isEmpty && !prefs.canRequest)
        print("PASS: long-document retrieval, source labels, local key isolation")
    }
}
