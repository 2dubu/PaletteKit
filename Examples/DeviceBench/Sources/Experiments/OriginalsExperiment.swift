import Foundation
import PaletteKit

/// Measures a default palette extraction on camera files exactly as they were shot.
///
/// Put the files in `Fixtures/Originals/`. Unlike the generated test images they are not
/// re-encoded, so their tile layout, embedded thumbnail and color profile are the camera's.
struct OriginalsExperiment: Experiment {
    let name = "originals"
    let summary = "Default extraction on unmodified camera files"

    private static let runs = 7

    private struct Record: Encodable, Sendable {
        let file: String
        let encodedBytes: Int
        let width: Int
        let height: Int
        let warmupRuns: Int
        let runs: Int
        /// The duration measured around `PaletteExtractor.palette(from:options:)` with default options.
        let wallMs: TimingSummary
        /// The highest footprint polled during one additional run that is not timed.
        let peakDuringBytes: UInt64?
        let palette: [String]
    }

    func run(_ context: BenchContext) async throws {
        guard
            let directory = Bundle.main.resourceURL?.appendingPathComponent("Fixtures/Originals", isDirectory: true),
            let urls = try? FileManager.default.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            ),
            !urls.isEmpty
        else {
            context.progress("no files in Fixtures/Originals: skipped")
            return
        }

        let extractor = PaletteExtractor()
        let files = urls.sorted { $0.lastPathComponent < $1.lastPathComponent }
        for (index, url) in files.enumerated() {
            context.progress("\(index + 1)/\(files.count) \(url.lastPathComponent)")
            do {
                guard let size = ImageSupport.orientedSize(at: url) else {
                    throw BenchError("ImageIO cannot read the file.")
                }
                let data = try Data(contentsOf: url)
                let source = ImageSource.data(data)

                // The warm-up run absorbs first-use costs such as ImageIO plug-in loading.
                var palette = try await extractor.palette(from: source)
                var samples: [Double] = []
                for _ in 0..<Self.runs {
                    let start = Timing.clock.now
                    palette = try await extractor.palette(from: source)
                    samples.append(Timing.milliseconds(Timing.clock.now - start))
                }

                let sampler = PeakFootprintSampler()
                _ = try? await extractor.palette(from: source)
                let peak = sampler.stop()

                await context.emit(
                    Record(
                        file: url.lastPathComponent,
                        encodedBytes: data.count,
                        width: size.width,
                        height: size.height,
                        warmupRuns: 1,
                        runs: Self.runs,
                        wallMs: TimingSummary(samples),
                        peakDuringBytes: peak,
                        palette: palette.colors.map(\.hex)
                    )
                )
            } catch {
                await context.emitFailure(error, subject: ["file": url.lastPathComponent])
            }
        }
    }
}
