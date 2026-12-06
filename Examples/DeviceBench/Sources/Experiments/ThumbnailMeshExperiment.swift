import Foundation
import PaletteKit

/// Measures how long it takes to fit a `ThumbnailMesh` to each encoded test image and to render
/// it into a bitmap.
struct ThumbnailMeshExperiment: Experiment {
    let name = "thumbnailmesh"
    let summary = "ThumbnailMesh fit and bitmap render time"

    private static let fitRuns = 7
    private static let renderRuns = 20

    /// Grid sizes as control points along the longer and the shorter side of the image.
    private static let grids: [(name: String, long: Int, short: Int)] = [("4x4", 4, 4), ("4x3", 4, 3)]

    /// Bitmap sizes as the longer and the shorter side in pixels: the size the placeholder view
    /// falls back to before `MeshGradient` exists, and a typical list thumbnail at 3x.
    private static let renderSizes: [(name: String, long: Int, short: Int)] = [("64", 64, 64), ("360x240", 360, 240)]

    private struct Record: Encodable, Sendable {
        let image: String
        let encoding: String
        let size: String
        let width: Int
        let height: Int
        let grid: String
        let columns: Int
        let rows: Int
        let dataBytes: Int
        let warmupRuns: Int
        let runs: Int
        /// The duration measured around `ThumbnailMesh.init(fitting:columns:rows:)`, which includes decoding.
        let fitMs: TimingSummary
        let renderRuns: Int
        /// `ThumbnailMesh.makeCGImage(width:height:)` at each size in `renderSizes`, keyed by its name.
        let renderMs: [String: TimingSummary]
    }

    func run(_ context: BenchContext) async throws {
        let images = await context.images.encodedImages(reportingTo: context)
        guard !images.isEmpty else {
            throw BenchError("No test image could be generated.")
        }

        for (index, image) in images.enumerated() {
            context.progress("\(index + 1)/\(images.count) \(image.label)")
            let data: Data
            do {
                data = try image.load()
            } catch {
                await context.emitFailure(error, subject: subject(image, grid: nil))
                continue
            }
            let isLandscape = image.width >= image.height
            let source = ImageSource.data(data)

            for grid in Self.grids {
                let columns = isLandscape ? grid.long : grid.short
                let rows = isLandscape ? grid.short : grid.long
                do {
                    // The warm-up run absorbs first-use costs such as ImageIO plug-in loading.
                    var mesh = try await ThumbnailMesh(fitting: source, columns: columns, rows: rows)
                    var fitSamples: [Double] = []
                    for _ in 0..<Self.fitRuns {
                        let start = Timing.clock.now
                        mesh = try await ThumbnailMesh(fitting: source, columns: columns, rows: rows)
                        fitSamples.append(Timing.milliseconds(Timing.clock.now - start))
                    }

                    var renderMs: [String: TimingSummary] = [:]
                    for size in Self.renderSizes {
                        let width = isLandscape ? size.long : size.short
                        let height = isLandscape ? size.short : size.long
                        guard mesh.makeCGImage(width: width, height: height) != nil else {
                            throw BenchError("ThumbnailMesh could not render a \(width) by \(height) bitmap.")
                        }
                        let samples = Timing.repeated(runs: Self.renderRuns) {
                            mesh.makeCGImage(width: width, height: height)
                        }.samples
                        renderMs[size.name] = TimingSummary(samples)
                    }

                    await context.emit(
                        Record(
                            image: image.image,
                            encoding: image.encoding.rawValue,
                            size: image.size.rawValue,
                            width: image.width,
                            height: image.height,
                            grid: grid.name,
                            columns: columns,
                            rows: rows,
                            dataBytes: mesh.data.count,
                            warmupRuns: 1,
                            runs: Self.fitRuns,
                            fitMs: TimingSummary(fitSamples),
                            renderRuns: Self.renderRuns,
                            renderMs: renderMs
                        )
                    )
                } catch {
                    await context.emitFailure(error, subject: subject(image, grid: grid.name))
                }
            }
        }
    }

    private func subject(_ image: EncodedImage, grid: String?) -> [String: String] {
        var subject = ["image": image.image, "encoding": image.encoding.rawValue, "size": image.size.rawValue]
        subject["grid"] = grid
        return subject
    }
}
