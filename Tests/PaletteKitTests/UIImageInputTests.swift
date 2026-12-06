#if canImport(UIKit)
import CoreImage
import Testing
import UIKit
@testable import PaletteKit

@Suite("UIImage input")
struct UIImageInputTests {
    /// Red, green, blue and yellow quadrants in reading order.
    private static func quadrants() -> CGImage {
        let width = 64, height = 32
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

    private static func isClose(_ lhs: RGB, _ rhs: RGB) -> Bool {
        let red = abs(Int(lhs.red) - Int(rhs.red))
        let green = abs(Int(lhs.green) - Int(rhs.green))
        let blue = abs(Int(lhs.blue) - Int(rhs.blue))
        return max(red, green, blue) <= 2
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
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        let drawn = UIGraphicsImageRenderer(size: image.size, format: format).image { _ in
            image.draw(at: .zero)
        }
        let reference = try ImageRasterizer().rasterize(.cgImage(try #require(drawn.cgImage)), maxEdge: nil)

        let bitmap = try image.orientedBitmap()
        let raster = try ImageRasterizer().rasterize(bitmap.image, orientation: bitmap.orientation, maxEdge: nil)

        #expect(raster.dimensions == reference.dimensions)
        let pairs = zip(Self.corners(raster), Self.corners(reference))
        #expect(pairs.allSatisfy { Self.isClose($0, $1) })
    }

    @Test("a mesh fitted to a rotated UIImage is upright")
    func meshOrientation() async throws {
        // Stored with red on the left; this orientation displays red on top.
        let stored = TestImage.make(width: 40, height: 40) { x, _ in
            x < 20 ? [255, 0, 0, 255] : [0, 0, 255, 255]
        }
        let image = UIImage(cgImage: stored, scale: 1, orientation: .right)

        let mesh = try await ImageMesh(fitting: image)

        #expect(mesh.colors[0].red > 200 && mesh.colors[0].blue < 60)
        #expect(mesh.colors[15].blue > 200 && mesh.colors[15].red < 60)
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
            guard case PaletteError.decodingFailed = error else { return false }
            return true
        }
    }
}
#endif
