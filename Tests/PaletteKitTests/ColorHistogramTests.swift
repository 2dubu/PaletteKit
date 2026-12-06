import Foundation
import Testing
@testable import PaletteKit

@Suite("Color histogram")
struct ColorHistogramTests {
    private func raster(_ pixels: [[UInt8]]) -> RasterImage {
        RasterImage(pixels: pixels.flatMap { $0 }, width: pixels.count, height: 1, gamut: .sRGB)
    }

    private func filters(
        ignoresWhite: Bool = false,
        whiteThreshold: UInt8 = 250,
        alphaThreshold: UInt8 = 125,
        minimumSaturation: Double = 0
    ) -> PixelFilters {
        PixelFilters(
            ignoresWhite: ignoresWhite,
            whiteThreshold: whiteThreshold,
            alphaThreshold: alphaThreshold,
            minimumSaturation: minimumSaturation
        )
    }

    @Test("a translucent color is read without its alpha multiplied in")
    func straightAlpha() {
        // Premultiplied storage of pure red at alpha 128.
        let histogram = ColorHistogram(image: raster([[128, 0, 0, 128], [128, 0, 0, 128]]), filters: filters())

        #expect(histogram.exactColors == [RGB(red: 255, green: 0, blue: 0): 2])
    }

    @Test("pixels below the alpha threshold and fully transparent pixels are skipped")
    func alphaThreshold() {
        let pixels: [[UInt8]] = [[10, 20, 30, 255], [5, 10, 15, 124], [0, 0, 0, 0]]

        #expect(ColorHistogram(image: raster(pixels), filters: filters()).pixelCount == 1)
        #expect(ColorHistogram(image: raster(pixels), filters: filters(alphaThreshold: 0)).pixelCount == 2)
    }

    @Test("the white filter applies to the recovered color")
    func whiteFilter() {
        let pixels: [[UInt8]] = [
            [251, 251, 251, 255],
            [250, 250, 250, 255],
            // Translucent white, stored premultiplied as a gray.
            [200, 200, 200, 200],
            [251, 251, 200, 255],
        ]
        let histogram = ColorHistogram(image: raster(pixels), filters: filters(ignoresWhite: true))

        #expect(histogram.exactColors == [RGB(red: 250, green: 250, blue: 250): 1, RGB(red: 251, green: 251, blue: 200): 1])
        #expect(ColorHistogram(image: raster(pixels), filters: filters()).pixelCount == 4)
    }

    @Test("the saturation filter drops grays and black")
    func saturationFilter() {
        let pixels: [[UInt8]] = [[100, 100, 100, 255], [0, 0, 0, 255], [200, 100, 100, 255], [200, 170, 170, 255]]
        let histogram = ColorHistogram(image: raster(pixels), filters: filters(minimumSaturation: 0.2))

        #expect(histogram.exactColors == [RGB(red: 200, green: 100, blue: 100): 1])
    }

    @Test("exact tracking stops past the limit while counts stay complete")
    func exactColorLimit() {
        let atLimit = (0..<256).map { [UInt8($0), 0, 0, 255] }
        let pastLimit = atLimit + [[0, 1, 0, 255]]

        #expect(ColorHistogram(image: raster(atLimit), filters: .none).exactColors?.count == 256)
        let histogram = ColorHistogram(image: raster(pastLimit), filters: .none)
        #expect(histogram.exactColors == nil)
        #expect(histogram.pixelCount == 257)
        #expect(histogram.weightedColors().map(\.weight).reduce(0, +) == 257)
    }

    @Test("a bin reports the mean of its pixels")
    func binMean() {
        // Both colors fall in one 5-bit bin.
        let histogram = ColorHistogram(image: raster([[64, 64, 64, 255], [70, 68, 66, 255]]), filters: .none)
        let colors = histogram.weightedColors()

        #expect(colors.count == 1)
        #expect(colors[0].weight == 2)
        let expected = OKLab.lab(fromChannels: SIMD3(67, 66, 65), gamut: .sRGB)
        #expect(abs(colors[0].lab.x - expected.x) < 1e-12)
    }
}
