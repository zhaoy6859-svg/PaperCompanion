// Generated from docs/NATIVE.md and DESIGN.md by tools/folio_tokens.py. All measurements are points.
import AppKit

enum Folio {
    private static func tone(_ light: Int, _ dark: Int) -> NSColor {
        NSColor(name: nil) { appearance in
            let value = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(value >> 16) / 255, green: CGFloat((value >> 8) & 255) / 255,
                           blue: CGFloat(value & 255) / 255, alpha: 1)
        }
    }
    static let canvas = tone(0xF6F6F4, 0x0B0B0D)
    static let page = tone(0xFFFFFF, 0x1C1C1E)
    static let mist = tone(0xDCE5EB, 0x141A20)
    static let well = tone(0xECECE9, 0x2A2A2E)
    static let hairline = tone(0xDCDCD8, 0x303034)
    static let ink = tone(0x111113, 0xF5F5F7)
    static let secondary = tone(0x6E6E73, 0x98989F)
    static let tertiary = tone(0xB4B4B9, 0x4A4A50)
    static let accent = tone(0xB4791F, 0xE9B45C)
    static let accentSoft = tone(0xECECE9, 0x2A2A2E)
    static let barMuted = tone(0xDCDCD8, 0x303034)
    static let chip = tone(0xECECE9, 0x2A2A2E)
    static let glow = tone(0xF2C97A, 0xF3CB84)
    static let backdropMoss = tone(0x111113, 0xF5F5F7)
    static let backdropOchre = tone(0xF2C97A, 0xF3CB84)
    static let backdropNavy = tone(0x111113, 0xF5F5F7)
    static let accentOchre = tone(0xB4791F, 0xE9B45C)
    static let accentIndigo = tone(0xB4791F, 0xE9B45C)
    static let flag = tone(0xE5484D, 0xF06A6E)
    enum TypeScale {
        static let coverTitle: CGFloat = 32
        static let display: CGFloat = 30
        static let statement: CGFloat = 21
        static let sectionSerif: CGFloat = 19
        static let rowTitle: CGFloat = 17
        static let bodySerif: CGFloat = 16
        static let rowMeta: CGFloat = 12.5
        static let sectionSans: CGFloat = 14
        static let eyebrow: CGFloat = 11
        static let chip: CGFloat = 11
        static let tab: CGFloat = 10.5
        static let button: CGFloat = 17
    }
    enum RadiusScale {
        static let chip: CGFloat = 9999
        static let thumb: CGFloat = 8
        static let coverImage: CGFloat = 12
        static let statCard: CGFloat = 20
        static let page: CGFloat = 22
        static let button: CGFloat = 9999
    }
    enum SpaceScale {
        static let margin: CGFloat = 20
        static let pagePadding: CGFloat = 20
        static let rowHeight: CGFloat = 80
        static let thumb: CGFloat = 60
        static let sectionGap: CGFloat = 28
        static let stackOffset: CGFloat = 8
        static let buttonHeight: CGFloat = 48
        static let tabHeight: CGFloat = 56
    }
}
