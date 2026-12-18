import Foundation

@main struct DiscoveryTests {
    @MainActor static func main() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        setenv("PAPER_COMPANION_HOME", root.path, 1)
        Store.prepare()
        defer { try? FileManager.default.removeItem(at: root) }
        let browser = LiteratureBrowser()
        let paper = LiteratureItem(id:"one", title:"Retrieval", authors:["Test"], date:"2026", doi:"10.1/test", source:nil, pdfs:[])
        let other = LiteratureItem(id:"two", title:"Retrieval in practice", authors:["Test"], date:"2025",doi:"",source:nil,pdfs:[])
        let ranked = Literature.ranked([[other],[paper,paper]],query:"retrieval")
        assert(ranked.count == 2 && ranked.first?.id == paper.id)
        browser.hits = [paper]
        browser.lastSearch = "retrieval"
        browser.toggleTracking()
        browser.toggleFavorite(paper)
        let saved = LiteratureBrowser()
        saved.select(.favorites)
        assert(saved.rows.first?.id == paper.id && saved.topics == ["retrieval"])
        saved.filter = "nonexistent"
        assert(saved.rows.isEmpty)
        saved.toggleFavorite(paper)
        saved.lastSearch = "retrieval"
        saved.toggleTracking()
        let empty = LiteratureBrowser()
        assert(!empty.favorite(paper) && empty.topics.isEmpty)
        print("PASS: local favorites, filtering and tracked queries survive restart")
    }
}
