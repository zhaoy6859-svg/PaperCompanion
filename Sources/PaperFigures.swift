import PDFKit

/// Match numbered captions to the visual area immediately above them.
enum PaperFigures {
    static func read(_ url:URL, page index:Int) -> [String:Data] {
        locate(url,page:index).mapValues { $0.1 }
    }
    static func locate(_ url:URL,page index:Int,includeTables:Bool=false) -> [String:(CGRect,Data)] {
        guard let pdf = PDFDocument(url:url), let page = pdf.page(at:index), page.rotation == 0 else { return [:] }
        let box = page.bounds(for:.cropBox)
        guard box.width > 0, box.height > 0 else { return [:] }
        let lines = (page.selection(for:box)?.selectionsByLine() ?? []).map {
            (($0.string ?? "").trimmingCharacters(in:.whitespaces),$0.bounds(for:page))
        }
        var result = [String:(CGRect,Data)]()
        for (line,rect) in lines {
            let table = line.lowercased().hasPrefix("table") || line.hasPrefix("表")
            guard !table || includeTables else {continue}
            guard let match = line.range(of:#"^(?:Figure|Fig\.?|图|Table|表)\s*\d+[.:：。]"#,options:[.regularExpression,.caseInsensitive]) else { continue }
            let number = line[match].filter(\.isNumber)
            let left = rect.minX > box.midX-10 ? box.midX:box.minX
            let right = left == box.minX && rect.maxX < box.midX && lines.contains(where: { $0.1.minX > box.midX && $0.1.minY > rect.maxY && $0.1.minY < rect.maxY+55 && $0.0.count>32 }) ? box.midX:box.maxX
            let above = lines.filter { text,r in
                // A spanning caption separates both columns even if its centre is in just one.
                let overlap = min(right,r.maxX)-max(left,r.minX)
                guard overlap > min(8,r.width*0.5), r.minY > rect.maxY+4 else {return false}
                let separator = text.range(of:#"^(?:Figure|Fig\.?|Table|图|表)\s*\d+[.:：。]"#,options:[.regularExpression,.caseInsensitive]) != nil
                return separator || text.count > 32 || (text.count > 12 && abs(r.minX-rect.minX)<2 && r.height>=8) || (r.minY>box.maxY-54 && r.height>6)
            }.map { $0.1.minY }.min() ?? box.maxY-18
            let bottom = rect.maxY+2
            var crop = CGRect(x:left,y:bottom,width:right-left,height:above-bottom-3).intersection(box)
            if table {
                let below = lines.map { $0.1 }.filter { $0.minY < rect.minY-2 }.sorted { $0.maxY > $1.maxY }
                var end = rect.minY
                for row in below {
                    if end-row.maxY > 18 && rect.minY-end > 40 {break}
                    if row.minY < box.minY+36 {break}
                    end=min(end,row.minY)
                }
                crop=CGRect(x:box.minX,y:end-4,width:box.width,height:rect.maxY-end+6).intersection(box)
            }
            guard crop.height > 38, crop.width > 30, crop.height < box.height*0.91 else {continue}
            let scale = min(3.2,1900/max(crop.width,crop.height))
            let width = Int(crop.width*scale), height = Int(crop.height*scale)
            guard let ctx = CGContext(data:nil,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue),let raw = ctx.data, let ref = page.pageRef else {continue}
            ctx.setFillColor(gray:1,alpha:1)
            ctx.fill(CGRect(x:0,y:0,width:width,height:height))
            ctx.scaleBy(x:scale,y:scale)
            ctx.translateBy(x:-crop.minX,y:-crop.minY)
            ctx.drawPDFPage(ref)
            let pixels = raw.assumingMemoryBound(to:UInt8.self)
            var x1=width,x2=0,y1=height,y2=0
            for y in stride(from:0,to:height,by:2) {
                for x in stride(from:0,to:width,by:2) {
                    let i = (y*width+x)*4
                    if min(pixels[i],pixels[i+1],pixels[i+2]) < 232 {
                        x1=min(x,x1);x2=max(x,x2);y1=min(y,y1);y2=max(y,y2)
                    }
                }
            }
            guard y2-y1 > 30, x2-x1 > 40, let image = ctx.makeImage()?.cropping(to:CGRect(x:x1-6,y:y1-6,width:x2-x1+13,height:y2-y1+13)) else {continue}
            if let data=NSBitmapImageRep(cgImage:image).representation(using:.png,properties:[:]) {
                result[(table ? "T":"")+String(number)] = (crop,data)
            }
        }
        return result
    }
}
