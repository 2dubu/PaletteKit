import CoreGraphics
import Foundation
import Testing
import UniformTypeIdentifiers
import simd
@testable import PaletteKit

@Suite("PaletteExtractor")
struct PaletteExtractorTests {
    private let extractor = PaletteExtractor()

    // MARK: - Results

    @Test("a two-color image yields both colors with their shares")
    func twoColors() async throws {
        let image = TestImage.bands([(200, 30, 30), (30, 30, 200)], widths: [48, 16], height: 64)

        let palette = try await extractor.palette(from: .cgImage(image), configuration: .init(maximumColorCount: 2))

        #expect(palette.colors.map(\.rgb) == [RGB(red: 200, green: 30, blue: 30), RGB(red: 30, green: 30, blue: 200)])
        #expect(palette.colors.map(\.proportion) == [0.75, 0.25])
        #expect(try await extractor.dominantColor(from: .cgImage(image)) == palette.colors[0])
    }

    @Test("a single requested color is the mean of the image")
    func singleColor() async throws {
        let image = TestImage.bands([(200, 30, 30), (30, 30, 200)], widths: [32, 32])

        let palette = try await extractor.palette(from: .cgImage(image), configuration: .init(maximumColorCount: 1))

        #expect(palette.count == 1)
        #expect(palette.colors[0].population == 640)
        let expected = (OKLab.lab(from: RGB(red: 200, green: 30, blue: 30)) + OKLab.lab(from: RGB(red: 30, green: 30, blue: 200))) / 2
        #expect(simd_distance(OKLab.lab(from: palette.colors[0].rgb), expected) < 0.005)
    }

    @Test("populations count the pixels that were read")
    func populations() async throws {
        let small = TestImage.photoLike(width: 100, height: 50)
        let large = TestImage.photoLike(width: 1024, height: 512)
        func total(_ image: CGImage, _ configuration: PaletteExtractor.Configuration) async throws -> Int {
            try await extractor.palette(from: .cgImage(image), configuration: configuration)
                .colors.reduce(0) { $0 + $1.population }
        }

        #expect(try await total(small, .init(ignoresWhite: false)) == 100 * 50)
        // The default limit reduces the longest edge to 256 pixels.
        #expect(try await total(large, .init(ignoresWhite: false)) == 256 * 128)
        #expect(try await total(large, .init(ignoresWhite: false, maximumPixelSize: 512)) == 512 * 256)
        #expect(try await total(large, .init(ignoresWhite: false, maximumPixelSize: nil)) == 1024 * 512)
    }

    @Test("a photograph-like image is represented within a small color error")
    func representationError() async throws {
        let image = TestImage.photoLike()
        let raster = try ImageRasterizer().rasterize(.cgImage(image), maxEdge: nil)

        let palette = try await extractor.palette(from: .cgImage(image), configuration: .init(ignoresWhite: false))

        let colors = palette.colors.map { OKLab.lab(from: $0.rgb) }
        var total = 0.0
        for y in 0..<raster.height {
            for x in 0..<raster.width {
                let pixel = OKLab.lab(from: raster.rgb(x: x, y: y))
                total += colors.map { simd_distance($0, pixel) }.min()!
            }
        }
        let meanError = total / Double(raster.width * raster.height)

        #expect(palette.count == 10)
        #expect(meanError < 0.02)
        // The small red accent keeps a color of its own.
        #expect(palette.colors.contains { $0.rgb.red > 170 && $0.rgb.green < 80 && $0.rgb.blue < 90 })
    }

    @Test("results are repeatable and sorted by population")
    func repeatable() async throws {
        let image = TestImage.photoLike()

        let first = try await extractor.palette(from: .cgImage(image))
        let second = try await extractor.palette(from: .cgImage(image))

        #expect(first == second)
        #expect(first.colors.map(\.population) == first.colors.map(\.population).sorted(by: >))
        #expect(abs(first.colors.reduce(0) { $0 + $1.proportion } - 1) < 1e-9)
    }

    // MARK: - Regressions from 2.x

    @Test("a neutral image yields neutral colors spread across its lightness range")
    func neutralRamp() async throws {
        // A gray ramp with one level of channel noise, like a scanned
        // black-and-white photograph.
        var state: UInt64 = 7
        func jitter() -> Int {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int(state >> 33) % 3 - 1
        }
        let image = TestImage.make(width: 256, height: 64) { x, _ in
            let channels = (0..<3).map { _ in UInt8(min(max(x + jitter(), 0), 255)) }
            return channels + [255]
        }

        let palette = try await extractor.palette(from: .cgImage(image), configuration: .init(ignoresWhite: false))

        #expect(palette.count == 10)
        for color in palette.colors {
            #expect(abs(Int(color.rgb.red) - Int(color.rgb.green)) <= 1 && abs(Int(color.rgb.green) - Int(color.rgb.blue)) <= 1)
        }
        let lightness = palette.colors.map { $0.oklch.lightness }.sorted()
        #expect(zip(lightness.dropFirst(), lightness).allSatisfy { $0 - $1 > 0.04 })
    }

    @Test("narrow vertical stripes are sampled evenly", arguments: [false, true])
    func stripes(encoded: Bool) async throws {
        // Ten-pixel stripes aligned with a ten-pixel sampling stride used to
        // report a single color.
        let image = TestImage.make(width: 2000, height: 100) { x, _ in
            (x / 10) % 2 == 0 ? [220, 20, 20, 255] : [20, 20, 220, 255]
        }
        let source: ImageSource = encoded ? .data(try TestImage.encode(image, as: .png)) : .cgImage(image)

        let palette = try await extractor.palette(from: source, configuration: .init(maximumColorCount: 2))

        let red = try #require(palette.colors.first { $0.rgb.red > $0.rgb.blue })
        let blue = try #require(palette.colors.first { $0.rgb.blue > $0.rgb.red })
        #expect((0.4...0.6).contains(red.proportion))
        #expect((0.4...0.6).contains(blue.proportion))
    }

    @Test("translucent pixels contribute their own color")
    func translucentColor() async throws {
        // Pure red at alpha 128, stored premultiplied.
        let image = TestImage.make(width: 16, height: 16) { _, _ in [128, 0, 0, 128] }

        let palette = try await extractor.palette(from: .cgImage(image))

        #expect(palette.colors.map(\.rgb) == [RGB(red: 255, green: 0, blue: 0)])
    }

    // MARK: - Filters and fallbacks

    @Test("an all-white image relaxes the white filter")
    func whiteImage() async throws {
        let image = TestImage.solid((255, 255, 255))

        let palette = try await extractor.palette(from: .cgImage(image))

        #expect(palette.colors.map(\.rgb) == [RGB(red: 255, green: 255, blue: 255)])
        await #expect(throws: PaletteError.allPixelsFiltered) {
            _ = try await extractor.palette(from: .cgImage(image), configuration: .init(fallbackStrategy: .fail))
        }
    }

    @Test("faint pixels are used only when nothing else is visible")
    func relaxedAlpha() async throws {
        let faint = TestImage.make(width: 8, height: 8) { _, _ in [10, 20, 30, 40] }

        let palette = try await extractor.palette(from: .cgImage(faint))

        #expect(palette.colors.map(\.rgb) == [RGB(red: 64, green: 128, blue: 191)])
    }

    @Test("a fully transparent image has no palette")
    func transparentImage() async throws {
        let image = TestImage.make(width: 8, height: 8) { _, _ in [0, 0, 0, 0] }

        await #expect(throws: PaletteError.allPixelsFiltered) {
            _ = try await extractor.palette(from: .cgImage(image))
        }
    }

    @Test("the saturation filter keeps only vivid pixels")
    func saturationFilter() async throws {
        let image = TestImage.bands([(128, 128, 128), (220, 30, 30)], widths: [60, 4])

        let palette = try await extractor.palette(from: .cgImage(image), configuration: .init(minimumSaturation: 0.5))

        #expect(palette.colors.map(\.rgb) == [RGB(red: 220, green: 30, blue: 30)])
    }

    // MARK: - Options

    @Test("out-of-range configuration values are rejected", arguments: [
        PaletteExtractor.Configuration(maximumColorCount: 0),
        PaletteExtractor.Configuration(maximumColorCount: 257),
        PaletteExtractor.Configuration(maximumColorCount: -3),
        PaletteExtractor.Configuration(maximumPixelSize: 0),
        PaletteExtractor.Configuration(maximumPixelSize: -64),
    ])
    func invalidConfiguration(configuration: PaletteExtractor.Configuration) async throws {
        let image = TestImage.solid((10, 20, 30))

        await #expect {
            _ = try await extractor.palette(from: .cgImage(image), configuration: configuration)
        } throws: { error in
            guard case PaletteError.invalidConfiguration = error else { return false }
            return true
        }
    }

    @Test("the saturation option is clamped to its range")
    func saturationClamp() {
        #expect(PaletteExtractor.Configuration(minimumSaturation: -1).minimumSaturation == 0)
        #expect(PaletteExtractor.Configuration(minimumSaturation: 3).minimumSaturation == 1)
    }

    // MARK: - Swatches

    @Test("swatches do not depend on the requested palette size", arguments: [1, 5, 64, 256])
    func swatchesIgnoreColorCount(colorCount: Int) async throws {
        let image = TestImage.photoLike()

        let reference = try await extractor.swatches(from: .cgImage(image))
        let swatches = try await extractor.swatches(from: .cgImage(image), configuration: .init(maximumColorCount: colorCount))

        #expect(swatches == reference)
        #expect(reference.vibrant != nil)
    }

    @Test("the combined call matches the separate ones")
    func combinedExtraction() async throws {
        let image = TestImage.photoLike()
        let configuration = PaletteExtractor.Configuration(maximumColorCount: 6)

        let combined = try await extractor.paletteAndSwatches(from: .cgImage(image), configuration: configuration)
        let palette = try await extractor.palette(from: .cgImage(image), configuration: configuration)
        let swatches = try await extractor.swatches(from: .cgImage(image), configuration: configuration)

        #expect(combined.palette == palette)
        #expect(combined.swatches == swatches)
    }

    // MARK: - Sources

    @Test("encoded files decode from data and from a URL", arguments: [UTType.png, .jpeg, .heic])
    func encodedSources(type: UTType) async throws {
        guard TestImage.canEncode(type) else { return }
        let image = TestImage.solid((80, 20, 160), width: 300, height: 200, colorSpace: CGColorSpace.displayP3)
        let data = try TestImage.encode(image, as: type)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("palettekit-\(UUID().uuidString)")
            .appendingPathExtension(type.preferredFilenameExtension ?? "img")
        try data.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        let fromData = try await extractor.dominantColor(from: .data(data))
        let fromURL = try await extractor.dominantColor(from: .url(url))

        // The result is the sRGB equivalent of the Display P3 color; lossy
        // formats may move a channel slightly.
        let expected = OKLab.srgb(from: OKLab.lab(from: RGB(red: 80, green: 20, blue: 160), gamut: .displayP3))
        #expect(abs(Int(fromData.rgb.red) - Int(expected.red)) <= 3)
        #expect(abs(Int(fromData.rgb.green) - Int(expected.green)) <= 3)
        #expect(abs(Int(fromData.rgb.blue) - Int(expected.blue)) <= 3)
        #expect(fromData.rgb == fromURL.rgb)
    }

    @Test("a cancelled task throws instead of extracting")
    func cancellation() async throws {
        let image = TestImage.photoLike()
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await extractor.palette(from: .cgImage(image))
        }

        await #expect(throws: CancellationError.self) { _ = try await task.value }
    }
}
