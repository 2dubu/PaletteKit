#if canImport(UIKit)
import Testing
import UIKit
@testable import PaletteKit

@Suite("UIColor(_ paletteColor:)")
struct PaletteColorUIKitInitTests {
    @Test("Black PaletteColor maps to (0, 0, 0, 1)")
    func blackUIColor() {
        let color = UIColor(PaletteColor(red: 0, green: 0, blue: 0))
        var r: CGFloat = -1, g: CGFloat = -1, b: CGFloat = -1, a: CGFloat = -1
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        #expect(r == 0)
        #expect(g == 0)
        #expect(b == 0)
        #expect(a == 1)
    }

    @Test("White PaletteColor maps to (1, 1, 1, 1)")
    func whiteUIColor() {
        let color = UIColor(PaletteColor(red: 255, green: 255, blue: 255))
        var r: CGFloat = -1, g: CGFloat = -1, b: CGFloat = -1, a: CGFloat = -1
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        #expect(r == 1)
        #expect(g == 1)
        #expect(b == 1)
        #expect(a == 1)
    }

    @Test("Mid-RGB PaletteColor maps to correct UIColor channels")
    func midUIColor() {
        let color = UIColor(PaletteColor(red: 200, green: 100, blue: 50))
        var r: CGFloat = -1, g: CGFloat = -1, b: CGFloat = -1, a: CGFloat = -1
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        #expect(abs(r - 200.0 / 255.0) < 1e-5)
        #expect(abs(g - 100.0 / 255.0) < 1e-5)
        #expect(abs(b - 50.0 / 255.0) < 1e-5)
        #expect(a == 1)
    }
}

@Suite("PaletteColor.cgColor")
struct PaletteColorCGColorTests {
    @Test("cgColor reports sRGB color space")
    func cgColorSpace() {
        let cg = PaletteColor(red: 100, green: 50, blue: 200).cgColor
        #expect(cg.colorSpace?.name == CGColorSpace.sRGB)
    }

    @Test("cgColor channels match input PaletteColor")
    func cgColorChannels() {
        let cg = PaletteColor(red: 200, green: 100, blue: 50).cgColor
        let comps = cg.components ?? []
        #expect(comps.count >= 3)
        #expect(abs(comps[0] - 200.0 / 255.0) < 1e-5)
        #expect(abs(comps[1] - 100.0 / 255.0) < 1e-5)
        #expect(abs(comps[2] - 50.0 / 255.0) < 1e-5)
        if comps.count == 4 {
            #expect(comps[3] == 1)
        }
    }
}
#endif
