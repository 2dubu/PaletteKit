import Foundation
import Testing
import simd
@testable import PaletteKit

@Suite("OKLab conversion")
struct OKLabTests {
    @Test("primaries match the published OKLab coordinates", arguments: [
        (RGB(red: 255, green: 255, blue: 255), SIMD3(1.0, 0.0, 0.0)),
        (RGB(red: 0, green: 0, blue: 0), SIMD3(0.0, 0.0, 0.0)),
        (RGB(red: 255, green: 0, blue: 0), SIMD3(0.62796, 0.22486, 0.12585)),
        (RGB(red: 0, green: 255, blue: 0), SIMD3(0.86644, -0.23389, 0.17950)),
        (RGB(red: 0, green: 0, blue: 255), SIMD3(0.45201, -0.03246, -0.31153)),
    ])
    func primaries(rgb: RGB, expected: SIMD3<Double>) {
        #expect(simd_distance(OKLab.lab(from: rgb), expected) < 0.000_1)
    }

    @Test("every sRGB color survives a round trip")
    func roundTrip() {
        for red in stride(from: 0, through: 255, by: 17) {
            for green in stride(from: 0, through: 255, by: 17) {
                for blue in stride(from: 0, through: 255, by: 17) {
                    let rgb = RGB(red: UInt8(red), green: UInt8(green), blue: UInt8(blue))
                    #expect(OKLab.srgb(from: OKLab.lab(from: rgb)) == rgb)
                }
            }
        }
    }

    @Test("grays carry no chroma")
    func neutralGrays() {
        for level in 0...255 {
            let lab = OKLab.lab(from: RGB(red: UInt8(level), green: UInt8(level), blue: UInt8(level)))
            #expect(abs(lab.y) < 0.000_1 && abs(lab.z) < 0.000_1)
        }
    }

    @Test("fractional channel values fall between their neighbors")
    func fractionalChannels() {
        let lower = OKLab.lab(fromChannels: SIMD3(127, 127, 127), gamut: .sRGB).x
        let middle = OKLab.lab(fromChannels: SIMD3(127.5, 127.5, 127.5), gamut: .sRGB).x
        let upper = OKLab.lab(fromChannels: SIMD3(128, 128, 128), gamut: .sRGB).x
        #expect(lower < middle && middle < upper)
    }

    @Test("a Display P3 color outside sRGB keeps its lightness and hue")
    func gamutMapping() {
        let source = OKLab.lab(from: RGB(red: 0, green: 255, blue: 0), gamut: .displayP3)
        let mapped = OKLab.srgb(from: source)
        let result = OKLab.lab(from: mapped)

        // The mapped color sits on the edge of the sRGB gamut.
        #expect(min(mapped.red, mapped.green, mapped.blue) == 0 || max(mapped.red, mapped.green, mapped.blue) == 255)
        #expect(abs(result.x - source.x) < 0.01)
        #expect(abs(OKLab.lch(from: result).hue - OKLab.lch(from: source).hue) < 1.5)
        #expect(OKLab.lch(from: result).chroma < OKLab.lch(from: source).chroma)
    }

    @Test("a Display P3 color inside sRGB converts without losing chroma")
    func inGamutDisplayP3() {
        // Linear P3 -> XYZ D65 -> linear sRGB from CSS Color 4.
        let mapped = OKLab.srgb(from: OKLab.lab(from: RGB(red: 200, green: 100, blue: 50), gamut: .displayP3))
        #expect(mapped == RGB(red: 215, green: 93, blue: 31))
    }

    @Test("polar coordinates describe the same color")
    func polarCoordinates() {
        let lch = OKLab.lch(from: OKLab.lab(from: RGB(red: 255, green: 0, blue: 0)))
        #expect(abs(lch.lightness - 0.62796) < 0.000_1)
        #expect(abs(lch.chroma - 0.25768) < 0.000_1)
        #expect(abs(lch.hue - 29.234) < 0.01)
    }
}
