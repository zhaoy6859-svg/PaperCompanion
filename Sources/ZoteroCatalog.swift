import Foundation
import SQLite3

enum ZoteroCatalog {
    static var defaultDirectory: URL { FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Zotero") }

    static let localServer = URL(string: "http://127.0.0.1:23119")!
    private enum DatabaseError: Error { case locked }

    /// Offline SQLite and the running desktop API both expose the personal library.
    static func sync(_ folder: URL, server: URL = localServer) async throws -> [LiteratureItem] {
        do { return try await Task.detached { try read(folder) }.value }
        catch DatabaseError.locked { return try await readLive(server: server) }
    }

    private struct APIItem: Decodable {
        struct Fields: Decodable {
            struct Creator: Decodable {
                let name, firstName, lastName: String?
                var label: String { name ?? [firstName, lastName].compactMap { $0 }.joined(separator: " ") }
            }
            let itemType: String
            let parentItem, title, date, DOI, url, path, contentType: String?
            let creators: [Creator]?
        }
        struct Link: Decodable { let href: String? }
        let key: String
        let data: Fields
        let links: [String: Link]?
    }

    private static func readLive(server: URL) async throws -> [LiteratureItem] {
        var all: [APIItem] = []
        var version: String?
        while true {
            try Task.checkCancellation()
            var url = URLComponents(url: server.appendingPathComponent("api/users/0/items"), resolvingAgainstBaseURL: false)!
            url.queryItems = [URLQueryItem(name: "limit", value: "100"), URLQueryItem(name: "start", value: String(all.count))]
            var request = URLRequest(url: url.url!)
            request.cachePolicy = .reloadIgnoringLocalCacheData
            let (data, response) = try await URLSession.shared.data(for: request)
            let http = response as? HTTPURLResponse
            if http?.statusCode == 403 { throw LiteratureError("请在 Zotero 设置 → 高级中启用本机 API，或退出 Zotero 后刷新。") }
            try Literature.check(response, service: "Zotero 本机 API")
            let nextVersion = http?.value(forHTTPHeaderField: "Last-Modified-Version")
            if let version, nextVersion != version { throw LiteratureError("同步期间文献库发生变化，请刷新重试。") }
            version = nextVersion
            let page = try JSONDecoder().decode([APIItem].self, from: data)
            all += page
            if page.count < 100 { break }
        }
        var files: [String: URL] = [:]
        for row in all where row.data.itemType == "attachment" && row.data.contentType == "application/pdf" {
            let local = row.links?["enclosure"]?.href.flatMap(URL.init(string:))
            let linked = row.data.path.flatMap { $0.hasPrefix("/") ? URL(fileURLWithPath: $0) : nil }
            if let file = local ?? linked, file.isFileURL, FileManager.default.isReadableFile(atPath: file.path) {
                files[row.data.parentItem ?? row.key] = file
            }
        }
        return all.compactMap { row in
            let d = row.data
            guard d.parentItem == nil, !["note", "annotation"].contains(d.itemType),
                  d.itemType != "attachment" || files[row.key] != nil,
                  let title = d.title, !title.isEmpty else { return nil }
            let doi = d.DOI ?? ""
            return LiteratureItem(id: row.key, title: title, authors: (d.creators ?? []).map { $0.label },
                date: d.date ?? "", doi: doi, source: LiteratureItem.web(d.url) ?? (doi.isEmpty ? nil : LiteratureItem.web("https://doi.org/" + doi)),
                pdfs: [], attachment: files[row.key])
        }
    }

    // A single read transaction sees a consistent snapshot, including committed WAL entries.
    static func read(_ folder: URL) throws -> [LiteratureItem] {
        var db: OpaquePointer?
        let opened = sqlite3_open_v2(folder.appendingPathComponent("zotero.sqlite").path, &db, SQLITE_OPEN_READONLY, nil)
        defer { sqlite3_close(db) }
        guard opened == SQLITE_OK else { throw LiteratureError("找不到 Zotero 数据库，请选择含 zotero.sqlite 的目录。") }
        sqlite3_busy_timeout(db, 350)
        let sql = """
        WITH fields_by_item AS (
          SELECT d.itemID,
            max(CASE f.fieldName WHEN 'title' THEN v.value END) AS title,
            max(CASE f.fieldName WHEN 'DOI' THEN v.value END) AS doi,
            max(CASE f.fieldName WHEN 'date' THEN v.value END) AS date,
            max(CASE f.fieldName WHEN 'url' THEN v.value END) AS url
          FROM itemData d JOIN fields f USING(fieldID) JOIN itemDataValues v USING(valueID)
          WHERE f.fieldName IN ('title','DOI','date','url') GROUP BY d.itemID
        )
        SELECT i.libraryID || '/' || i.key, t.title, t.doi, t.date, t.url,
          (SELECT group_concat(name, char(31)) FROM (
             SELECT trim(c.firstName || ' ' || c.lastName) AS name FROM itemCreators ic
             JOIN creators c USING(creatorID) WHERE ic.itemID=i.itemID ORDER BY ic.orderIndex)),
          a.key, a.path
        FROM items i JOIN itemTypes k USING(itemTypeID) JOIN fields_by_item t USING(itemID)
        LEFT JOIN (
          SELECT items.key, ia.path, coalesce(ia.parentItemID,ia.itemID) parent
          FROM itemAttachments ia JOIN items USING(itemID)
          WHERE (ia.contentType='application/pdf' OR lower(ia.path) LIKE '%.pdf')
            AND NOT EXISTS (SELECT 1 FROM deletedItems d WHERE d.itemID=ia.itemID)
        ) a ON a.parent=i.itemID
        WHERE i.libraryID IN (SELECT libraryID FROM libraries WHERE type='user') AND k.typeName NOT IN ('note','annotation') AND t.title IS NOT NULL
          AND (k.typeName!='attachment' OR a.parent=i.itemID)
          AND NOT EXISTS (SELECT 1 FROM deletedItems d WHERE d.itemID=i.itemID)
        ORDER BY i.dateModified DESC, i.itemID, a.key
        """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else {
            if [SQLITE_BUSY, SQLITE_LOCKED].contains(sqlite3_errcode(db)) { throw DatabaseError.locked }
            throw LiteratureError("无法读取 Zotero 题录：" + String(cString: sqlite3_errmsg(db)))
        }
        defer { sqlite3_finalize(statement) }
        func field(_ i: Int32) -> String { sqlite3_column_text(statement, i).map { String(cString: $0) } ?? "" }
        var papers: [LiteratureItem] = []
        var code = sqlite3_step(statement)
        while code == SQLITE_ROW {
            let id = field(0), doi = field(2), key = field(6), path = field(7)
            var file: URL?
            if path.hasPrefix("storage:") {
                let storage = folder.appendingPathComponent("storage").appendingPathComponent(key)
                let candidate = storage.appendingPathComponent(String(path.dropFirst(8))).standardizedFileURL
                if candidate.path.hasPrefix(storage.standardizedFileURL.path + "/") { file = candidate }
            } else if path.hasPrefix("/") { file = URL(fileURLWithPath: path) }
            if let candidate = file, !FileManager.default.isReadableFile(atPath: candidate.path) { file = nil }
            if papers.last?.id == id {
                if papers[papers.count - 1].attachment == nil { papers[papers.count - 1].attachment = file }
            } else {
                papers.append(LiteratureItem(id: id, title: field(1), authors: field(5).components(separatedBy: "\u{1f}").filter { !$0.isEmpty },
                    date: field(3), doi: doi, source: LiteratureItem.web(field(4)) ?? (doi.isEmpty ? nil : LiteratureItem.web("https://doi.org/" + doi)),
                    pdfs: [], attachment: file))
            }
            code = sqlite3_step(statement)
        }
        if [SQLITE_BUSY, SQLITE_LOCKED].contains(code) { throw DatabaseError.locked }
        guard code == SQLITE_DONE else { throw LiteratureError("Zotero 读取中断：" + String(cString: sqlite3_errmsg(db))) }
        return papers
    }

    static func contains(_ item: LiteratureItem, in records: [LiteratureItem]) -> Bool {
        records.contains { other in
            if !item.doi.isEmpty && !other.doi.isEmpty { return item.doi.caseInsensitiveCompare(other.doi) == .orderedSame }
            return item.title.caseInsensitiveCompare(other.title) == .orderedSame && !item.date.isEmpty && other.date.contains(item.date)
        }
    }

    static func save(_ item: LiteratureItem, endpoint: URL = URL(string: "http://127.0.0.1:23119/connector/saveItems")!) async throws {
        let page = item.source?.absoluteString ?? item.id
        let record: [String: Any] = ["itemType": item.zoteroType, "id": "1", "title": item.title, "date": item.date, "DOI": item.doi,
            "url": page, "creators": item.authors.map { ["creatorType": "author", "name": $0] }, "attachments": []]
        var request = URLRequest(url: endpoint, timeoutInterval: 15)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("3", forHTTPHeaderField: "X-Zotero-Connector-API-Version")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["sessionID": UUID().uuidString, "uri": page, "items": [record]])
        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            try Literature.check(response, service: "Zotero Connector")
        } catch let error as URLError where error.code == .cannotConnectToHost {
            throw LiteratureError("请先打开 Zotero 桌面端，再点存入 Zotero。")
        }
    }
}
