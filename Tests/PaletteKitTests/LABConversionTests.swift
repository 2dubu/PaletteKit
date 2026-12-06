import Foundation
import Testing
@testable import PaletteKit

@Suite("LABConversion")
struct LABConversionTests {
    @Test("white maps to L≈100, a≈0, b≈0")
    func white() {
        let lab = LABConversion.rgbToLAB(RGB(red: 255, green: 255, blue: 255))
        #expect(abs(lab.x - 100) < 0.5)
        #expect(abs(lab.y) < 0.5)
        #expect(abs(lab.z) < 0.5)
    }

    @Test("black maps to L≈0")
    func black() {
        let lab = LABConversion.rgbToLAB(RGB(red: 0, green: 0, blue: 0))
        #expect(abs(lab.x) < 0.5)
    }

    @Test("round-trips RGB -> LAB -> RGB within tolerance")
    func roundTrip() {
        for rgb in [RGB(red: 18, green: 58, blue: 143), RGB(red: 242, green: 194, blue: 0), RGB(red: 120, green: 90, blue: 200)] {
            let back = LABConversion.labToRGB(LABConversion.rgbToLAB(rgb))
            #expect(abs(Int(back.red) - Int(rgb.red)) <= 2)
            #expect(abs(Int(back.green) - Int(rgb.green)) <= 2)
            #expect(abs(Int(back.blue) - Int(rgb.blue)) <= 2)
        }
    }
}
