#if canImport(UIKit)
import CoreImage
import Testing
import UIKit
@testable import PaletteKit

@Suite("UIImage input")
struct UIImageInputTests {
    /// Red, green, blue and yellow quadrants in reading order.
    private static func quadrants() -> CGImage {
        let width = 64
        let height = 32
        return TestImage.make(width: width, height: height) { x, y in
            switch (x < width / 2, y < height / 2) {
            case (true, true): return [255, 0, 0, 255]
            case (false, true): return [0, 255, 0, 255]
            case (true, false): return [0, 0, 255, 255]
            case (false, false): return [255, 255, 0, 255]
            }
        }
    }

    private static func corners(_ image: RasterImage) -> [RGB] {
        [
            image.rgb(x: 2, y: 2),
            image.rgb(x: image.width - 3, y: 2),
            image.rgb(x: 2, y: image.height - 3),
            image.rgb(x: image.width - 3, y: image.height - 3),
        ]
    }

    private static func isClose(_ lhs: RGB, _ rhs: RGB, tolerance: Int = 2) -> Bool {
        let red = abs(Int(lhs.red) - Int(rhs.red))
        let green = abs(Int(lhs.green) - Int(rhs.green))
        let blue = abs(Int(lhs.blue) - Int(rhs.blue))
        return max(red, green, blue) <= tolerance
    }

    /// The image as UIKit draws it, upright and in sRGB.
    @MainActor
    private static func drawnByUIKit(_ image: UIImage) throws -> CGImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        let drawn = UIGraphicsImageRenderer(size: image.size, format: format).image { _ in
            image.draw(at: .zero)
        }
        return try #require(drawn.cgImage)
    }

    @Test("an upright UIImage gives the results of its bitmap")
    func upright() async throws {
        let bitmap = TestImage.photoLike()
        let image = UIImage(cgImage: bitmap)
        let extractor = PaletteExtractor()
        let expected = try await extractor.paletteAndSwatches(from: .cgImage(bitmap))

        let both = try await extractor.paletteAndSwatches(from: image)
        let palette = try await extractor.palette(from: image)
        let swatches = try await extractor.swatches(from: image)
        let dominant = try await extractor.dominantColor(from: image)

        #expect(both.palette == expected.palette)
        #expect(both.swatches == expected.swatches)
        #expect(palette == expected.palette)
        #expect(swatches == expected.swatches)
        #expect(dominant == expected.palette.dominant)
    }

    @MainActor
    @Test("every orientation is read the way UIKit draws it", arguments: [
        UIImage.Orientation.up, .down, .left, .right,
        .upMirrored, .downMirrored, .leftMirrored, .rightMirrored,
    ])
    func orientation(orientation: UIImage.Orientation) throws {
        let image = UIImage(cgImage: Self.quadrants(), scale: 1, orientation: orientation)

        // UIKit's own drawing is the reference.
        let reference = try ImageRasterizer().rasterize(.cgImage(try Self.drawnByUIKit(image)), maxEdge: nil)
        let raster = try image.rasterize(maxEdge: nil)

        #expect(raster.dimensions == reference.dimensions)
        let pairs = zip(Self.corners(raster), Self.corners(reference))
        #expect(pairs.allSatisfy { Self.isClose($0, $1) })
    }

    @MainActor
    @Test("a mesh fitted to a rotated UIImage matches one fitted to UIKit's drawing", arguments: [
        UIImage.Orientation.right, .leftMirrored, .down,
    ])
    func meshOrientation(orientation: UIImage.Orientation) async throws {
        // The quadrants differ along both axes, so a wrong mapping moves at
        // least one corner color.
        let image = UIImage(cgImage: Self.quadrants(), scale: 1, orientation: orientation)
        let reference = try Self.drawnByUIKit(image)

        let mesh = try await ThumbnailMesh(fitting: image)
        let expected = try await ThumbnailMesh(fitting: .cgImage(reference))

        let corners = [0, mesh.columns - 1, mesh.colors.count - mesh.columns, mesh.colors.count - 1]
        for index in corners {
            #expect(Self.isClose(mesh.colors[index], expected.colors[index], tolerance: 34))
        }
    }

    @Test("a UIImage larger than the size limit is reduced like its bitmap")
    func sizeLimit() async throws {
        let bitmap = TestImage.photoLike(width: 600, height: 400)
        var configuration = PaletteExtractor.Configuration()
        configuration.maximumPixelSize = 100
        let extractor = PaletteExtractor()

        let expected = try await extractor.paletteAndSwatches(from: .cgImage(bitmap), configuration: configuration)
        let actual = try await extractor.paletteAndSwatches(from: UIImage(cgImage: bitmap), configuration: configuration)

        #expect(actual.palette == expected.palette)
        #expect(actual.swatches == expected.swatches)
        #expect(try UIImage(cgImage: bitmap).rasterize(maxEdge: 100).dimensions == "100x67")
    }

    @Test("a wide-gamut CIImage keeps the colors of its bitmap", arguments: [false, true])
    func wideGamutCIImage(throughFilter: Bool) async throws {
        // An orange outside sRGB.
        let bitmap = TestImage.solid((255, 102, 0), colorSpace: CGColorSpace.displayP3)
        var ciImage = CIImage(cgImage: bitmap)
        if throughFilter {
            ciImage = ciImage.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: 0])
        }
        let extractor = PaletteExtractor()

        let expected = try await extractor.dominantColor(from: .cgImage(bitmap))
        let actual = try await extractor.dominantColor(from: UIImage(ciImage: ciImage))

        #expect(Self.isClose(actual.rgb, expected.rgb))
    }

    @Test("a large CIImage is rendered at the reduced size")
    func largeCIImage() async throws {
        let color = CIImage(color: CIColor(red: 0.1, green: 0.6, blue: 0.3))
        let large = UIImage(ciImage: color.cropped(to: CGRect(x: 0, y: 0, width: 4000, height: 3000)))
        let small = UIImage(ciImage: color.cropped(to: CGRect(x: 0, y: 0, width: 40, height: 30)))
        let extractor = PaletteExtractor()

        #expect(try large.rasterize(maxEdge: 256).dimensions == "256x192")
        let expected = try await extractor.dominantColor(from: small)
        let actual = try await extractor.dominantColor(from: large)
        #expect(Self.isClose(actual.rgb, expected.rgb))
    }

    @Test("a UIImage made from a CIImage is rendered before it is read")
    func ciImageBacked() async throws {
        let color = CIColor(red: 0.8, green: 0.1, blue: 0.1)
        let extent = CGRect(x: 0, y: 0, width: 32, height: 32)
        let image = UIImage(ciImage: CIImage(color: color).cropped(to: extent))

        let dominant = try await PaletteExtractor().dominantColor(from: image)

        #expect(dominant.rgb.red > 180 && dominant.rgb.green < 60 && dominant.rgb.blue < 60)
    }

    @Test("a UIImage without pixels is reported")
    func empty() async {
        await #expect {
            _ = try await PaletteExtractor().palette(from: UIImage())
        } throws: { error in
            guard case PaletteError.imageEmpty = error else { return false }
            return true
        }
    }
}
#endif
