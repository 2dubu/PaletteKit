#if canImport(SwiftUI)
import Testing
import SwiftUI
@testable import PaletteKit

@Suite("PaletteColor: ShapeStyle")
struct PaletteColorShapeStyleTests {
    @Test("Black resolves to (0, 0, 0, 1)")
    func resolveBlack() {
        let color = PaletteColor(red: 0, green: 0, blue: 0)
        let resolved = color.resolve(in: EnvironmentValues())
        #expect(resolved.red == 0)
        #expect(resolved.green == 0)
        #expect(resolved.blue == 0)
        #expect(resolved.opacity == 1)
    }

    @Test("White resolves within one Float ULP of (1, 1, 1, 1)")
    func resolveWhite() {
        let color = PaletteColor(red: 255, green: 255, blue: 255)
        let resolved = color.resolve(in: EnvironmentValues())
        // iOS 17.5 rounds sRGB white to 0.99999994.
        #expect(abs(resolved.red - 1) <= Float.ulpOfOne)
        #expect(abs(resolved.green - 1) <= Float.ulpOfOne)
        #expect(abs(resolved.blue - 1) <= Float.ulpOfOne)
        #expect(resolved.opacity == 1)
    }

    @Test("Mid-RGB PaletteColor resolves to scaled 0-1 channels")
    func resolveMidRGB() {
        let color = PaletteColor(red: 200, green: 100, blue: 50)
        let resolved = color.resolve(in: EnvironmentValues())
        #expect(abs(resolved.red - 200.0 / 255.0) < 1e-5)
        #expect(abs(resolved.green - 100.0 / 255.0) < 1e-5)
        #expect(abs(resolved.blue - 50.0 / 255.0) < 1e-5)
        #expect(resolved.opacity == 1)
    }

    @Test("linearRed reflects Apple's sRGB → linear conversion")
    func resolveLinearGamma() {
        // sRGB 128/255 ≈ 0.502 → linear ≈ 0.2159 (gamma decode)
        let color = PaletteColor(red: 128, green: 128, blue: 128)
        let resolved = color.resolve(in: EnvironmentValues())
        let expectedLinear: Float = 0.2159
        #expect(abs(resolved.linearRed - expectedLinear) < 0.005)
        #expect(abs(resolved.linearGreen - expectedLinear) < 0.005)
        #expect(abs(resolved.linearBlue - expectedLinear) < 0.005)
    }
}
#endif
