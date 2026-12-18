import Foundation
enum Debug { static func log(_ text: String) {} }
@main struct CompletionTests {
    static func main() throws {
        func read(_ events: [String]) throws -> String {
            var reader = CompletionStream()
            for event in events { _ = try reader.consume(event) }
            return try reader.result()
        }
        let pages=(0..<4).map { PaperPage(index:$0,text:"An example running title \($0)\nResults\nland-cover\nhttps://doi.org/x\nThe same footer repeated") }
        let heads=TranslationService.headers(pages)
        let cleaned=TranslationService.prepare(pages[1].text,page:1,heads:heads)
        assert(cleaned=="Results\nland-cover\nhttps://doi.org/x")
        assert(TranslationService.prepare(pages[0].text,page:0,heads:heads).hasPrefix("An example"))
        assert(TranslationService.terms("不透水面（ISA）")["ISA"]=="不透水面")
        let cloud = ThinkingMode("https://api.deepseek.com","deepseek-flash")
        let local = ThinkingMode("http://127.0.0.1:1234/v1","qwen/qwen3.5-9b")
        for mode in [cloud,local,ThinkingMode("https://example.org","deepseek-flash")] {
            for effort in ReasoningEffort.allCases {
                var request:[String:Any] = [:]
                mode.apply(to:&request,effort:effort,translation:false)
                switch mode {
                case .deepSeek:
                    precondition((request["thinking"] as? [String:String])?["type"] == (effort == .none ? "disabled":"enabled"))
                    precondition(request["reasoning_effort"] as? String == (effort == .none ? nil:effort.rawValue))
                case .qwen: precondition(request["reasoning_effort"] as? String == (effort == .high ? "high":"none"))
                default: precondition(request.isEmpty)
                }
                request = [:]
                mode.apply(to:&request,effort:effort,translation:true)
                precondition(request["reasoning_effort"] as? String != "high")
            }
        }
        var receipt = CompletionStream()
        _ = try receipt.consume(#"data: {"model":"reported","choices":[{"delta":{"reasoning_content":"x"}}]}"#)
        precondition(receipt.reportedModel == "reported" && receipt.reasoning && receipt.text.isEmpty)
        print("PASS: thinking controls, translation override and response metadata")
        let source = String(repeating:"Satellite measurements. 地图数据。\n",count:400)
        let parts = TranslationService.localChunks(source)
        precondition(parts.count > 1 && parts.joined() == source && parts.allSatisfy { !$0.isEmpty && $0.count <= 4200 })
        let chunk = #"data: {"choices":[{"delta":{"content":"译文"}}]}"#
        let thought = #"data: {"choices":[{"delta":{"reasoning_content":"推理"}}]}"#
        let cut = #"data: {"choices":[{"delta":{"content":""},"finish_reason":"length"}]}"#
        let stop = #"data: {"choices":[{"delta":{},"finish_reason":"stop"}]}"#
        let json = #"{"choices":[{"message":{"content":"译文"}}]}"#
        for events in [[thought,chunk,stop],[chunk,"data: [DONE]"],[json]] {
            let answer = try read(events)
            precondition(answer == "译文")
        }
        for events in [[chunk,cut],[thought,cut],[thought,stop],[chunk],[stop],[#"data: {"error":{"message":"bad model"}}"#]] {
            do { _ = try read(events); fatalError("accepted incomplete translation") }
            catch let error as LLMError { if events.last == cut { precondition(error.localizedDescription.contains("上限")) } }
        }
        print("PASS: completed SSE and JSON, reasoning-only, truncated, empty, interrupted and error responses")
    }
}
