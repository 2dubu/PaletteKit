import CoreGraphics
import Foundation
import SwiftUI
import Testing
import UniformTypeIdentifiers
import simd
@testable import PaletteKit

@Suite("ThumbnailMesh")
struct ThumbnailMeshTests {
    /// A mesh with uneven lines and distinct colors.
    private static let reference = ThumbnailMesh(
        columnSteps: [0, 4, 11, 16],
        rowSteps: [0, 6, 10, 16],
        colorLevels: (0..<16).map { (index: Int) -> SIMD3<UInt8> in
            SIMD3<UInt8>(UInt8(index), UInt8((index * 7) % 16), UInt8(15 - index))
        }
    )

    /// The reference mesh rendered into an image a fit can be run against.
    private static func rendered(_ mesh: ThumbnailMesh, width: Int = 96, height: Int = 64) -> RasterImage {
        RasterImage(
            pixels: ThumbnailMeshRasterizer.render(mesh, width: width, height: height),
            width: width,
            height: height,
            gamut: .sRGB
        )
    }

    /// Rounds unit-range colors to the four-bit levels a mesh stores.
    private static func levels(_ colors: [SIMD3<Double>]) -> [SIMD3<UInt8>] {
        colors.map { color in
            let clamped = simd_clamp(color, .zero, .one) * 15
            return SIMD3(UInt8(clamped.x.rounded()), UInt8(clamped.y.rounded()), UInt8(clamped.z.rounded()))
        }
    }

    private static func meanSquaredError(_ a: RasterImage, _ b: RasterImage) -> Double {
        var sum = 0.0
        for pixel in 0..<(a.width * a.height) {
            for channel in 0..<3 {
                let difference = Double(a.pixels[pixel * 4 + channel]) - Double(b.pixels[pixel * 4 + channel])
                sum += difference * difference
            }
        }
        return sum / Double(a.width * a.height * 3)
    }

    // MARK: - Fitting

    @Test("known grid lines recover the colors that produced an image")
    func recoversColors() {
        let image = Self.rendered(Self.reference)

        let colors = ThumbnailMeshFitter.colors(
            for: image,
            columnSteps: Self.reference.columnSteps,
            rowSteps: Self.reference.rowSteps
        )

        for (fitted, level) in zip(colors, Self.reference.colorLevels) {
            let expected = SIMD3(Double(level.x), Double(level.y), Double(level.z)) / 15
            // The image holds 8-bit values, so the fit is exact to that precision.
            let largestError: Double = simd_reduce_max(simd_abs(fitted - expected))
            #expect(largestError < 0.01)
        }
    }

    @Test("the line search reproduces an image a mesh can express")
    func findsGridLines() {
        let image = Self.rendered(Self.reference)

        let fitted = ThumbnailMeshFitter.fit(image, columns: 4, rows: 4)

        // Evenly spaced lines leave a clearly larger error on this image.
        let evenSteps = ThumbnailMeshFitter.initialSteps(count: 4)
        let uniform = ThumbnailMesh(
            columnSteps: evenSteps,
            rowSteps: evenSteps,
            colorLevels: Self.levels(
                ThumbnailMeshFitter.colors(for: image, columnSteps: evenSteps, rowSteps: evenSteps)
            )
        )
        let fittedError = Self.meanSquaredError(Self.rendered(fitted), image)
        let uniformError = Self.meanSquaredError(Self.rendered(uniform), image)

        #expect(fitted == Self.reference)
        #expect(fittedError < 1)
        #expect(uniformError > 20)
    }

    @Test("grid lines keep their minimum distance", arguments: [(2, 2), (3, 5), (4, 3), (4, 4), (6, 6)])
    func gridLineSpacing(columns: Int, rows: Int) throws {
        let photo = try ImageRasterizer().rasterize(.cgImage(TestImage.photoLike()), maxEdge: 96, gamut: .sRGB)

        let mesh = ThumbnailMeshFitter.fit(photo, columns: columns, rows: rows)

        #expect(mesh.columns == columns && mesh.rows == rows)
        #expect(mesh.colors.count == columns * rows)
        for steps in [mesh.columnSteps, mesh.rowSteps] {
            #expect(steps.first == 0 && steps.last == 16)
            let gaps: [Int] = zip(steps, steps.dropFirst()).map { Int($1) - Int($0) }
            #expect(gaps.allSatisfy { $0 >= ThumbnailMeshFitter.minimumGap })
        }
    }

    @Test("a fitted mesh is closer to the image than local averages at the same points")
    func beatsLocalAverages() throws {
        let photo = try ImageRasterizer().rasterize(.cgImage(TestImage.photoLike()), maxEdge: 96, gamut: .sRGB)
        let steps = ThumbnailMeshFitter.initialSteps(count: 4)

        // The earlier prototype colored each point with the mean of the
        // pixels around it.
        var averages: [SIMD3<Double>] = []
        let reach = 1.0 / 6
        for row in 0..<4 {
            for column in 0..<4 {
                var sum = SIMD3<Double>.zero
                var count = 0.0
                for y in 0..<photo.height {
                    let v: Double = (Double(y) + 0.5) / Double(photo.height)
                    guard abs(v - Double(row) / 3) < reach else { continue }
                    for x in 0..<photo.width {
                        let u: Double = (Double(x) + 0.5) / Double(photo.width)
                        guard abs(u - Double(column) / 3) < reach else { continue }
                        let rgb = photo.rgb(x: x, y: y)
                        sum += SIMD3(Double(rgb.red), Double(rgb.green), Double(rgb.blue))
                        count += 1
                    }
                }
                averages.append(sum / count / 255)
            }
        }
        let averaged = ThumbnailMesh(columnSteps: steps, rowSteps: steps, colorLevels: Self.levels(averages))
        let fitted = ThumbnailMeshFitter.fit(photo, columns: 4, rows: 4)

        let averagedError = Self.meanSquaredError(Self.rendered(averaged, width: photo.width, height: photo.height), photo)
        let fittedError = Self.meanSquaredError(Self.rendered(fitted, width: photo.width, height: photo.height), photo)
        let allowedError: Double = averagedError * 0.9
        #expect(fittedError < allowedError)
    }

    @Test("a solid image yields one color everywhere")
    func solidImage() async throws {
        let mesh = try await ThumbnailMesh(fitting: .cgImage(TestImage.solid((255, 136, 0), width: 40, height: 30)))

        #expect(mesh.colors == Array(repeating: RGB(red: 255, green: 136, blue: 0), count: 16))
        #expect(mesh.columnPositions.first == 0 && mesh.columnPositions.last == 1)
    }

    @Test("an image smaller than the grid still fits")
    func tinyImage() async throws {
        let image = TestImage.make(width: 2, height: 1) { x, _ in x == 0 ? [255, 0, 0, 255] : [0, 0, 255, 255] }

        let mesh = try await ThumbnailMesh(fitting: .cgImage(image), columns: 4, rows: 3)

        #expect(mesh.colors.allSatisfy { $0.green < 60 })
        #expect(mesh.colors[0].red > 200 && mesh.colors[3].blue > 200)
    }

    @Test("transparent areas are fitted as white")
    func transparency() async throws {
        let image = TestImage.make(width: 32, height: 32) { _, _ in [0, 0, 0, 0] }

        let mesh = try await ThumbnailMesh(fitting: .cgImage(image))

        #expect(mesh.colors.allSatisfy { $0 == RGB(red: 255, green: 255, blue: 255) })
    }

    @Test("the mesh follows the image's EXIF orientation")
    func orientation() async throws {
        // Stored with red on top; orientation 3 displays it upside down.
        let stored = TestImage.make(width: 40, height: 40) { _, y in y < 20 ? [255, 0, 0, 255] : [0, 0, 255, 255] }
        let data = try TestImage.encode(stored, as: .tiff, orientation: 3)

        let mesh = try await ThumbnailMesh(fitting: .data(data))

        #expect(mesh.colors[0].blue > 200 && mesh.colors[0].red < 60)
        #expect(mesh.colors[15].red > 200 && mesh.colors[15].blue < 60)
    }

    @Test("grid sizes outside the supported range are rejected", arguments: [(1, 4), (4, 7), (0, 0)])
    func invalidGridSize(columns: Int, rows: Int) async {
        await #expect {
            _ = try await ThumbnailMesh(fitting: .cgImage(TestImage.solid((1, 2, 3))), columns: columns, rows: rows)
        } throws: { error in
            guard case PaletteError.invalidConfiguration = error else { return false }
            return true
        }
    }

    // MARK: - Encoding

    @Test("the compact form has the documented size and restores the mesh", arguments: [
        (4, 4, 27), (4, 3, 21), (3, 3, 16), (2, 2, 7), (6, 6, 59),
    ])
    func dataRoundTrip(columns: Int, rows: Int, byteCount: Int) throws {
        let photo = try ImageRasterizer().rasterize(.cgImage(TestImage.photoLike()), maxEdge: 96, gamut: .sRGB)
        let mesh = ThumbnailMeshFitter.fit(photo, columns: columns, rows: rows)

        #expect(mesh.data.count == byteCount)
        #expect(ThumbnailMesh(data: mesh.data) == mesh)
    }

    @Test("malformed data is rejected")
    func malformedData() {
        var bytes = [UInt8](Self.reference.data)
        #expect(ThumbnailMesh(data: Data()) == nil)
        #expect(ThumbnailMesh(data: Data(bytes.dropLast())) == nil)
        #expect(ThumbnailMesh(data: Data(bytes + [0])) == nil)
        // An unknown format version.
        #expect(ThumbnailMesh(data: Data([bytes[0] | 0b0100_0000] + bytes.dropFirst())) == nil)
        // A grid of seven columns.
        #expect(ThumbnailMesh(data: Data([0b0010_1010] + bytes.dropFirst())) == nil)
        // Grid lines out of order: the first inner column line after the second.
        bytes[1] = 0xB4
        #expect(ThumbnailMesh(data: Data(bytes)) == nil)
    }

    @Test("JSON carries the mesh as Base64")
    func codable() throws {
        let json = try JSONEncoder().encode([Self.reference])

        #expect(String(decoding: json, as: UTF8.self) == "[\"\(Self.reference.data.base64EncodedString())\"]")
        #expect(try JSONDecoder().decode([ThumbnailMesh].self, from: json) == [Self.reference])
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode([ThumbnailMesh].self, from: Data("[\"AAAA\"]".utf8))
        }
    }

    // MARK: - Rendering

    @Test("a rendered bitmap has the requested size and the corner colors")
    func bitmap() throws {
        let image = try #require(Self.reference.makeCGImage(width: 200, height: 100))
        let raster = try ImageRasterizer().rasterize(.cgImage(image), maxEdge: nil)
        let colors = Self.reference.colors

        #expect(raster.dimensions == "200x100")
        func close(_ a: RGB, _ b: RGB) -> Bool {
            abs(Int(a.red) - Int(b.red)) <= 3 && abs(Int(a.green) - Int(b.green)) <= 3 && abs(Int(a.blue) - Int(b.blue)) <= 3
        }
        #expect(close(raster.rgb(x: 0, y: 0), colors[0]))
        #expect(close(raster.rgb(x: 199, y: 0), colors[3]))
        #expect(close(raster.rgb(x: 0, y: 99), colors[12]))
        #expect(close(raster.rgb(x: 199, y: 99), colors[15]))
        #expect(Self.reference.makeCGImage(width: 0, height: 10) == nil)
        #expect(Self.reference.makeCGImage(width: 10, height: -1) == nil)
    }

    @Test("SwiftUI draws the mesh the way the bitmap does")
    @MainActor
    func placeholderMatchesBitmap() throws {
        guard #available(iOS 18, macOS 15, *) else { return }
        let width = 192, height = 128
        let photo = try ImageRasterizer().rasterize(.cgImage(TestImage.photoLike()), maxEdge: 96, gamut: .sRGB)
        let mesh = ThumbnailMeshFitter.fit(photo, columns: 4, rows: 4)

        let renderer = ImageRenderer(content: ThumbnailMeshGraphic(mesh).frame(width: 192, height: 128))
        renderer.scale = 1
        let drawn = try ImageRasterizer().rasterize(.cgImage(try #require(renderer.cgImage)), maxEdge: nil, gamut: .sRGB)
        let expected = Self.rendered(mesh, width: width, height: height)

        #expect(drawn.dimensions == "192x128")
        // SwiftUI's smooth blending stays within about two levels of the
        // curve the fit assumes for a mesh fitted to an image.
        #expect(Self.meanSquaredError(drawn, expected).squareRoot() < 2)
    }

    // MARK: - Earlier names

    // The deprecated aliases are removed in PaletteKit 4, and this test with them.

    @MainActor
    @available(*, deprecated)
    @Test("the names used in 3.0.0 still compile")
    func earlierNames() async throws {
        let mesh: ImageMesh = try await ImageMesh(fitting: .cgImage(TestImage.solid((10, 20, 30))))
        _ = ImageMeshPlaceholder(mesh)
        #expect(ThumbnailMesh(data: mesh.data) == mesh)
    }
}
