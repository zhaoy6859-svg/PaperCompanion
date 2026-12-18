import SwiftUI
extension View {
    func frost(_ radius: CGFloat = 26) -> some View {
        let shape = RoundedRectangle(cornerRadius:radius,style:.continuous)
        return background(Color(nsColor:Folio.page).opacity(0.56),in:shape)
            .background(.ultraThinMaterial,in:shape)
            .overlay(shape.stroke(.white.opacity(0.38),lineWidth:0.6).allowsHitTesting(false))
            .shadow(color:.black.opacity(0.055),radius:16,y:7)
    }
    @ViewBuilder func floatingGlass(_ radius: CGFloat = 32) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26,*) {
            glassEffect(.regular, in:RoundedRectangle(cornerRadius:radius,style:.continuous))
        } else { frost(radius) }
        #else
        frost(radius)
        #endif
    }
}

struct StudySky: View {
    @Environment(\.colorScheme) var scheme
    var body: some View {
        GeometryReader { g in
            LinearGradient(colors:[Color(nsColor:Folio.mist),Color(nsColor:Folio.canvas),Color(nsColor:Folio.canvas)],startPoint:.top,endPoint:.bottom)
                .overlay(RadialGradient(colors:[Color(nsColor:Folio.glow).opacity(scheme == .dark ? 0.15:0.45),.clear],center:UnitPoint(x:0.84,y:0.1),startRadius:0,endRadius:g.size.width*0.43))
        }.ignoresSafeArea()
    }
}
