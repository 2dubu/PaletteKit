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
        #expect(fromImage.rgb(x: 50, y: 25) == RGB(r: 80, g: 20, b: 160))
        #expect(fromData.rgb(x: 50, y: 25) == RGB(r: 80, g: 20, b: 160))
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
        #expect(red.r > 180 && red.g < 90 && red.b < 90)
        #expect(grayRaster.dimensions == "100x100")
        let middle = grayRaster.rgb(x: 50, y: 50)
        #expect(middle.r == middle.g && middle.g == middle.b)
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
        #expect(try rasterizer.rasterize(.cgImage(displayP3), maxEdge: nil).rgb(x: 0, y: 0) == RGB(r: 200, g: 100, b: 50))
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
        let red = RGB(r: 255, g: 0, b: 0), green = RGB(r: 0, g: 255, b: 0)
        let blue = RGB(r: 0, g: 0, b: 255), yellow = RGB(r: 255, g: 255, b: 0)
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
