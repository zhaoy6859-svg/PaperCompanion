import AppKit

/// Scalable icon. The sun and layered pages echo the reading landscape.
enum FolioArt {
    static func plate(_ rect:CGRect) {
        let edge = NSBezierPath(roundedRect:rect,xRadius:19,yRadius:19)
        NSGradient(colors:[Folio.mist,NSColor.white,Folio.glow])?.draw(in:edge,angle:55)
        let sun = NSBezierPath(ovalIn:CGRect(x:36,y:22,width:28,height:28))
        NSGradient(colors:[Folio.glow,Folio.accent])?.draw(in:sun,angle:90)
        for offset:CGFloat in [8,4,0] {
            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.2)
            shadow.shadowOffset = NSSize(width:0,height:-1)
            shadow.shadowBlurRadius = 3
            shadow.set()
            for sign:CGFloat in [-1,1] {
                let leaf = NSBezierPath()
                func point(_ x:CGFloat,_ y:CGFloat)->CGPoint { CGPoint(x:50+sign*x,y:y+offset) }
                leaf.move(to:point(1,50))
                leaf.curve(to:point(28,43),controlPoint1:point(11,42),controlPoint2:point(19,41))
                leaf.line(to:point(28,65))
                leaf.curve(to:point(1,72),controlPoint1:point(18,64),controlPoint2:point(9,65))
                leaf.close()
                let paper = offset == 0 ? NSColor.white : NSColor(srgbRed:0.60,green:0.68,blue:0.72,alpha:1)
                NSGradient(colors:[paper,offset == 0 ? Folio.mist:paper])?.draw(in:leaf,angle:90)
            }
            NSGraphicsContext.restoreGraphicsState()
        }
    }
}
