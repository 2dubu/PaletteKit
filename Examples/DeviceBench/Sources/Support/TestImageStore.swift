import CoreGraphics
import Foundation

/// The two sizes every base image is rendered at.
enum TestImageSize: String, CaseIterable, Sendable {
    case oneMegapixel = "1mp"
    case twelveMegapixels = "12mp"

    /// The pixel count the rendered image stays just below.
    var pixelBudget: Int {
        switch self {
        case .oneMegapixel: 1_000_000
        case .twelveMegapixels: 12_000_000
        }
    }
}

/// An image the test inputs are derived from: a bundled fixture or the procedural fallback.
struct BaseImage: Sendable {
    let name: String
    /// The location of a bundled fixture, or `nil` for the procedural image.
    let url: URL?
    /// The pixel size after the EXIF orientation is applied.
    let width: Int
    let height: Int

    var source: String {
        url == nil ? "procedural" : "bundled"
    }

    /// Renders the image at the largest size that keeps its aspect ratio within `pixelBudget`.
    ///
    /// A fixture smaller than that size is upscaled, so its detail is softer than a native photo.
    func image(pixelBudget: Int) throws -> CGImage {
        let size = ImageSupport.size(aspectWidth: width, aspectHeight: height, pixelBudget: pixelBudget)
        guard let url else {
            return try ProceduralImage.make(width: size.width, height: size.height)
        }
        let decoded = try ImageSupport.loadImage(at: url, maxPixelSize: max(size.width, size.height))
        return try ImageSupport.scaled(decoded, width: size.width, height: size.height)
    }
}

/// One encoded test image, stored in the temporary directory until an experiment loads it.
struct EncodedImage: Sendable {
    let image: String
    let encoding: ImageEncoding
    let size: TestImageSize
    let width: Int
    let height: Int
    let byteCount: Int
    let fileURL: URL

    var pixelCount: Int {
        width * height
    }

    var label: String {
        "\(image) \(encoding.rawValue) \(size.rawValue)"
    }

    /// Reads the whole file into memory so that later timings include no file access.
    func load() throws -> Data {
        try Data(contentsOf: fileURL)
    }
}

/// Finds the base images and generates the encoded test images once per run.
///
/// Encoded images are kept on disk, not in memory: a fixture set of a few dozen photos would
/// otherwise hold hundreds of megabytes while the memory footprint is being measured.
actor TestImageStore {
    static let encodingQuality = 0.9

    private struct FixtureRecord: Encodable, Sendable {
        let image: String
        let source: String
        let baseWidth: Int
        let baseHeight: Int
        let encoding: String
        let size: String
        let width: Int
        let height: Int
        let colorSpace: String
        let quality: Double
        let encodedBytes: Int
        let renderMs: Double
        let encodeMs: Double
    }

    private var cachedBaseImages: [BaseImage]?
    private var cachedEncodedImages: [EncodedImage]?

    /// Returns the bundled fixtures in file name order, or the procedural image when none is bundled.
    func baseImages() -> [BaseImage] {
        if let cachedBaseImages {
            return cachedBaseImages
        }
        var images = Self.bundledImages()
        if images.isEmpty {
            images = [
                BaseImage(
                    name: ProceduralImage.name,
                    url: nil,
                    width: ProceduralImage.aspectWidth,
                    height: ProceduralImage.aspectHeight
                )
            ]
        }
        cachedBaseImages = images
        return images
    }

    /// Returns every base image as JPEG and HEIC at each `TestImageSize`.
    ///
    /// The first call generates the files and reports one `fixtures` record per image through `context`.
    func encodedImages(reportingTo context: BenchContext) async -> [EncodedImage] {
        if let cachedEncodedImages {
            return cachedEncodedImages
        }
        let context = context.scoped(to: "fixtures")
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DeviceBenchImages")
        // A previous run may have left files with other sizes or encodings.
        try? FileManager.default.removeItem(at: directory)

        var encodedImages: [EncodedImage] = []
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            await context.emitFailure(error, subject: ["step": "create image directory"])
            return []
        }

        for (index, base) in baseImages().enumerated() {
            for size in TestImageSize.allCases {
                context.progress("rendering \(base.name) at \(size.rawValue)")
                let rendered: (value: CGImage, milliseconds: Double)
                do {
                    rendered = try Timing.measure { try base.image(pixelBudget: size.pixelBudget) }
                } catch {
                    await context.emitFailure(error, subject: ["image": base.name, "size": size.rawValue])
                    continue
                }
                for encoding in ImageEncoding.allCases {
                    do {
                        let encoded = try Timing.measure {
                            try ImageSupport.encode(rendered.value, as: encoding, quality: Self.encodingQuality)
                        }
                        let fileURL = directory.appendingPathComponent(
                            "\(index)-\(size.rawValue).\(encoding.rawValue)"
                        )
                        try encoded.value.write(to: fileURL)
                        encodedImages.append(
                            EncodedImage(
                                image: base.name,
                                encoding: encoding,
                                size: size,
                                width: rendered.value.width,
                                height: rendered.value.height,
                                byteCount: encoded.value.count,
                                fileURL: fileURL
                            )
                        )
                        await context.emit(
                            FixtureRecord(
                                image: base.name,
                                source: base.source,
                                baseWidth: base.width,
                                baseHeight: base.height,
                                encoding: encoding.rawValue,
                                size: size.rawValue,
                                width: rendered.value.width,
                                height: rendered.value.height,
                                colorSpace: ImageSupport.colorSpaceName(of: rendered.value),
                                quality: Self.encodingQuality,
                                encodedBytes: encoded.value.count,
                                renderMs: TimingSummary.rounded(rendered.milliseconds),
                                encodeMs: TimingSummary.rounded(encoded.milliseconds)
                            )
                        )
                    } catch {
                        await context.emitFailure(
                            error,
                            subject: ["image": base.name, "size": size.rawValue, "encoding": encoding.rawValue]
                        )
                    }
                }
            }
        }
        cachedEncodedImages = encodedImages
        return encodedImages
    }

    private static func bundledImages() -> [BaseImage] {
        guard
            let directory = Bundle.main.resourceURL?.appendingPathComponent("Fixtures", isDirectory: true),
            let urls = try? FileManager.default.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            )
        else {
            return []
        }
        return
            urls
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
            .compactMap { url in
                // Files that ImageIO cannot read are ignored, so the folder may hold notes as well.
                guard let size = ImageSupport.orientedSize(at: url) else { return nil }
                return BaseImage(name: url.lastPathComponent, url: url, width: size.width, height: size.height)
            }
    }
}
