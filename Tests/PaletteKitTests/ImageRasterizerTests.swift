import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import PaletteKit

@Suite("Image rasterizer")
struct ImageRasterizerTests {
    private let rasterizer = ImageRasterizer()

    @Test("an image larger than the limit is reduced with its aspect ratio kept")
    func reducesLargeImages() throws {
        let image = TestImage.solid((80, 20, 160), width: 400, height: 200)

        let fromImage = try rasterizer.rasterize(.cgImage(image), maxEdge: 100)
        let fromData = try rasterizer.rasterize(.data(TestImage.encode(image, as: .png)), maxEdge: 100)

        #expect(fromImage.dimensions == "100x50")
        #expect(fromData.dimensions == "100x50")
        #expect(fromImage.rgb(x: 50, y: 25) == RGB(red: 80, green: 20, blue: 160))
        #expect(fromData.rgb(x: 50, y: 25) == RGB(red: 80, green: 20, blue: 160))
    }

    @Test("small images, missing limits, and tiny limits")
    func edgeLimits() throws {
        let image = TestImage.solid((80, 20, 160), width: 400, height: 200)

        let unlimited = try rasterizer.rasterize(.cgImage(image), maxEdge: nil)
        let generous = try rasterizer.rasterize(.cgImage(image), maxEdge: 1000)
        let tiny = try rasterizer.rasterize(.cgImage(image), maxEdge: 10)

        #expect(unlimited.dimensions == "400x200")
        #expect(generous.dimensions == "400x200")
        // A limit below the floor is raised to it.
        #expect(tiny.dimensions == "64x32")
    }

    @Test("CMYK and grayscale sources are reduced and converted to RGB")
    func nonRGBSources() throws {
        let cmyk = try #require(Self.fill(
            space: CGColorSpaceCreateDeviceCMYK(), components: [0, 1, 1, 0, 1], alpha: .none, width: 400, height: 400
        ))
        let gray = try #require(Self.fill(
            space: CGColorSpaceCreateDeviceGray(), components: [0.5, 1], alpha: .none, width: 400, height: 400
        ))

        let cmykRaster = try rasterizer.rasterize(.cgImage(cmyk), maxEdge: 100)
        let grayRaster = try rasterizer.rasterize(.cgImage(gray), maxEdge: 100)

        #expect(cmykRaster.dimensions == "100x100")
        let red = cmykRaster.rgb(x: 50, y: 50)
        #expect(red.red > 180 && red.green < 90 && red.blue < 90)
        #expect(grayRaster.dimensions == "100x100")
        let middle = grayRaster.rgb(x: 50, y: 50)
        #expect(middle.red == middle.green && middle.green == middle.blue)
    }

    @Test("wide-gamut sources are rasterized in Display P3")
    func gamutDetection() throws {
        let srgb = TestImage.solid((200, 100, 50), colorSpace: CGColorSpace.sRGB)
        let displayP3 = TestImage.solid((200, 100, 50), colorSpace: CGColorSpace.displayP3)
        let adobeRGB = TestImage.solid((200, 100, 50), colorSpace: CGColorSpace.adobeRGB1998)

        #expect(try rasterizer.rasterize(.cgImage(srgb), maxEdge: nil).gamut == .sRGB)
        #expect(try rasterizer.rasterize(.cgImage(displayP3), maxEdge: nil).gamut == .displayP3)
        #expect(try rasterizer.rasterize(.cgImage(adobeRGB), maxEdge: nil).gamut == .displayP3)
        // Display P3 bytes pass through unchanged.
        #expect(try rasterizer.rasterize(.cgImage(displayP3), maxEdge: nil).rgb(x: 0, y: 0) == RGB(red: 200, green: 100, blue: 50))
    }

    @Test("every EXIF orientation is applied on both decoding paths", arguments: UInt32(1)...8)
    func orientation(orientation: UInt32) throws {
        // Stored corners: red top-left, green top-right, blue bottom-left, yellow bottom-right.
        let width = 40, height = 20
        let stored = TestImage.make(width: width, height: height) { x, y in
            switch (x < width / 2, y < height / 2) {
            case (true, true): return [255, 0, 0, 255]
            case (false, true): return [0, 255, 0, 255]
            case (true, false): return [0, 0, 255, 255]
            case (false, false): return [255, 255, 0, 255]
            }
        }
        let data = try TestImage.encode(stored, as: .tiff, orientation: orientation)

        // The limit exceeds the image, so ImageIO orients it without resizing.
        let viaThumbnail = try rasterizer.rasterize(.data(data), maxEdge: 64)
        let viaFullDecode = try rasterizer.rasterize(.data(data), maxEdge: nil)

        func corners(_ image: RasterImage) -> [RGB] {
            [
                image.rgb(x: 2, y: 2),
                image.rgb(x: image.width - 3, y: 2),
                image.rgb(x: 2, y: image.height - 3),
                image.rgb(x: image.width - 3, y: image.height - 3),
            ]
        }
        let red = RGB(red: 255, green: 0, blue: 0), green = RGB(red: 0, green: 255, blue: 0)
        let blue = RGB(red: 0, green: 0, blue: 255), yellow = RGB(red: 255, green: 255, blue: 0)
        // Displayed corners in the order top-left, top-right, bottom-left, bottom-right.
        let expected: [UInt32: [RGB]] = [
            1: [red, green, blue, yellow],
            2: [green, red, yellow, blue],
            3: [yellow, blue, green, red],
            4: [blue, yellow, red, green],
            5: [red, blue, green, yellow],
            6: [blue, red, yellow, green],
            7: [yellow, green, blue, red],
            8: [green, yellow, red, blue],
        ]
        let swapsAxes = orientation >= 5

        #expect(viaFullDecode.dimensions == (swapsAxes ? "\(height)x\(width)" : "\(width)x\(height)"))
        #expect(viaThumbnail.dimensions == viaFullDecode.dimensions)
        #expect(corners(viaFullDecode) == expected[orientation])
        #expect(corners(viaThumbnail) == expected[orientation])
    }

    @Test("a large file decoded at reduced size keeps its orientation", arguments: [UTType.tiff, .jpeg, .heic])
    func reducedDecodeOrientation(type: UTType) throws {
        // Stored red on the left and blue on the right; orientation 6 puts red on top.
        let stored = TestImage.make(width: 512, height: 256) { x, _ in
            x < 256 ? [220, 20, 20, 255] : [20, 20, 220, 255]
        }
        guard TestImage.canEncode(type) else { return }
        let data = try TestImage.encode(stored, as: type, orientation: 6)

        // 512 pixels read at a quarter still leave twice the 64 asked for.
        let raster = try rasterizer.rasterize(.data(data), maxEdge: 64)

        #expect(raster.dimensions == "32x64")
        let top = raster.rgb(x: 16, y: 8)
        let bottom = raster.rgb(x: 16, y: 56)
        #expect(top.red > 180 && top.blue < 70)
        #expect(bottom.blue > 180 && bottom.red < 70)
    }

    @Test("a thumbnail stored in a HEIC file stands in only when it is large enough and has the image's shape")
    func embeddedThumbnail() throws {
        guard TestImage.canEncode(.heic) else { return }
        let image = TestImage.make(width: 512, height: 256) { x, _ in
            x < 256 ? [220, 20, 20, 255] : [20, 20, 220, 255]
        }
        func source(_ type: UTType, embedsThumbnail: Bool) throws -> CGImageSource {
            let data = try TestImage.encode(image, as: type, embedsThumbnail: embedsThumbnail)
            return try #require(CGImageSourceCreateWithData(data as CFData, nil))
        }
        let withThumbnail = try source(.heic, embedsThumbnail: true)

        // ImageIO stores a thumbnail of 320 pixels.
        let accepted = try #require(ImageRasterizer.embeddedThumbnail(in: withThumbnail, edgeLimit: 256, aspectRatio: 2))
        #expect(accepted.width == 320 && accepted.height == 160)
        // Smaller than the limit, a different shape, no thumbnail, or a format that is not asked.
        #expect(ImageRasterizer.embeddedThumbnail(in: withThumbnail, edgeLimit: 512, aspectRatio: 2) == nil)
        #expect(ImageRasterizer.embeddedThumbnail(in: withThumbnail, edgeLimit: 256, aspectRatio: 1) == nil)
        #expect(ImageRasterizer.embeddedThumbnail(
            in: try source(.heic, embedsThumbnail: false), edgeLimit: 256, aspectRatio: 2
        ) == nil)
        #expect(ImageRasterizer.embeddedThumbnail(
            in: try source(.jpeg, embedsThumbnail: true), edgeLimit: 64, aspectRatio: 2
        ) == nil)

        // Either way the result is the same picture.
        for embedsThumbnail in [true, false] {
            let data = try TestImage.encode(image, as: .heic, embedsThumbnail: embedsThumbnail)
            let raster = try rasterizer.rasterize(.data(data), maxEdge: 256)
            #expect(raster.dimensions == "256x128")
            #expect(raster.rgb(x: 64, y: 64).red > 180 && raster.rgb(x: 192, y: 64).blue > 180)
        }
    }

    @Test("unreadable and empty input is reported")
    func invalidInput() {
        #expect(throws: PaletteError.self) {
            try rasterizer.rasterize(.data(Data([0x00, 0x01, 0x02])), maxEdge: 64)
        }
        #expect(throws: PaletteError.self) {
            try rasterizer.rasterize(.url(URL(fileURLWithPath: "/nonexistent/image.png")), maxEdge: 64)
        }
    }

    private static func fill(
        space: CGColorSpace,
        components: [CGFloat],
        alpha: CGImageAlphaInfo,
        width: Int,
        height: Int
    ) -> CGImage? {
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: space, bitmapInfo: alpha.rawValue
        ), let color = CGColor(colorSpace: space, components: components) else { return nil }
        context.setFillColor(color)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }
}
