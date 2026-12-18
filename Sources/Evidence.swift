import Foundation

/// Pack page-labelled passages within a character budget. Always include the
/// active page and prefer matching passages, even beyond the fullText cutoff.
enum Evidence {
    static func visualPatterns(_ text:String)->[NSRegularExpression] {
        let re=try! NSRegularExpression(pattern:#"(?i)(图|表|\bfig(?:ure)?\.?|\btable)\s*(\d{1,4})(?!\d)"#)
        let s=text as NSString
        return re.matches(in:text,range:NSRange(location:0,length:s.length)).prefix(8).compactMap { m in
            let kind=s.substring(with:m.range(at:1)).lowercased()
            let name=kind=="表" || kind=="table" ? #"(?:表|\btable)"#:#"(?:图|\bfig(?:ure)?\.?)"#
            return try? NSRegularExpression(pattern:name + #"\s*"# + s.substring(with:m.range(at:2)) + #"(?!\d)"#,options:.caseInsensitive)
        }
    }

    static func citationPages(_ answer:String)->[Int] {
        let re=try! NSRegularExpression(pattern:#"(?i)\[p\.\s*(\d{1,6})\]"#)
        let s=answer as NSString
        var seen=Set<Int>()
        return re.matches(in:answer,range:NSRange(location:0,length:s.length)).compactMap { m in
            guard let p=Int(s.substring(with:m.range(at:1))),p>0,seen.insert(p).inserted else {return nil}
            return p-1
        }
    }

    static func excerpt(_ parts:[String],query:String)->String {
        let patterns=visualPatterns(query)
        let terms=Set(query.lowercased().split { !$0.isLetter && !$0.isNumber }.filter{$0.count>2}.prefix(60).map(String.init))
        var best = "",score = -1
        for part in parts {
            let lines=part.split(separator:"\n").map(String.init)
            for (i,line) in lines.enumerated() {
                let lower=line.lowercased()
                let exact=patterns.contains {$0.firstMatch(in:line,range:NSRange(line.startIndex...,in:line)) != nil}
                let value=(exact ? 80:0) + terms.reduce(0){$0 + (lower.contains($1) ? 4:0)} + (line.count>28 ? 2:0)
                if value>score {
                    score=value
                    best=String(lines[i...].prefix(5).joined(separator:"\n").prefix(380))
                }
            }
        }
        return best
    }

    static func select(_ doc: PaperDoc, query: String, focus: Int? = nil,
                       budget: Int, source: Int? = nil, record:((Int,String)->Void)?=nil) -> String {
        let figures = visualPatterns(query)
        var terms = Set(query.lowercased().split { !$0.isLetter && !$0.isNumber }
            .filter { $0.count > 1 }.prefix(32).map(String.init))
        let concepts = ["方法":"method", "实验":"experiment", "结论":"conclusion", "局限":"limitation",
                        "数据集":"dataset", "结果":"result", "延迟":"latency", "对照":"baseline",
                        "消融":"ablation", "贡献":"contribution", "发现":"finding", "准确率":"accuracy",
                        "样本":"sample", "证据":"evidence", "讨论":"discussion", "创新":"novel"]
        for (zh, en) in concepts where query.contains(zh) || query.lowercased().contains(en) {
            terms.insert(zh)
            terms.insert(en)
        }
        var ranked: [(page: Int, part: Int, score: Int, text: String)] = []
        for page in doc.pages {
            var rest = page.text[...]
            var part = 0
            while !rest.isEmpty {
                let fragment = String(rest.prefix(min(1500, max(200, budget / 4))))
                rest = rest.dropFirst(fragment.count)
                let lower = fragment.lowercased()
                let hits = terms.reduce(0) { $0 + (lower.contains($1) ? 5 : 0) }
                let figureScore = figures.contains { $0.firstMatch(in:fragment,range:NSRange(fragment.startIndex...,in:fragment)) != nil } ? 125:0
                let boost = page.index == focus && part < 2 ? 200 : (page.index == 0 && part == 0 ? 45 : 0)
                ranked.append((page.index, part, hits + boost + figureScore, fragment))
                part += 1
            }
        }
        var left = budget
        var picked: [(Int, Int, String)] = []
        for item in ranked.sorted(by: { $0.score > $1.score }) where left > 80 {
            let label = source.map { "S\($0) " } ?? ""
            let text = String("\n[\(label)p.\(item.page + 1)]\n\(item.text)".prefix(left))
            if let newline=text.dropFirst().firstIndex(of:"\n") {
                record?(item.page,String(text[text.index(after:newline)...]))
            }
            picked.append((item.page, item.part, text))
            left -= text.count
        }
        return picked.sorted { ($0.0,$0.1) < ($1.0,$1.1) }.map { $0.2 }.joined()
    }
}
