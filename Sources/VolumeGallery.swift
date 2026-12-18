import SceneKit
import SwiftUI

/// Each volume has separate boards, a rounded spine, a paper block and gilt bands.
@MainActor private enum BindingArt {
    static let colors = [0x274b54,0x915541,0x32415e,0x496555,0x725164,0x976c3d]
    static func color(_ value:Int)->NSColor {
        NSColor(srgbRed:CGFloat(value>>16)/255,green:CGFloat((value>>8)&255)/255,blue:CGFloat(value&255)/255,alpha:1)
    }
    static func printCover(_ paper:ShelfPaper,_ base:NSColor,_ seed:Int)->NSImage {
        let size=NSSize(width:720,height:1000)
        let image=NSImage(size:size)
        image.lockFocus()
        defer {image.unlockFocus()}
        let bounds=CGRect(origin:.zero,size:size)
        NSGradient(starting:base.shadow(withLevel:0.35)!,ending:base.highlight(withLevel:0.16)!)!.draw(in:bounds,angle:64)
        let gold=color(0xefcd8f)
        gold.setFill()
        NSBezierPath(ovalIn:CGRect(x:441,y:370,width:124,height:124)).fill()
        if seed%3 == 2 {
            for n in 0..<21 {
                let a=CGFloat(n)*0.115
                let ring=NSBezierPath(ovalIn:CGRect(x:-267,y:-94,width:534,height:188))
                let tr=NSAffineTransform();tr.translateX(by:348,yBy:230);tr.rotate(byRadians:a)
                ring.transform(using:tr as AffineTransform)
                gold.withAlphaComponent(0.72).setStroke();ring.lineWidth=1.6;ring.stroke()
            }
        } else if seed%3 == 0 {
            for n in 0..<29 {
                let radius=CGFloat(n)*8+34
                let ring=NSBezierPath(ovalIn:CGRect(x:325-radius,y:145-radius,width:2*radius,height:2*radius))
                gold.withAlphaComponent(0.62).setStroke();ring.lineWidth=1.7;ring.stroke()
            }
        } else {
        for n in 0..<50 {
            let p=NSBezierPath()
            for x in stride(from:0,through:724,by:4) {
                let u=CGFloat(x)/720
                let k=CGFloat(n)
                let a=CGFloat(seed%29)*0.292
                let y=282-5.4*k+73*cos(6*u+a+0.045*k)+28*sin(14*u+k*0.08+a)+12*cos(24*u-k*0.14)
                let point=CGPoint(x:CGFloat(x),y:y)
                if x==0 {p.move(to:point)} else {p.line(to:point)}
            }
            gold.withAlphaComponent(n%7==0 ? 0.94:0.48).setStroke()
            p.lineWidth=n%7==0 ? 3:1.25;p.stroke()
        }
        }
        gold.withAlphaComponent(0.64).setStroke()
        let rule=NSBezierPath(rect:CGRect(x:44,y:26,width:650,height:948));rule.lineWidth=1.3;rule.stroke()
        func text(_ string:String,_ rect:CGRect,_ font:NSFont,_ tint:NSColor) {
            let style=NSMutableParagraphStyle()
            style.lineBreakMode = .byWordWrapping
            style.alignment = .left
            (string as NSString).draw(with:rect,options:[.usesLineFragmentOrigin,.usesFontLeading,.truncatesLastVisibleLine],attributes:[.font:font,.foregroundColor:tint,.paragraphStyle:style])
        }
        text("F O L I A R A     /     R E S E A R C H",CGRect(x:83,y:864,width:546,height:60),.systemFont(ofSize:22,weight:.semibold),gold)
        let fontSize:CGFloat=paper.title.count>140 ? 33:paper.title.count>100 ? 39:paper.title.count>50 ? 45:58
        text(paper.title,CGRect(x:80,y:524,width:580,height:310),NSFont(name:"Baskerville-SemiBold",size:fontSize) ?? .systemFont(ofSize:fontSize),color(0xfff7e5))
        NSGradient(colors:[.black.withAlphaComponent(0.3),.clear,.black.withAlphaComponent(0.25),.clear])?.draw(in:CGRect(x:0,y:0,width:44,height:1000),angle:0)
        return image
    }
    static func volume(_ paper:ShelfPaper,index:Int)->SCNNode {
        let book=SCNNode()
        let base=color(colors[index%colors.count])
        let gold=color(0xe7b96f)
        func piece(_ w:CGFloat,_ h:CGFloat,_ d:CGFloat,_ bevel:CGFloat,_ x:CGFloat,_ y:CGFloat,_ z:CGFloat,_ tint:NSColor)->SCNNode {
            let box=SCNBox(width:w,height:h,length:d,chamferRadius:bevel)
            box.chamferSegmentCount=4
            let m=SCNMaterial();m.diffuse.contents=tint;m.specular.contents=NSColor(white:0.13,alpha:1);m.shininess=0.22
            box.materials=[m]
            let node=SCNNode(geometry:box);node.position=SCNVector3(x,y,z);book.addChildNode(node)
            return node
        }
        _=piece(2.1,2.95,0.065,0.027,0,0,-0.175,base)
        _=piece(2.01,2.83,0.294,0.018,0,0,0,color(0xffedcc))
        for n in 0..<10 {_=piece(2.013,2.832,0.003,0,0,0,CGFloat(n)*0.028-0.127,color(0xcfb997))}
        let front=piece(2.1,2.95,0.065,0.025,0,0,0.175,base)
        // Hinge the cover at the spine, leaving the paper block in place.
        front.name="binding"
        front.pivot=SCNMatrix4MakeTranslation(-0.98,0,0)
        front.position.x = -0.98
        let face=SCNMaterial();face.diffuse.contents=printCover(paper,base,index+1);face.diffuse.mipFilter = .linear
        let edge=front.geometry!.firstMaterial!
        front.geometry?.materials=[face,edge,edge,edge,edge,edge]
        _=piece(0.16,2.95,0.413,0.078,-1.01,0,0,base)
        for y:CGFloat in [-1.27,-1.21,1.21,1.27] {
            _=piece(0.166,0.021,0.419,0.01,-1.01,y,0,gold)
        }
        _=piece(0.132,0.34,0.014,0.005,0.63,-1.39,0.125,gold)
        book.name=paper.id
        return book
    }
}

final class VolumeStage:SCNView {
    private var volumes=[String:SCNNode]()
    private var ordered=[String]()
    private var selected=""
    private var previous:[ShelfPaper]=[]
    private var moving=true
    var choose:((String)->Void)?
    var advance:((Int)->Void)?
    private var start:NSPoint?
    private var wheel:CGFloat=0
    private var lastEvent:TimeInterval=0
    private let cameraNode=SCNNode()
    private var tracking:NSTrackingArea?
    func prepare() {
        scene=SCNScene()
        backgroundColor = .clear
        antialiasingMode = .multisampling4X
        cameraNode.camera=SCNCamera()
        cameraNode.camera?.fieldOfView=29
        cameraNode.position=SCNVector3(0,0.55,7.65)
        cameraNode.eulerAngles.x = -0.073
        scene?.rootNode.addChildNode(cameraNode);pointOfView=cameraNode
        func lamp(_ kind:SCNLight.LightType,_ power:CGFloat,_ x:CGFloat,_ y:CGFloat,_ z:CGFloat) {
            let n=SCNNode();n.light=SCNLight();n.light?.type=kind;n.light?.intensity=power
            n.position=SCNVector3(x,y,z);n.look(at:SCNVector3Zero)
            scene?.rootNode.addChildNode(n)
        }
        lamp(.ambient,470,0,0,0);lamp(.directional,580,-4,6,5);lamp(.directional,275,5,3,-4)
        let shadow=NSImage(size:NSSize(width:400,height:128))
        shadow.lockFocus()
        let transform=NSAffineTransform()
        transform.scaleX(by:400/128.0,yBy:1)
        transform.concat()
        NSGradient(starting:NSColor.black.withAlphaComponent(0.38),ending:.clear)!.draw(fromCenter:NSPoint(x:64,y:64),radius:0,toCenter:NSPoint(x:64,y:64),radius:64,options:[])
        shadow.unlockFocus()
        let floor=SCNPlane(width:8,height:1.1)
        floor.firstMaterial?.diffuse.contents=shadow;floor.firstMaterial?.lightingModel = .constant
        let ground=SCNNode(geometry:floor);ground.position=SCNVector3(0,-1.59,-0.45)
        scene?.rootNode.addChildNode(ground)
    }
    func arrange(_ papers:[ShelfPaper],current:String,animate:Bool) {
        guard let index=papers.firstIndex(where:{$0.id==current}) else {return}
        guard previous != papers || selected != current || moving != animate else {return}
        moving=animate
        previous=papers;ordered=papers.map(\.id)
        let initial=selected.isEmpty
        selected=current
        var keep=Set<String>()
        let n=papers.count
        for offset in -min(3,n/2)...min(3,(n-1)/2) {
            let i=(index+offset+n)%n
            let paper=papers[i],id=paper.id
            keep.insert(id)
            let node:SCNNode
            if let v=volumes[id] {node=v}
            else {
                node=BindingArt.volume(paper,index:i)
                volumes[id]=node
                scene?.rootNode.addChildNode(node)
                node.position=SCNVector3(CGFloat(offset)*0.84,-0.52,-3.6)
                node.eulerAngles.y=CGFloat(offset)*0.25
                node.opacity=animate ? 0:1
            }
            let side:CGFloat=offset<0 ? -1:1
            let d=CGFloat(abs(offset))
            let x:CGFloat=offset==0 ? 0:side*(1.99+(d-1)*1.25)
            let y:CGFloat=offset==0 ? 0.04:-0.15
            let z:CGFloat=offset==0 ? 0.18:-0.68-d*0.48
            if animate && !initial && abs(node.position.x-x)>4 {
                let flight=CAKeyframeAnimation(keyPath:"position")
                flight.values=[NSValue(scnVector3:node.presentation.position),NSValue(scnVector3:SCNVector3(0,0.55,-4.8)),NSValue(scnVector3:SCNVector3(x,y,z))]
                flight.duration=0.48
                flight.calculationMode = .cubic
                node.addAnimation(flight,forKey:"behind")
            }
            SCNTransaction.begin()
            SCNTransaction.animationDuration=animate ? (initial ? 0.68:0.48):0
            SCNTransaction.animationTimingFunction=CAMediaTimingFunction(controlPoints:0.22,0.83,0.19,1)
            node.position=SCNVector3(x,y,z)
            node.eulerAngles=SCNVector3(-0.055,offset==0 ? 0.145:-side*0.82,0)
            node.opacity=1
            SCNTransaction.commit()
        }
        for id in volumes.keys.filter({!keep.contains($0)}) {volumes.removeValue(forKey:id)?.removeFromParentNode()}
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking {removeTrackingArea(tracking)}
        let area=NSTrackingArea(rect:.zero,options:[.mouseMoved,.mouseEnteredAndExited,.activeInKeyWindow,.inVisibleRect],owner:self,userInfo:nil)
        tracking=area;addTrackingArea(area)
    }
    private func lean(_ x:CGFloat,_ y:CGFloat) {
        guard moving,!opening else {return}
        SCNTransaction.begin();SCNTransaction.animationDuration=0.21
        volumes[selected]?.eulerAngles=SCNVector3(-0.055-y*0.24,0.145+x*0.43,0)
        SCNTransaction.commit()
    }
    override func mouseMoved(with event:NSEvent) {
        let p=convert(event.locationInWindow,from:nil)
        lean(p.x/max(1,bounds.width)-0.5,p.y/max(1,bounds.height)-0.5)
    }
    override func mouseExited(with event:NSEvent) {lean(0,0)}
    override func mouseDown(with event:NSEvent) {start=event.locationInWindow}
    override func mouseDragged(with event:NSEvent) {
        if let start {lean(max(-1,min(1,(event.locationInWindow.x-start.x)/150)),0)}
    }
    private var opening=false
    private func pick(_ id:String) {
        guard !opening else {return}
        guard moving,selected==id,let book=volumes[id],
              let cover=book.childNode(withName:"binding",recursively:false) else {choose?(id);return}
        opening=true
        SCNTransaction.begin()
        SCNTransaction.animationDuration=0.34
        SCNTransaction.animationTimingFunction=CAMediaTimingFunction(controlPoints:0.24,0.8,0.3,1)
        book.position.z=1.48
        book.eulerAngles=SCNVector3(-0.04,0,0)
        cover.eulerAngles.y = -1.17
        SCNTransaction.commit()
        DispatchQueue.main.asyncAfter(deadline:.now()+0.34) { [weak self,weak book,weak cover] in
            guard let self else {return}
            self.opening=false
            if self.selected==id && self.window != nil && !self.isHiddenOrHasHiddenAncestor {self.choose?(id)}
            SCNTransaction.begin()
            SCNTransaction.animationDuration=0.23
            cover?.eulerAngles.y=0
            if self.selected==id {book?.position.z=0.18;book?.eulerAngles.y=0.145}
            SCNTransaction.commit()
        }
    }
    override func mouseUp(with event:NSEvent) {
        defer {start=nil}
        if let start,abs(start.x-event.locationInWindow.x)>35 {advance?(start.x>event.locationInWindow.x ? 1:-1);lean(0,0);return}
        var hit=hitTest(convert(event.locationInWindow,from:nil),options:[:]).first?.node
        while let node=hit {
            if let id=node.name,ordered.contains(id) {pick(id);return}
            hit=node.parent
        }
    }
    override func scrollWheel(with event:NSEvent) {
        if !event.momentumPhase.isEmpty {return}
        let x=event.scrollingDeltaX,y=event.scrollingDeltaY
        if event.timestamp-lastEvent<0.26 {return}
        wheel += abs(x)>abs(y) ? x:y
        if abs(wheel)>(event.hasPreciseScrollingDeltas ? 20:0) {advance?(wheel<0 ? 1:-1);wheel=0;lastEvent=event.timestamp}
    }
}

struct VolumeGallery:NSViewRepresentable {
    let papers:[ShelfPaper]
    let current:String
    let choose:(String)->Void
    let advance:(Int)->Void
    @AppStorage("FolioStill") var still=false
    @Environment(\.accessibilityReduceMotion) var reduce
    func makeNSView(context:Context)->VolumeStage {
        let v=VolumeStage(frame:.zero,options:nil);v.prepare();return v
    }
    func updateNSView(_ view:VolumeStage,context:Context) {
        view.choose=choose;view.advance=advance
        view.arrange(papers,current:current,animate:!still && !reduce)
    }
}
