import Foundation

/// Everything an `Experiment` needs to report results and to obtain shared inputs.
struct BenchContext: Sendable {
    /// The name stored in the `experiment` field of every record emitted through this context.
    let experiment: String
    /// The names of the experiments in this run, in execution order.
    let selectedExperiments: [String]
    let options: LaunchOptions
    let images: TestImageStore
    let sink: ResultSink
    let reportProgress: @Sendable (String) -> Void

    /// Emits one result record. `payload` is encoded with snake case keys.
    func emit(_ payload: some Encodable & Sendable) async {
        await sink.emit(experiment: experiment, payload: payload)
    }

    /// Emits a record with an `error` field for one failed case, so that the remaining cases still run.
    func emitFailure(_ error: any Error, subject: [String: String] = [:]) async {
        await sink.emitFailure(experiment: experiment, message: String(describing: error), subject: subject)
    }

    /// Shows what is running, on screen and in the console.
    ///
    /// Call it between timed regions only: it writes to standard output and wakes the main actor.
    func progress(_ message: String) {
        let line = "\(experiment): \(message)"
        Console.writeLine("\(Console.progressPrefix) \(line)")
        reportProgress(line)
    }

    /// Returns a context that files its records under another experiment name.
    func scoped(to experiment: String) -> BenchContext {
        BenchContext(
            experiment: experiment,
            selectedExperiments: selectedExperiments,
            options: options,
            images: images,
            sink: sink,
            reportProgress: reportProgress
        )
    }
}
