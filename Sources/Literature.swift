import Foundation
import PDFKit

struct LiteratureError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

struct LiteratureItem: Identifiable {
    let id: String
    let title: String
    let authors: [String]
    let date: String
    let doi: String
    let source: URL?
    let pdfs: [URL]
    var attachment: URL? = nil
    var zoteroType = "journalArticle"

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
            struct Location: Decodable { let is_oa: Bool?; let pdf_url, landing_page_url: String? }
            struct Authorship: Decodable { struct Author: Decodable { let display_name: String? }; let author: Author? }
            let id: String
            let display_name, type: String?
            let doi: String?
            let publication_year: Int?
            let authorships: [Authorship]
            let primary_location, best_oa_location: Location?
            let locations: [Location]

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
                    source: LiteratureItem.web(doi) ?? LiteratureItem.web(primary_location?.landing_page_url) ?? LiteratureItem.web(id), pdfs: pdfs, zoteroType: types[type ?? ""] ?? "document")
            }
        }
        let results: [Work]
    }

    static func search(_ query: String) async throws -> [LiteratureItem] {
        var url = URLComponents(string: "https://api.openalex.org/works")!
        url.queryItems = [URLQueryItem(name: "search", value: query), URLQueryItem(name: "per_page", value: "25"),
                          URLQueryItem(name: "select", value: "id,display_name,type,doi,publication_year,authorships,primary_location,best_oa_location,locations")]
        let (data, response) = try await URLSession.shared.data(from: url.url!)
        try check(response, service: "OpenAlex")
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
