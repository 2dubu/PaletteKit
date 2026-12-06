import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
@testable import PaletteKit

/// Image fixtures shared by the extraction suites.
enum TestImage {
    typealias Color = (red: UInt8, green: UInt8, blue: UInt8)

    /// Builds an image from RGBA bytes with premultiplied alpha.
    static func make(
        rgba: [UInt8],
        width: Int,
        height: Int,
        colorSpace: CFString = CGColorSpace.sRGB
    ) -> CGImage {
        precondition(rgba.count == width * height * 4)
        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: CGColorSpace(name: colorSpace)!,
            bitmapInfo: CGBitmapInfo(
                rawValue: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            ),
            provider: CGDataProvider(data: Data(rgba) as CFData)!,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        )!
    }

    /// Builds an image by asking for the RGBA bytes of each pixel.
    static func make(
        width: Int,
        height: Int,
        colorSpace: CFString = CGColorSpace.sRGB,
        pixel: (_ x: Int, _ y: Int) -> [UInt8]
    ) -> CGImage {
        var rgba = [UInt8]()
        rgba.reserveCapacity(width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                rgba.append(contentsOf: pixel(x, y))
            }
        }
        return make(rgba: rgba, width: width, height: height, colorSpace: colorSpace)
    }

    static func solid(
        _ color: Color,
        width: Int = 32,
        height: Int = 32,
        colorSpace: CFString = CGColorSpace.sRGB
    ) -> CGImage {
        make(width: width, height: height, colorSpace: colorSpace) { _, _ in [color.red, color.green, color.blue, 255] }
    }

    /// Vertical bands, one per color, with the given widths.
    static func bands(
        _ colors: [Color],
        widths: [Int],
        height: Int = 10,
        colorSpace: CFString = CGColorSpace.sRGB
    ) -> CGImage {
        var columns: [Color] = []
        for (color, width) in zip(colors, widths) {
            columns.append(contentsOf: Array(repeating: color, count: width))
        }
        return make(width: columns.count, height: height, colorSpace: colorSpace) { x, _ in
            [columns[x].red, columns[x].green, columns[x].blue, 255]
        }
    }

    /// A deterministic scene with broad gradients, two accents, and fine
    /// noise, standing in for a photograph.
    static func photoLike(width: Int = 192, height: Int = 128) -> CGImage {
        var state: UInt64 = 0x9E37_79B9_7F4A_7C15
        func noise() -> Double {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(state >> 40) / Double(1 << 24) - 0.5
        }
        func mix(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
        return make(width: width, height: height) { x, y in
            let u = Double(x) / Double(width - 1)
            let v = Double(y) / Double(height - 1)
            let horizon = min(max((v - 0.45) / 0.15, 0), 1)
            var red = mix(mix(90, 170, v / 0.6), 60, horizon)
            var green = mix(mix(150, 200, v / 0.6), 110, horizon)
            var blue = mix(mix(230, 235, v / 0.6), 50, horizon)
            let sun = (u - 0.75) * (u - 0.75) + (v - 0.2) * (v - 0.2) * 2.25
            if sun < 0.012 { (red, green, blue) = (250, 205, 70) }
            let flower = (u - 0.2) * (u - 0.2) + (v - 0.8) * (v - 0.8) * 2.25
            if flower < 0.004 { (red, green, blue) = (205, 35, 45) }
            let grain = noise() * 10
            func channel(_ value: Double) -> UInt8 { UInt8(min(max(value + grain, 0), 255)) }
            return [channel(red), channel(green), channel(blue), 255]
        }
    }

    /// Whether ImageIO can write `type` on this system.
    ///
    /// HEIC encoding is missing in some virtualized environments. In others
    /// it is listed but never finishes, so HEIC is also tried once with a
    /// time limit.
    static func canEncode(_ type: UTType) -> Bool {
        guard (CGImageDestinationCopyTypeIdentifiers() as? [String])?.contains(type.identifier) == true else {
            return false
        }
        return type == .heic ? encodesHEIC : true
    }

    private static let encodesHEIC: Bool = {
        final class Outcome: @unchecked Sendable { var succeeded = false }
        let outcome = Outcome()
        let finished = DispatchSemaphore(value: 0)
        // On its own thread, so an encoder that stalls holds none of the
        // threads the tests run on.
        Thread.detachNewThread {
            let image = solid((red: 90, green: 120, blue: 150), width: 512, height: 256)
            outcome.succeeded = (try? encode(image, as: .heic, embedsThumbnail: true)) != nil
            finished.signal()
        }
        return finished.wait(timeout: .now() + 10) == .success && outcome.succeeded
    }()

    static func encode(
        _ image: CGImage,
        as type: UTType,
        orientation: UInt32? = nil,
        embedsThumbnail: Bool = false
    ) throws -> Data {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil) else {
            throw NSError(domain: "TestImage", code: 1)
        }
        var properties: [CFString: Any] = [:]
        if let orientation { properties[kCGImagePropertyOrientation] = orientation }
        if embedsThumbnail { properties[kCGImageDestinationEmbedThumbnail] = true }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            throw NSError(domain: "TestImage", code: 2)
        }
        return data as Data
    }
}

extension RasterImage {
    /// The size as "width x height", for comparing against a literal.
    var dimensions: String { "\(width)x\(height)" }

    /// The red, green, and blue bytes of one pixel.
    func rgb(x: Int, y: Int) -> RGB {
        let offset = (y * width + x) * 4
        return RGB(red: pixels[offset], green: pixels[offset + 1], blue: pixels[offset + 2])
    }
}
