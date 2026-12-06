import Foundation

/// A self-contained measurement that reports its results through a `BenchContext`.
///
/// To add an experiment, create one file in this folder with a conforming type and append an
/// instance to `ExperimentRegistry.all`. Emit one `Encodable` record per measured case; report a
/// failed case with `BenchContext.emitFailure(_:subject:)` and keep going. A thrown error ends
/// only this experiment and is recorded as its failure.
protocol Experiment: Sendable {
    /// The name accepted by `--run` and stored in the `experiment` field of each record.
    var name: String { get }
    /// One line shown on screen and in the console when the experiment starts.
    var summary: String { get }

    /// Runs off the main actor at user-initiated priority.
    func run(_ context: BenchContext) async throws
}

enum ExperimentRegistry {
    /// Every experiment, in execution order.
    static let all: [any Experiment] = [
        EnvironmentExperiment(),
        ExtractionExperiment(),
        ThumbnailMeshExperiment(),
        DecodeExperiment(),
        OriginalsExperiment(),
    ]

    /// Returns the experiments to run, in registry order. `requested == nil` selects all of them.
    ///
    /// `environment` is always included: results without the device description cannot be compared.
    static func resolve(_ requested: [String]?) throws -> [any Experiment] {
        guard let requested else { return all }
        let known = Set(all.map(\.name))
        let unknown = requested.filter { !known.contains($0) }
        guard unknown.isEmpty else {
            let available = all.map(\.name).joined(separator: ", ")
            throw BenchError("Unknown experiment: \(unknown.joined(separator: ", ")). Available: \(available).")
        }
        return all.filter { $0.name == EnvironmentExperiment.experimentName || requested.contains($0.name) }
    }
}
