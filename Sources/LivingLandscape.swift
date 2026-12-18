import SwiftUI

private final class Look: ObservableObject {
    @Published var offset = CGPoint.zero
}

struct LivingLandscape:View {
    static func hour(_ date:Date)->Int {
        #if STUDIO_TEST
        if let raw=ProcessInfo.processInfo.environment["STUDIO_HOUR"],let hour=Int(raw) {return hour}
        #endif
        return Calendar.current.component(.hour,from:date)
    }
    let fraction:Double
    let visible:Bool
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.colorScheme) private var scheme
    @AppStorage("FolioStill") private var still = false
    @StateObject private var eye = Look()
    var body:some View {
        let paused = !visible || reduce || still
        TimelineView(.animation(minimumInterval:paused ? 60:1/20,paused:!visible)) { frame in
            Canvas { context,size in
                let hour = Self.hour(frame.date)
                let night = hour < 5 || hour >= 20
                let dark = night || scheme == .dark
                let t = reduce || still ? 0 : frame.date.timeIntervalSinceReferenceDate
                let scene = Valley(w:size.width,h:size.height,t:t,hour:hour,dark:dark,eye:paused ? .zero:eye.offset)
                scene.draw(&context,fraction)
            }
        }
        .onContinuousHover { phase in
            guard !paused else {return}
            switch phase {
            case .active(let point): eye.offset = point
            case .ended: eye.offset = .zero
            }
        }
    }
}

private struct Valley {
    let w,h,t:CGFloat
    let hour:Int
    let dark:Bool
    let eye:CGPoint
    func rgb(_ x:Int)->Color { Color(red:Double(x>>16)/255,green:Double((x>>8)&255)/255,blue:Double(x&255)/255) }
    func draw(_ c:inout GraphicsContext,_ fraction:Double) {
        let sky,haze,rock,water,light:Color
        switch hour {
        case 5..<9: (sky,haze,rock,water,light) = (rgb(0xbed8e5),rgb(0xffecd6),rgb(0x324f62),rgb(0x8aafba),rgb(0xffcb72))
        case 9..<12: (sky,haze,rock,water,light) = (rgb(0xbeddea),rgb(0xfff3e0),rgb(0x275368),rgb(0x83b8bd),rgb(0xffd888))
        case 12..<17: (sky,haze,rock,water,light) = (rgb(0xc2e2ed),rgb(0xfbf6de),rgb(0x255456),rgb(0x76b7ae),rgb(0xffe19a))
        case 17..<20: (sky,haze,rock,water,light) = (rgb(0xdccbd9),rgb(0xffdec2),rgb(0x494660),rgb(0xaca1ae),rgb(0xff9962))
        default: (sky,haze,rock,water,light) = (rgb(0x132040),rgb(0x627592),rgb(0x0b1d36),rgb(0x2a4565),rgb(0xc6ddff))
        }
        let night = hour < 5 || hour >= 20
        let dx = eye == .zero ? 0 : eye.x/w-0.5
        let dy = eye == .zero ? 0 : eye.y/h-0.5
        let arc = sin((CGFloat(hour)-5)*CGFloat.pi/15)
        let sun = CGPoint(x:w*(0.78-0.09*arc)-dx*3,y:h*(night ? 0.19:0.29-arc*0.14)-dy*3)
        let full = Path(CGRect(x:0,y:0,width:w,height:h))
        let shore = h*0.515
        c.fill(full,with:.linearGradient(Gradient(colors:[sky,haze,water]),startPoint:.zero,endPoint:CGPoint(x:0,y:h*0.84)))
        func glow(_ center:CGPoint,_ radius:CGFloat,_ color:Color) {
            c.fill(full,with:.radialGradient(Gradient(colors:[color,.clear]),center:center,startRadius:0,endRadius:radius))
        }
        glow(sun,w*0.54,light.opacity(night ? 0.26:0.94))
        glow(sun,w*0.19,.white.opacity(0.6))
        if night {
            for i in 0..<72 {
                let j = CGFloat(i), a = 0.45+0.31*sin(t*0.7+j)
                c.fill(Path(ellipseIn:CGRect(x:w*abs(sin(81*j)),y:h*0.36*abs(cos(37*j)),width:1.6,height:1.6)),with:.color(.white.opacity(a)))
            }
        }
        let radius = min(21,h*0.045)
        c.fill(Path(ellipseIn:CGRect(x:sun.x-radius,y:sun.y-radius,width:radius*2,height:radius*2)),with:.color(.white.opacity(0.96)))
        // Perspective projection of ridgelines at increasing distance from the camera.
        for layer in 0..<6 {
            let k = CGFloat(layer),z = 9-k*1.3
            var path = Path()
            path.move(to:CGPoint(x:-40,y:shore))
            for i in -20...220 {
                let u = CGFloat(i)/200
                let x = w*u - 48*dx/z
                let a = u*7.2+0.9*k
                let fine = 0.009*sin(a*4+k)+0.005*cos(10*a)+0.002*sin(27*a)
                let valley = 0.047*cos(5*(u-0.65))
                let altitude = (0.135-0.018*k-valley+0.037*cos(a)+0.023*sin(1.71*a+k)+fine)*z
                let y = min(shore,shore-(altitude*h+20*dy)/z)
                path.addLine(to:CGPoint(x:x,y:y))
            }
            path.addLine(to:CGPoint(x:w+40,y:shore));path.closeSubpath()
            c.fill(path,with:.linearGradient(Gradient(colors:[rock.opacity(0.26+k*0.11),rock.opacity(0.04+k*0.08)]),startPoint:CGPoint(x:0,y:h*(0.34+0.018*k)),endPoint:CGPoint(x:0,y:shore)))
            if layer == 2 || layer == 4 {
                var fog = c
                fog.scaleBy(x:1,y:0.14)
                let point = CGPoint(x:w*(0.48+0.4*sin(t*0.056+k)),y:h*(0.37+0.022*k)/0.14)
                fog.fill(Path(CGRect(x:0,y:0,width:w,height:h/0.14)),with:.radialGradient(Gradient(colors:[haze.opacity(0.66),.clear]),center:point,startRadius:0,endRadius:w*0.58))
            }
            var mirror = c
            mirror.translateBy(x:0,y:shore*1.55);mirror.scaleBy(x:1,y:-0.55)
            mirror.fill(path,with:.color(rock.opacity(0.085)))
        }
        for i in 0..<52 {
            let j = CGFloat(i), y = shore+j*h*0.003
            let x = sun.x+sin(j*58+t*0.48)*(5+j*1.5)
            let width = 4+abs(cos(24*j+t*0.8))*30
            c.fill(Path(roundedRect:CGRect(x:x-width/2,y:y,width:width,height:1.1),cornerRadius:0.5),with:.color(.white.opacity(0.44*(1-j/53))))
        }
        if dark && !night { c.fill(full,with:.color(rgb(0x0e2031).opacity(0.36))) }
        if dark { glow(.zero,w*0.76,.black.opacity(0.53)) }
        if fraction > 0 {
            let x = 28+(w-56)*fraction, y = h*0.365
            var trail = Path(); trail.move(to:CGPoint(x:28,y:y));trail.addLine(to:CGPoint(x:w-28,y:y))
            c.stroke(trail,with:.color(.white.opacity(0.84)),style:StrokeStyle(lineWidth:2,lineCap:.round,dash:[1,6]))
            c.fill(Path(CGRect(x:28,y:y-1,width:x-28,height:2)),with:.color(rgb(0xd18d28)))
            glow(CGPoint(x:x,y:y),17+3*sin(t*1.7),.yellow.opacity(0.8))
            for r:CGFloat in [7,4.5] {
                c.fill(Path(ellipseIn:CGRect(x:x-r,y:y-r,width:r*2,height:r*2)),with:.color(r==7 ? .white:rgb(0xce8522)))
            }
        }
    }
}
