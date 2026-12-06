import CoreGraphics
import Foundation
import Testing
@testable import PaletteKit

@Suite("SwatchClassifier")
struct SwatchClassifierTests {
    @Test("classifies known palette into at least one vibrant swatch")
    func vibrantAssignment() async throws {
        let palette = Palette(
            colors: [
                PaletteColor(red: 232, green: 67, blue: 147, population: 400, proportion: 0.4),
                PaletteColor(red: 128, green: 128, blue: 128, population: 200, proportion: 0.2),
                PaletteColor(red: 30, green: 30, blue: 30, population: 200, proportion: 0.2),
                PaletteColor(red: 240, green: 240, blue: 240, population: 200, proportion: 0.2),
            ]
        )
        let map = SwatchClassifier().classify(palette: palette)
        try #require(map.vibrant != nil)
        #expect(map.vibrant?.color.rgb.red ?? 0 > 180)
    }

    @Test("empty palette yields all-nil swatch map")
    func emptyPalette() async throws {
        let palette = Palette(colors: [])
        let map = SwatchClassifier().classify(palette: palette)
        for role in SwatchRole.allCases {
            #expect(map[role] == nil)
        }
    }

    @Test("roles never reuse the same color")
    func rolesUnique() async throws {
        let palette = Palette(
            colors: [
                PaletteColor(red: 232, green: 67, blue: 147, population: 500, proportion: 0.25),
                PaletteColor(red: 100, green: 200, blue: 100, population: 500, proportion: 0.25),
                PaletteColor(red: 20, green: 20, blue: 80, population: 500, proportion: 0.25),
                PaletteColor(red: 240, green: 230, blue: 200, population: 500, proportion: 0.25),
            ]
        )
        let map = SwatchClassifier().classify(palette: palette)
        let allColors = SwatchRole.allCases.compactMap { map[$0]?.color.rgb }
        #expect(Set(allColors).count == allColors.count)
    }

    @Test("duplicate RGB entries cannot occupy multiple roles")
    func duplicateRGB() {
        let dominant = PaletteColor(red: 232, green: 67, blue: 147, population: 100, proportion: 2.0 / 3.0)
        let duplicate = PaletteColor(rgb: dominant.rgb, population: 50, proportion: 1.0 / 3.0)
        let palette = Palette(colors: [dominant, duplicate])

        let map = SwatchClassifier().classify(palette: palette)
        let assigned = SwatchRole.allCases.compactMap { map[$0]?.color }

        #expect(assigned == [dominant])
        #expect(map.vibrant?.color == dominant)
    }

    @Test("fallback skips every entry of an already assigned RGB")
    func fallbackUsesDistinctRGB() {
        let dominant = PaletteColor(red: 232, green: 67, blue: 147, population: 100, proportion: 0.5)
        let duplicate = PaletteColor(rgb: dominant.rgb, population: 60, proportion: 0.3)
        let alternate = PaletteColor(red: 230, green: 60, blue: 140, population: 40, proportion: 0.2)
        let palette = Palette(colors: [dominant, duplicate, alternate])

        let map = SwatchClassifier().classify(palette: palette)
        let assigned = SwatchRole.allCases.compactMap { map[$0]?.color.rgb }

        #expect(map.vibrant?.color == dominant)
        #expect(map.muted?.color == alternate)
        #expect(Set(assigned).count == assigned.count)
        #expect(assigned.count == 2)
    }

    @Test("extractor.swatches returns a usable SwatchMap")
    func extractorSwatches() async throws {
        let image = try makeGradientImage(size: 64)
        let extractor = PaletteExtractor()
        let map = try await extractor.swatches(
            from: .cgImage(image),
            configuration: PaletteExtractor.Configuration(maximumColorCount: 16)
        )
        let anyPopulated = SwatchRole.allCases.contains { map[$0] != nil }
        #expect(anyPopulated)
    }
}

private func makeGradientImage(size: Int) throws -> CGImage {
    let width = size
    let height = size
    let bytesPerRow = width * 4
    var pixels = [UInt8](repeating: 0, count: bytesPerRow * height)
    for row in 0..<height {
        for column in 0..<width {
            let offset = row * bytesPerRow + column * 4
            pixels[offset] = UInt8(Double(column) / Double(width - 1) * 255)
            pixels[offset + 1] = UInt8(Double(row) / Double(height - 1) * 255)
            pixels[offset + 2] = UInt8((Double(column + row) / Double(width + height - 2)) * 255)
            pixels[offset + 3] = 255
        }
    }
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
    let provider = CGDataProvider(data: Data(pixels) as CFData)!
    guard let image = CGImage(
        width: width,
        height: height,
        bitsPerComponent: 8,
        bitsPerPixel: 32,
        bytesPerRow: bytesPerRow,
        space: colorSpace,
        bitmapInfo: CGBitmapInfo(rawValue: bitmapInfo),
        provider: provider,
        decode: nil,
        shouldInterpolate: false,
        intent: .defaultIntent
    ) else {
        throw NSError(domain: "PaletteKitTests", code: -1)
    }
    return image
}
