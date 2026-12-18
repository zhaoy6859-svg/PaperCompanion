import AppKit
@main struct FolioIcon {
    static func main() throws {
        let folder = URL(fileURLWithPath: "build/Folio.iconset")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for size in [16,32,128,256,512] {
            for scale in 1...2 {
                let n = size * scale
                let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
                NSAppearance(named: .aqua)!.performAsCurrentDrawingAppearance {
                    let t = NSAffineTransform()
                    t.translateX(by: 0, yBy: CGFloat(n))
                    t.scaleX(by: CGFloat(n)/100, yBy: -CGFloat(n)/100)
                    t.concat()
                    let frame = CGRect(x: 7, y: 7, width: 86, height: 86)
                    NSBezierPath(roundedRect: frame, xRadius: 19, yRadius: 19).addClip()
                    NSGraphicsContext.current?.imageInterpolation = .high
                    let upright = NSAffineTransform(); upright.translateX(by:0,yBy:100); upright.scaleX(by:1,yBy:-1); upright.concat()
                    NSImage(contentsOfFile:"tools/FlowF.png")!.draw(in:frame)
                }
                NSGraphicsContext.restoreGraphicsState()
                let name = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
                try rep.representation(using:.png, properties:[:])!.write(to:folder.appendingPathComponent(name))
            }
        }
    }
}
