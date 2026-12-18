import Foundation

enum TranslationPDF {
    static func images(doc:PaperDoc,pages:[Int:String])->[String:Data] {
        var result = [String:Data]()
        for (page,text) in pages where text.range(of:#"(?:图|Fig(?:ure)?\.?)\s*\d+"#,options:[.regularExpression,.caseInsensitive]) != nil {
            for (number,image) in PaperFigures.read(doc.url,page:page) {
                result["pc-\(page)-\(number).png"] = image
            }
        }
        return result
    }
    /// Kept as the entry point used by the translation column.
    static func source(doc: PaperDoc, pages: [Int: String], language: String) -> String {
        TranslationTeX.document(doc: doc, pages: pages, language: language)
    }
}
