import AppKit
import QuartzCore

@MainActor enum FolioMotion {
    static var active:Bool {
        !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion && !UserDefaults.standard.bool(forKey:"FolioStill")
    }
    static func liftLandscape(_ root:NSView,_ source:CGRect) {
        guard active,let host=root.layer,source.width>50,source.height>50,
              let buffer=root.bitmapImageRepForCachingDisplay(in:source) else {return}
        root.cacheDisplay(in:source,to:buffer)
        let card=CALayer()
        card.frame=source;card.contents=buffer.cgImage;card.cornerRadius=28;card.masksToBounds=true
        host.addSublayer(card)
        var end=CATransform3DIdentity
        end.m34 = -1/1500
        end=CATransform3DTranslate(end,root.bounds.midX-source.midX,root.bounds.midY-source.midY,70)
        end=CATransform3DRotate(end,-0.11,0,1,0)
        let expansion=min(root.bounds.width/source.width,root.bounds.height/source.height)
        end=CATransform3DScale(end,expansion,expansion,1)
        vanish(card,end,0.24)
    }
    static func entrance(_ view:NSView,side:Bool = false,footer:Bool = false) {
        guard active,view.window?.isVisible == true,!view.isHidden else {return}
        view.wantsLayer = true
        guard let layer = view.layer else {return}
        let w = view.bounds.width
        var pose = CATransform3DIdentity
        pose.m34 = -1/1400
        pose = CATransform3DTranslate(pose,footer ? 0:side ? -w*0.18 : -w*0.19,footer ? -45:0,side ? -60:-110)
        pose = CATransform3DRotate(pose,footer ? 0.28:side ? -0.42:0.14,footer ? 1:0,footer ? 0:1,0)
        let scale:CGFloat = footer ? 0.88:side ? 0.98:0.62
        pose = CATransform3DScale(pose,scale,scale,1)
        let duration = side ? 0.38:0.46
        tween(layer,"transform",NSValue(caTransform3D:pose),NSValue(caTransform3D:CATransform3DIdentity),duration)
        let fade=CAKeyframeAnimation(keyPath:"opacity")
        fade.values = [0,0,1]
        fade.keyTimes = [0,side ? 0.04:0.24,1]
        fade.duration=duration*0.83
        layer.add(fade,forKey:"folio.opacity")
    }
    static func tween(_ layer:CALayer,_ key:String,_ start:Any,_ end:Any,_ seconds:Double) {
        let a = CABasicAnimation(keyPath:key)
        a.fromValue=start;a.toValue=end;a.duration=seconds
        a.timingFunction=CAMediaTimingFunction(controlPoints:0.2,0.72,0.21,1)
        layer.add(a,forKey:"folio."+key)
    }
    static func glide(_ view:NSView,from source:NSPoint,reverse:Bool) {
        guard active,let window=view.window else {return}
        view.wantsLayer=true
        guard let layer=view.layer else {return}
        let center=window.convertPoint(toScreen:view.convert(CGPoint(x:view.bounds.midX,y:view.bounds.midY),to:nil))
        var pose=CATransform3DIdentity
        pose.m34 = -1/1500
        pose=CATransform3DTranslate(pose,(source.x-center.x)*0.85,(source.y-center.y)*0.85,-80)
        pose=CATransform3DRotate(pose,0.16,1,0,0)
        pose=CATransform3DScale(pose,0.28,0.28,1)
        let start=NSValue(caTransform3D:pose),end=NSValue(caTransform3D:CATransform3DIdentity)
        tween(layer,"transform",reverse ? end:start,reverse ? start:end,reverse ? 0.21:0.38)
        tween(layer,"opacity",reverse ? 1:0,reverse ? 0:1,reverse ? 0.21:0.3)
    }
    static func fold(_ view:NSView,side:Bool) {
        guard active,let root = view.window?.contentView,let host=root.layer,!view.isHidden,
              let buffer=view.bitmapImageRepForCachingDisplay(in:view.bounds) else {return}
        view.cacheDisplay(in:view.bounds,to:buffer)
        let sheet = CALayer()
        sheet.contents=buffer.cgImage
        sheet.frame=view.convert(view.bounds,to:root)
        sheet.cornerRadius=22;sheet.masksToBounds=true
        host.addSublayer(sheet)
        var end = CATransform3DIdentity
        end.m34 = -1/1400
        end=CATransform3DTranslate(end,-view.bounds.width*(side ? 0.18:0.19),0,-110)
        end=CATransform3DRotate(end,side ? -0.42:0.14,0,1,0)
        if !side { end=CATransform3DScale(end,0.6,0.6,1) }
        vanish(sheet,end,0.36)
    }
    private static func vanish(_ layer:CALayer,_ end:CATransform3D,_ seconds:Double) {
        CATransaction.begin();CATransaction.setDisableActions(true)
        layer.opacity=0
        tween(layer,"transform",NSValue(caTransform3D:CATransform3DIdentity),NSValue(caTransform3D:end),seconds)
        tween(layer,"opacity",1,0,seconds)
        CATransaction.commit()
        DispatchQueue.main.asyncAfter(deadline:.now()+seconds) { layer.removeFromSuperlayer() }
    }
    static func note(_ view:NSView) {
        guard active,let window=view.window,let root=window.contentView,let host=root.layer else {return}
        let start = root.convert(window.mouseLocationOutsideOfEventStream,from:nil)
        let end = CGPoint(x:root.bounds.midX+102,y:root.isFlipped ? root.bounds.maxY-38:38)
        let slip=CALayer()
        slip.bounds=CGRect(x:0,y:0,width:44,height:54);slip.position=start
        slip.backgroundColor=Folio.glow.cgColor;slip.cornerRadius=8;slip.shadowOpacity=0.15
        for y in [15,24,33] {
            let rule=CALayer();rule.frame=CGRect(x:9,y:y,width:26,height:2)
            rule.backgroundColor=NSColor.brown.withAlphaComponent(0.48).cgColor;slip.addSublayer(rule)
        }
        host.addSublayer(slip)
        let arc = CGMutablePath();arc.move(to:start)
        arc.addQuadCurve(to:end,control:CGPoint(x:end.x,y:start.y))
        let flight=CAKeyframeAnimation(keyPath:"position");flight.path=arc;flight.duration=0.56
        slip.add(flight,forKey:"collect")
        vanish(slip,CATransform3DScale(CATransform3DMakeRotation(0.45,0,0,1),0.28,0.28,1),0.56)
    }
    static func illuminate(_ view:NSView,_ rect:CGRect,stroke:Bool) {
        guard active,view.bounds.intersects(rect) else {return}
        view.wantsLayer=true
        let glow=CALayer()
        glow.frame=rect;glow.cornerRadius=4
        glow.backgroundColor=Folio.glow.withAlphaComponent(stroke ? 0.58:0.35).cgColor
        view.layer?.addSublayer(glow)
        if stroke {
            let mask=CALayer();mask.frame=glow.bounds;mask.backgroundColor=NSColor.white.cgColor
            glow.mask=mask
            tween(mask,"position.x",-rect.width/2,rect.width/2,0.38)
        }
        vanish(glow,CATransform3DIdentity,0.95)
    }
}
