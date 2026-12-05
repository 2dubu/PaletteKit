import CoreGraphics
import Foundation
import Testing
@testable import PaletteKit

@Suite("PaletteBuilder")
struct PaletteBuilderTests {
    @Test("entries with the same RGB merge into one color with the combined population")
    func mergesDuplicateColors() {
        let shared = PixelTriplet(r: 10, g: 20, b: 30)
        let palette = PaletteBuilder().build(
            quantized: [
                QuantizedColor(color: shared, population: 5),
                QuantizedColor(color: PixelTriplet(r: 200, g: 0, b: 0), population: 7),
                QuantizedColor(color: shared, population: 4),
            ],
            colorSpaceUsed: .sRGB
        )

        #expect(palette.colors.map(\.rgb) == [RGB(r: 10, g: 20, b: 30), RGB(r: 200, g: 0, b: 0)])
        #expect(palette.colors.map(\.population) == [9, 7])
        #expect(palette.colors.map(\.proportion) == [9.0 / 16.0, 7.0 / 16.0])
    }

    @Test("OKLCH extraction of dark noise returns each RGB once and keeps every sampled pixel")
    func darkNoiseHasNoDuplicateColors() async throws {
        // Near-black channels in 0...3 spread across many hues in OKLCH, yet
        // several of those boxes convert back to the same 8-bit RGB value.
        let size = 256
        var state: UInt64 = 99
        var bytes = [UInt8](repeating: 255, count: size * size * 4)
        for pixel in 0..<(size * size) {
            for channel in 0..<3 {
                state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                bytes[pixel * 4 + channel] = UInt8((state >> 33) % 4)
            }
        }
        let provider = try #require(CGDataProvider(data: Data(bytes) as CFData))
        let image = try #require(CGImage(
            width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: size * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
        ))

        let palette = try await PaletteExtractor().palette(
            from: .cgImage(image),
            options: .init(colorCount: 16, quality: .highest, downsample: .disabled)
        )

        let colors = palette.colors.map(\.rgb)
        #expect(Set(colors).count == colors.count)
        #expect(palette.colors.reduce(0) { $0 + $1.population } == size * size)
    }
}
