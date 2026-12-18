import Foundation
import PDFKit

struct LiteratureError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

struct LiteratureItem: Identifiable, Codable {
    let id: String
    let title: String
    let authors: [String]
    let date: String
    let doi: String
    let source: URL?
    let pdfs: [URL]
    var attachment: URL? = nil
    var zoteroType = "journalArticle"

    var summary:String?
    var venue:String?
    var references:[String]?
    var origin:String?
    var citation: String { (Array(authors.prefix(3)) + [date]).filter { !$0.isEmpty }.joined(separator: " · ") }

    static func web(_ raw: String?) -> URL? {
        guard let raw, let url = URL(string: raw), ["http", "https"].contains(url.scheme?.lowercased()),
              url.host != nil else { return nil }
        return url
    }
}

enum Literature {
    private struct SearchResponse: Decodable {
        struct Work: Decodable {
            struct Location: Decodable { let is_oa: Bool?; struct Source:Decodable {let display_name:String?}; let source:Source?; let pdf_url, landing_page_url: String? }
            struct Authorship: Decodable { struct Author: Decodable { let display_name: String? }; let author: Author? }
            let id: String
            let display_name, type: String?
            let doi: String?
            let publication_year: Int?
            let authorships: [Authorship]
            let primary_location, best_oa_location: Location?
            let locations: [Location]
            let referenced_works:[String]?
            let abstract_inverted_index:[String:[Int]]?
            var abstract:String? {
                abstract_inverted_index?.flatMap { word,indices in indices.map{($0,word)} }.sorted{$0.0<$1.0}.map{$0.1}.joined(separator:" ")
            }

            var item: LiteratureItem? {
                guard let title = display_name, !title.isEmpty else { return nil }
                let types = ["preprint": "preprint", "book": "book", "book-chapter": "bookSection",
                             "dissertation": "thesis", "report": "report", "dataset": "dataset", "article": "journalArticle"]

                var pdfs: [URL] = []
                for location in [best_oa_location].compactMap({ $0 }) + locations where location.is_oa == true {
                    if let pdf = LiteratureItem.web(location.pdf_url), !pdfs.contains(pdf) { pdfs.append(pdf) }
                }
                return LiteratureItem(id: id, title: title, authors: authorships.compactMap { $0.author?.display_name },
                    date: publication_year.map(String.init) ?? "", doi: (doi ?? "").replacingOccurrences(of: "https://doi.org/", with: ""),
                    source: LiteratureItem.web(doi) ?? LiteratureItem.web(primary_location?.landing_page_url) ?? LiteratureItem.web(id), pdfs: pdfs, zoteroType: types[type ?? ""] ?? "document", summary:abstract,venue:primary_location?.source?.display_name,references:referenced_works,origin:"OpenAlex")
            }
        }
        let results: [Work]
    }

    static func search(_ query: String) async throws -> [LiteratureItem] {
        let q = query.replacingOccurrences(of: "https://doi.org/", with: "")
        async let oa = try? openAlex(q)
        async let ax = try? arxiv(q)
        async let cr = try? crossref(q)
        let batches = await [ax, oa, cr].compactMap { $0 }
        try Task.checkCancellation()
        guard !batches.isEmpty else { throw LiteratureError("检索服务暂时不可用。请检查网络，或稍后重试。") }
        return ranked(batches, query:q)
    }

    static func ranked(_ batches:[[LiteratureItem]], query:String) -> [LiteratureItem] {
        func key(_ s:String) -> String { s.lowercased().filter { $0.isLetter || $0.isNumber } }
        let target = key(query)
        func score(_ i:LiteratureItem) -> Int {
            if key(i.title) == target || (!i.doi.isEmpty && i.doi.lowercased() == query.lowercased()) { return i.pdfs.isEmpty ? 2:3 }
            return 0
        }
        var rows = [LiteratureItem]()
        for index in 0..<(batches.map(\.count).max() ?? 0) {
            for batch in batches where index < batch.count { rows.append(batch[index]) }
        }
        var ids = Set<String>(), works = Set<String>()
        return rows.sorted { score($0) > score($1) }.filter { i in
            let author = i.authors.first?.lowercased().split(whereSeparator:{ !$0.isLetter }).sorted().joined() ?? ""
            let signature = key(i.title) + "|" + (author.isEmpty ? i.id:author)
            return ids.insert(i.doi.isEmpty ? i.id:i.doi.lowercased()).inserted && works.insert(signature).inserted
        }
    }

    private static func fetch(_ url:URL, _ name:String) async throws -> Data {
        let (data,response) = try await URLSession.shared.data(for:URLRequest(url:url,timeoutInterval:8))
        try check(response,service:name)
        return data
    }

    static func arxiv(_ text:String) async throws -> [LiteratureItem] {
        var url = URLComponents(string:"https://export.arxiv.org/api/query")!
        let q = text.replacingOccurrences(of:"\"",with:"").replacingOccurrences(of:"10.48550/arxiv.",with:"",options:.caseInsensitive)
        if q.range(of:#"^\d{4}\.\d{4,5}(v\d+)?$"#,options:.regularExpression) != nil {
            url.queryItems = [URLQueryItem(name:"id_list",value:q)]
        } else { url.queryItems = [URLQueryItem(name:"search_query",value:"ti:\"\(q)\"")] }
        let data = try await fetch(url.url!,"arXiv")
        let xml = try XMLDocument(data:data,options:.nodeLoadExternalEntitiesNever)
        guard let feed = xml.rootElement(), feed.name == "feed" else { throw LiteratureError("arXiv 暂不可用") }
        return feed.elements(forName:"entry").compactMap { e in
            func get(_ name:String) -> String { e.elements(forName:name).first?.stringValue ?? "" }
            guard let id = get("id").components(separatedBy:"/abs/").last, id.range(of:#"^([a-zA-Z.-]+/)?[0-9.]+(v\d+)?$"#,options:.regularExpression) != nil else { return nil }
            let ref = id.replacingOccurrences(of:#"v\d+$"#,with:"",options:.regularExpression)
            let names = e.elements(forName:"author").compactMap { $0.elements(forName:"name").first?.stringValue }
            return LiteratureItem(id:"arXiv:"+ref,title:get("title").components(separatedBy:.newlines).joined(separator:" "),authors:names,date:String(get("published").prefix(4)),doi:"10.48550/arXiv."+ref,source:URL(string:"https://arxiv.org/abs/"+ref),pdfs:[URL(string:"https://arxiv.org/pdf/"+ref)!],zoteroType:"preprint",summary:get("summary"),venue:"arXiv",origin:"arXiv")
        }
    }

    static func crossref(_ q:String) async throws -> [LiteratureItem] {
        var url = URLComponents(string:"https://api.crossref.org/works")!
        url.queryItems = [URLQueryItem(name:q.hasPrefix("10.") ? "query.bibliographic":"query.title",value:q),URLQueryItem(name:"rows",value:"15")]
        let data = try await fetch(url.url!,"Crossref")
        typealias Row = [String:Any]
        guard let json = try JSONSerialization.jsonObject(with:data) as? Row, let items = (json["message"] as? Row)?["items"] as? [Row] else { throw LiteratureError("Crossref 暂不可用") }
        return items.compactMap { row in
            guard let title = (row["title"] as? [String])?.first, let doi = row["DOI"] as? String else { return nil }
            let authors = (row["author"] as? [Row] ?? []).map { [$0["given"],$0["family"],$0["name"]].compactMap { $0 as? String }.joined(separator:" ") }
            let year = ((row["issued"] as? Row)?["date-parts"] as? [[Int]])?.first?.first
            return LiteratureItem(id:"https://doi.org/"+doi,title:title.replacingOccurrences(of:"<[^>]+>",with:"",options:.regularExpression),authors:authors,date:year.map(String.init) ?? "",doi:doi,source:LiteratureItem.web("https://doi.org/"+doi),pdfs:[],zoteroType:row["type"] as? String ?? "document",summary:(row["abstract"] as? String)?.replacingOccurrences(of:"<[^>]+>",with:"",options:.regularExpression),venue:(row["container-title"] as? [String])?.first,references:(row["reference"] as? [Row])?.compactMap{$0["DOI"] as? String},origin:"Crossref")
        }
    }

    static func openAlex(_ query: String) async throws -> [LiteratureItem] {
        var url = URLComponents(string: "https://api.openalex.org/works")!
        url.queryItems = [URLQueryItem(name: "search", value: query), URLQueryItem(name: "per_page", value: "25"),
                          URLQueryItem(name: "select", value: "id,display_name,type,doi,publication_year,authorships,primary_location,best_oa_location,locations,abstract_inverted_index,referenced_works")]
        let data = try await fetch(url.url!, "OpenAlex")
        return try JSONDecoder().decode(SearchResponse.self, from: data).results.compactMap { $0.item }
    }

    static func check(_ response: URLResponse, service: String) throws {
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw LiteratureError("\(service) 返回 HTTP \((response as? HTTPURLResponse)?.statusCode ?? 0)")
        }
    }

    static func cached(_ item: LiteratureItem, in root: URL) -> URL? {
        let folder = root.resolvingSymlinksInPath().appendingPathComponent(Store.key(for: URL(fileURLWithPath: "/" + item.id)))
        return (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil))?.first { $0.pathExtension == "pdf" }
    }

    static func acquire(_ item: LiteratureItem, in root: URL) async throws -> URL {
        let fm = FileManager.default
        if let local = item.attachment, fm.isReadableFile(atPath: local.path) { return local }
        if let copy = cached(item, in: root), let doc = PDFDocument(url: copy), doc.pageCount > 0 { return copy }
        let folder = root.resolvingSymlinksInPath().appendingPathComponent(Store.key(for: URL(fileURLWithPath: "/" + item.id)))
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let safeName = item.title.components(separatedBy: CharacterSet(charactersIn: "/:\\").union(.controlCharacters)).joined(separator: " ")
        let stem = String(safeName.prefix(56)).trimmingCharacters(in: .whitespacesAndNewlines)
        let target = folder.appendingPathComponent((stem.isEmpty || stem.hasPrefix(".") ? "论文" : stem) + ".pdf")
        var failure = "未提供开放 PDF，可打开来源页。"
        for url in item.pdfs {
            try Task.checkCancellation()
            do {
                let (temp, response) = try await URLSession.shared.download(from: url)
                defer { try? fm.removeItem(at: temp) }
                try check(response, service: "全文来源")
                guard let doc = PDFDocument(url: temp), doc.pageCount > 0, !doc.isLocked else {
                    throw LiteratureError("来源未返回可阅读的 PDF，可打开来源页。")
                }
                try Task.checkCancellation()
                // Publish a validated download atomically within the cache volume.
                let staged = folder.appendingPathComponent(UUID().uuidString + ".part")
                defer { try? fm.removeItem(at: staged) }
                try fm.copyItem(at: temp, to: staged)
                if fm.fileExists(atPath: target.path) {
                    _ = try fm.replaceItemAt(target, withItemAt: staged)
                } else { try fm.moveItem(at: staged, to: target) }
                return target
            } catch {
                try Task.checkCancellation()
                failure = error.localizedDescription
            }
        }
        throw LiteratureError(failure)
    }
}

extension Literature {
    struct Batch:Codable {var rows:[LiteratureItem];var failed:[String]}
    static func probe(_ q:String) async throws -> Batch {
        async let a=try? openAlex(q)
        async let b=try? crossref(q)
        async let c=try? arxiv(q)
        let all=await [a,b,c]
        try Task.checkCancellation()
        let names=["OpenAlex","Crossref","arXiv"]
        let failed=all.indices.filter{all[$0]==nil}.map{names[$0]}
        guard failed.count<3 else {throw LiteratureError("三个数据库均不可用，稍后重试")}
        let ordered=all.compactMap{$0?.sorted{($0.summary?.count ?? 0)>($1.summary?.count ?? 0)}}
        return Batch(rows:ranked(ordered,query:q),failed:failed)
    }
}
