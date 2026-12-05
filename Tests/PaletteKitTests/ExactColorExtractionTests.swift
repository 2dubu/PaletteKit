import CoreGraphics
import Foundation
import Testing
@testable import PaletteKit

@Suite("Exact colors for images with few distinct colors")
struct ExactColorExtractionTests {
    @Test("OKLCH extraction returns the source colors unchanged")
    func sRGBColorsStayExact() async throws {
        let colors: [(UInt8, UInt8, UInt8)] = [(255, 87, 34), (33, 150, 243), (76, 175, 80)]
        let image = try bands(colors, widths: [40, 30, 20], colorSpace: CGColorSpace.sRGB)

        let palette = try await PaletteExtractor().palette(
            from: .cgImage(image),
            options: .init(colorCount: 5, quality: .highest, colorSpace: .oklch)
        )

        #expect(palette.colors.map(\.rgb) == colors.map { RGB(r: $0.0, g: $0.1, b: $0.2) })
        #expect(palette.colors.map(\.population) == [400, 300, 200])
        #expect(palette.colorSpaceUsed == .sRGB)
    }

    @Test("Display P3 source colors convert directly to sRGB")
    func displayP3ColorsConvertWithoutQuantization() async throws {
        // Expected values follow linear P3 -> XYZ D65 -> linear sRGB from
        // CSS Color 4; the last color lies outside the sRGB gamut and clamps.
        let image = try bands(
            [(200, 100, 50), (120, 60, 180), (40, 160, 220)],
            widths: [40, 30, 20],
            colorSpace: CGColorSpace.displayP3
        )

        let palette = try await PaletteExtractor().palette(
            from: .cgImage(image),
            options: .init(colorCount: 5, quality: .highest, colorSpace: .oklch)
        )

        #expect(palette.colors.map(\.rgb) == [
            RGB(r: 215, g: 93, b: 31),
            RGB(r: 129, g: 56, b: 187),
            RGB(r: 0, g: 163, b: 226),
        ])
        #expect(palette.colors.map(\.population) == [400, 300, 200])
        #expect(palette.colorSpaceUsed == .displayP3)
    }

    @Test("Display P3 colors that clamp to one sRGB value merge into a single entry")
    func clampedDisplayP3ColorsMerge() async throws {
        // Both reds lie outside the sRGB gamut and clamp to (255, 0, 0).
        let image = try bands(
            [(255, 0, 0), (255, 30, 0), (0, 0, 255)],
            widths: [30, 30, 40],
            colorSpace: CGColorSpace.displayP3
        )

        let palette = try await PaletteExtractor().palette(
            from: .cgImage(image),
            options: .init(colorCount: 5, quality: .highest, colorSpace: .oklch)
        )

        #expect(palette.colors.map(\.rgb) == [RGB(r: 255, g: 0, b: 0), RGB(r: 0, g: 0, b: 255)])
        #expect(palette.colors.map(\.population) == [600, 400])
    }

    @Test("equally common colors keep a stable order")
    func tiesAreOrderedByValue() async throws {
        let image = try bands(
            [(255, 87, 34), (33, 150, 243)],
            widths: [45, 45],
            colorSpace: CGColorSpace.sRGB
        )

        let palette = try await PaletteExtractor().palette(
            from: .cgImage(image),
            options: .init(colorCount: 5, quality: .highest, colorSpace: .oklch)
        )

        #expect(palette.colors.map(\.rgb) == [RGB(r: 33, g: 150, b: 243), RGB(r: 255, g: 87, b: 34)])
    }

    @Test("more distinct colors than requested are still quantized")
    func largerPalettesQuantize() async throws {
        let image = try bands(
            [(255, 87, 34), (33, 150, 243), (76, 175, 80)],
            widths: [40, 30, 20],
            colorSpace: CGColorSpace.sRGB
        )

        let palette = try await PaletteExtractor().palette(
            from: .cgImage(image),
            options: .init(colorCount: 2, quality: .highest, colorSpace: .oklch)
        )

        #expect(palette.count == 2)
        #expect(palette.colors.reduce(0) { $0 + $1.population } == 900)
    }

    /// Vertical bands, ten pixels tall, one per color.
    private func bands(
        _ colors: [(UInt8, UInt8, UInt8)],
        widths: [Int],
        colorSpace: CFString
    ) throws -> CGImage {
        let width = widths.reduce(0, +)
        let height = 10
        var bytes = [UInt8]()
        bytes.reserveCapacity(width * height * 4)
        for _ in 0..<height {
            for (color, bandWidth) in zip(colors, widths) {
                for _ in 0..<bandWidth {
                    bytes.append(contentsOf: [color.0, color.1, color.2, 255])
                }
            }
        }
        let provider = try #require(CGDataProvider(data: Data(bytes) as CFData))
        return try #require(CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
            space: CGColorSpace(name: colorSpace)!,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
        ))
    }
}
