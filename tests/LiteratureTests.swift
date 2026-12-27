import Foundation
import SQLite3
import JavaScriptCore

@main struct LiteratureTests {
    static func main() async throws {
        // Exercise the actual WebKit payload against the native Codable contract.
        let js = JSContext()!
        js.evaluateScript(try String(contentsOfFile:"Resources/Chat/studio-core.js", encoding:.utf8))
        for kind in ["", "preprint"] {
            let value = js.evaluateScript("fileKey({id:'w1',title:'Paper',pdfs:['https://example.org/a.pdf'],zoteroType:'\(kind)'})")!.toString()!
            let decoded = try JSONDecoder().decode(LiteratureItem.self,from:Data(value.utf8))
            precondition(decoded.zoteroType == (kind.isEmpty ? "journalArticle" : kind))
            precondition(decoded.pdfs.first?.host == "example.org")
        }
        let local = js.evaluateScript("fileKey({local:true,id:'library-id'})")!.toString()
        precondition(local == "library-id")
        print("PASS: Studio remote, legacy and local full-text payloads")
        let fm = FileManager.default
        let fixture = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: fixture, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: fixture) }
        var db: OpaquePointer?
        precondition(sqlite3_open(fixture.appendingPathComponent("zotero.sqlite").path, &db) == SQLITE_OK)
        defer { sqlite3_close(db) }
        func execute(_ sql: String) {
            precondition(sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK, String(cString: sqlite3_errmsg(db)))
        }
        execute("""
        CREATE TABLE libraries(libraryID, type); INSERT INTO libraries VALUES (1,'user');
        CREATE TABLE items(itemID INTEGER PRIMARY KEY, libraryID, key, itemTypeID, dateModified);
        INSERT INTO items VALUES (1,1,'paper',1,'2026'),(2,1,'missing',2,'2026'),(3,1,'online',1,'2026');
        CREATE TABLE itemTypes(itemTypeID, typeName); INSERT INTO itemTypes VALUES (1,'journalArticle'),(2,'attachment');
        CREATE TABLE fields(fieldID,fieldName); INSERT INTO fields VALUES(1,'title'),(2,'DOI');
        CREATE TABLE itemData(itemID,fieldID,valueID); INSERT INTO itemData VALUES(1,1,1),(1,2,2),(3,1,3);
        CREATE TABLE itemDataValues(valueID,value); INSERT INTO itemDataValues VALUES(1,'Paper A'),(2,'10.0000/test'),(3,'Metadata only');
        CREATE TABLE deletedItems(itemID);
        CREATE TABLE itemCreators(itemID,creatorID,orderIndex); CREATE TABLE creators(creatorID,firstName,lastName);
        CREATE TABLE itemAttachments(itemID,parentItemID,contentType,path);
        INSERT INTO itemAttachments VALUES(2,1,'application/pdf','storage:paper.pdf');
        """)
        let first = try await ZoteroCatalog.sync(fixture)
        precondition(first.count == 2 && first.allSatisfy { $0.attachment == nil })
        let storage = fixture.appendingPathComponent("storage/missing")
        try fm.createDirectory(at: storage, withIntermediateDirectories: true)
        try Data().write(to: storage.appendingPathComponent("paper.pdf"))
        execute("UPDATE itemDataValues SET value='Revised title' WHERE valueID=1; INSERT INTO deletedItems VALUES(3);")
        let second = try await ZoteroCatalog.sync(fixture)
        precondition(second.count == 1 && second[0].title == "Revised title" && second[0].attachment != nil)
        precondition(ZoteroCatalog.contains(second[0], in: first))
        execute("INSERT INTO deletedItems VALUES(2);")
        let withoutAttachment = try await ZoteroCatalog.sync(fixture)
        precondition(withoutAttachment[0].attachment == nil)
        print("PASS: Zotero refresh observes title edits, new local PDFs, trashed items and attachments; DOI deduplication")
    }
}
