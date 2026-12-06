import CoreGraphics
import Foundation

/// Renders the fallback test image that is used when no fixture is bundled.
///
/// The picture is deterministic and photo-like: a smooth two-axis gradient, soft color blobs,
/// low-frequency brightness variation and per-pixel grain. The scene is defined in normalized
/// coordinates, so every size shows the same picture while the grain stays per pixel, as in a
/// photo taken at that resolution.
enum ProceduralImage {
    static let name = "procedural"
    static let aspectWidth = 4
    static let aspectHeight = 3

    private struct Blob {
        let x: Float
        let y: Float
        let radius: Float
        let red: Float
        let green: Float
        let blue: Float
        let opacity: Float
    }

    private struct SplitMix64 {
        var state: UInt64

        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            return ProceduralImage.mixed(state)
        }

        /// A value in `0...1`.
        mutating func unit() -> Float {
            Float(next() >> 40) / Float(1 << 24)
        }
    }

    private static let latticeSize = 64

    private static let blobs: [Blob] = {
        var generator = SplitMix64(state: 0xD1CE_BE4C)
        return (0..<14).map { _ in
            Blob(
                x: generator.unit(),
                y: generator.unit(),
                radius: 0.05 + 0.2 * generator.unit(),
                red: generator.unit(),
                green: generator.unit(),
                blue: generator.unit(),
                opacity: 0.45 + 0.5 * generator.unit()
            )
        }
    }()

    /// Random values in `-1...1` on a wrapping square lattice.
    private static let lattice: [Float] = {
        var generator = SplitMix64(state: 0x0BAD_5EED)
        return (0..<latticeSize * latticeSize).map { _ in generator.unit() * 2 - 1 }
    }()

    static func make(width: Int, height: Int) throws -> CGImage {
        precondition(width > 0 && height > 0)
        let byteCount = width * height * 4
        // Each row is written by exactly one iteration of the concurrent loop below.
        nonisolated(unsafe) let pixels = UnsafeMutablePointer<UInt8>.allocate(capacity: byteCount)
        let blobs = blobs
        let lattice = lattice
        // Blob distances are measured in units of the image width so that blobs stay round.
        let verticalScale = Float(height) / Float(width)

        DispatchQueue.concurrentPerform(iterations: height) { row in
            let v = (Float(row) + 0.5) / Float(height)
            var offset = row * width * 4
            for column in 0..<width {
                let u = (Float(column) + 0.5) / Float(width)

                // Sky-to-ground gradient with a warm shift from left to right.
                var red = 0.30 + 0.50 * v + 0.10 * (u - 0.5)
                var green = 0.52 + 0.10 * v + 0.02 * (u - 0.5)
                var blue = 0.85 - 0.47 * v - 0.08 * (u - 0.5)

                for blob in blobs {
                    let dx = u - blob.x
                    let dy = (v - blob.y) * verticalScale
                    let distanceSquared = dx * dx + dy * dy
                    let radiusSquared = blob.radius * blob.radius
                    // Beyond three radii the Gaussian weight is below 1.2%, so the blob is skipped.
                    guard distanceSquared < 9 * radiusSquared else { continue }
                    let weight = blob.opacity * exp(-distanceSquared / (2 * radiusSquared))
                    red += (blob.red - red) * weight
                    green += (blob.green - green) * weight
                    blue += (blob.blue - blue) * weight
                }

                let coarse = valueNoise(lattice, u * 6, v * 6 * verticalScale)
                let fine = valueNoise(lattice, u * 23 + 17, v * 23 * verticalScale + 5)
                let brightness = 1 + 0.16 * coarse + 0.08 * fine

                let grain = mixed(UInt64(column) &* 0x9E37_79B9_7F4A_7C15 &+ UInt64(row) &* 0xC2B2_AE3D_27D4_EB4F)
                let shared = signedUnit(grain, shift: 0) * 0.018
                red = red * brightness + shared + signedUnit(grain, shift: 16) * 0.012
                green = green * brightness + shared + signedUnit(grain, shift: 32) * 0.012
                blue = blue * brightness + shared + signedUnit(grain, shift: 48) * 0.012

                pixels[offset] = channel(red)
                pixels[offset + 1] = channel(green)
                pixels[offset + 2] = channel(blue)
                pixels[offset + 3] = 255
                offset += 4
            }
        }

        let data = Data(
            bytesNoCopy: pixels, count: byteCount, deallocator: .custom { pointer, _ in pointer.deallocate() })
        guard
            let provider = CGDataProvider(data: data as CFData),
            let image = CGImage(
                width: width,
                height: height,
                bitsPerComponent: 8,
                bitsPerPixel: 32,
                bytesPerRow: width * 4,
                space: ImageSupport.sRGB,
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                provider: provider,
                decode: nil,
                shouldInterpolate: true,
                intent: .defaultIntent
            )
        else {
            throw BenchError("Could not create the procedural image at \(width)x\(height).")
        }
        return image
    }

    @inline(__always)
    private static func mixed(_ value: UInt64) -> UInt64 {
        var z = value
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// Reads 16 bits of `hash` as a value in `-1...1`.
    @inline(__always)
    private static func signedUnit(_ hash: UInt64, shift: UInt64) -> Float {
        Float((hash >> shift) & 0xFFFF) / 32767.5 - 1
    }

    @inline(__always)
    private static func channel(_ value: Float) -> UInt8 {
        UInt8(max(0, min(255, value * 255 + 0.5)))
    }

    /// Smoothly interpolated lattice noise in `-1...1`.
    @inline(__always)
    private static func valueNoise(_ lattice: [Float], _ x: Float, _ y: Float) -> Float {
        let cellX = Int(x.rounded(.down))
        let cellY = Int(y.rounded(.down))
        let fractionX = x - Float(cellX)
        let fractionY = y - Float(cellY)
        let smoothX = fractionX * fractionX * (3 - 2 * fractionX)
        let smoothY = fractionY * fractionY * (3 - 2 * fractionY)
        let mask = latticeSize - 1
        let x0 = cellX & mask
        let x1 = (cellX + 1) & mask
        let y0 = (cellY & mask) * latticeSize
        let y1 = ((cellY + 1) & mask) * latticeSize
        let top = lattice[y0 + x0] + (lattice[y0 + x1] - lattice[y0 + x0]) * smoothX
        let bottom = lattice[y1 + x0] + (lattice[y1 + x1] - lattice[y1 + x0]) * smoothX
        return top + (bottom - top) * smoothY
    }
}
