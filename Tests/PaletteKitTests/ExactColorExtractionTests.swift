import CoreGraphics
import Foundation
import Testing
@testable import PaletteKit

@Suite("Exact colors for images with few distinct colors")
struct ExactColorExtractionTests {
    @Test("an image with no more colors than requested returns them unchanged")
    func sRGBColorsStayExact() async throws {
        let colors: [TestImage.Color] = [(255, 87, 34), (33, 150, 243), (76, 175, 80)]
        let image = TestImage.bands(colors, widths: [40, 30, 20])

        let palette = try await PaletteExtractor().palette(from: .cgImage(image), configuration: .init(maximumColorCount: 5))

        #expect(palette.colors.map(\.rgb) == colors.map { RGB(red: $0.red, green: $0.green, blue: $0.blue) })
        #expect(palette.colors.map(\.population) == [400, 300, 200])
        let shares: [Double] = [400.0 / 900, 300.0 / 900, 200.0 / 900]
        #expect(palette.colors.map(\.proportion) == shares)
    }

    @Test("Display P3 source colors convert directly to sRGB")
    func displayP3ColorsConvertWithoutClustering() async throws {
        // Expected values follow linear P3 -> XYZ D65 -> linear sRGB from
        // CSS Color 4; both colors lie inside the sRGB gamut.
        let image = TestImage.bands(
            [(200, 100, 50), (120, 60, 180)],
            widths: [40, 30],
            colorSpace: CGColorSpace.displayP3
        )

        let palette = try await PaletteExtractor().palette(from: .cgImage(image), configuration: .init(maximumColorCount: 5))

        #expect(palette.colors.map(\.rgb) == [RGB(red: 215, green: 93, blue: 31), RGB(red: 129, green: 56, blue: 187)])
        #expect(palette.colors.map(\.population) == [400, 300])
    }

    @Test("equally common colors keep a stable order")
    func tiesAreOrderedByValue() async throws {
        let image = TestImage.bands([(255, 87, 34), (33, 150, 243)], widths: [45, 45])

        let palette = try await PaletteExtractor().palette(from: .cgImage(image), configuration: .init(maximumColorCount: 5))

        #expect(palette.colors.map(\.rgb) == [RGB(red: 33, green: 150, blue: 243), RGB(red: 255, green: 87, blue: 34)])
    }

    @Test("more distinct colors than requested are clustered")
    func largerPalettesCluster() async throws {
        let image = TestImage.bands([(255, 87, 34), (33, 150, 243), (76, 175, 80)], widths: [40, 30, 20])

        let palette = try await PaletteExtractor().palette(from: .cgImage(image), configuration: .init(maximumColorCount: 2))

        #expect(palette.count == 2)
        #expect(palette.colors.reduce(0) { $0 + $1.population } == 900)
    }

    @Test("flat colors survive clustering exactly when each forms its own cluster")
    func clusteredFlatColorsStayExact() async throws {
        // 300 distinct colors rule out the exact path, yet the two large flat
        // areas must still come back unchanged.
        let image = TestImage.make(width: 100, height: 100) { x, y in
            if y < 3 { return [UInt8(x * 2), UInt8(y * 80), 128, 255] }
            return x < 60 ? [255, 87, 34, 255] : [33, 150, 243, 255]
        }

        let palette = try await PaletteExtractor().palette(from: .cgImage(image), configuration: .init(maximumColorCount: 16))

        #expect(palette.colors.prefix(2).map(\.rgb) == [RGB(red: 255, green: 87, blue: 34), RGB(red: 33, green: 150, blue: 243)])
    }
}
