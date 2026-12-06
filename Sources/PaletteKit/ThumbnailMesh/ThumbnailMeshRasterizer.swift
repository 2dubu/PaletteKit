import CoreGraphics
import Foundation

extension ThumbnailMesh {
    /// Renders the mesh into a bitmap.
    ///
    /// Use this where SwiftUI's `MeshGradient` is unavailable, such as in a
    /// `CALayer`, a UIKit view, or on iOS 17. The result uses the same smooth
    /// blending ``ThumbnailMeshGraphic`` shows, so a small bitmap scaled up
    /// by the system looks the same as a large one.
    ///
    /// - Parameters:
    ///   - width: The width of the image in pixels.
    ///   - height: The height of the image in pixels.
    /// - Returns: An opaque sRGB image, or `nil` when a dimension is not
    ///   positive or the bitmap cannot be created.
    public func makeCGImage(width: Int, height: Int) -> CGImage? {
        guard width > 0, height > 0 else { return nil }
        let pixels = ThumbnailMeshRasterizer.render(self, width: width, height: height)
        guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGBitmapInfo(
                rawValue: CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            ),
            provider: provider,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent
        )
    }
}

/// Evaluates a mesh at every pixel with the blending the fitter assumes.
enum ThumbnailMeshRasterizer {
    /// - Returns: RGBA bytes in row order from the top; alpha is always 255.
    static func render(_ mesh: ThumbnailMesh, width: Int, height: Int) -> [UInt8] {
        let horizontal = ThumbnailMeshFitter.weights(steps: mesh.columnSteps, pixelCount: width)
        let vertical = ThumbnailMeshFitter.weights(steps: mesh.rowSteps, pixelCount: height)
        let colors = mesh.colorLevels.map {
            SIMD3(Double($0.x), Double($0.y), Double($0.z)) * (255 / Double(ThumbnailMesh.maxColorLevel))
        }

        // Each pixel draws on at most two columns; find them once per column
        // of pixels instead of once per pixel.
        let columnTaps: [[(point: Int, weight: Double)]] = (0..<width).map { x in
            (0..<mesh.columns).compactMap { horizontal[$0][x] != 0 ? ($0, horizontal[$0][x]) : nil }
        }

        var pixels = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height {
            // Blend vertically first, leaving one color per column of points.
            var rowColors = [SIMD3<Double>](repeating: .zero, count: mesh.columns)
            for row in 0..<mesh.rows where vertical[row][y] != 0 {
                for column in 0..<mesh.columns {
                    rowColors[column] += colors[row * mesh.columns + column] * vertical[row][y]
                }
            }
            for x in 0..<width {
                var color = SIMD3<Double>.zero
                for tap in columnTaps[x] { color += rowColors[tap.point] * tap.weight }
                let offset = (y * width + x) * 4
                pixels[offset] = UInt8(min(max(color.x.rounded(), 0), 255))
                pixels[offset + 1] = UInt8(min(max(color.y.rounded(), 0), 255))
                pixels[offset + 2] = UInt8(min(max(color.z.rounded(), 0), 255))
            }
        }
        return pixels
    }
}
