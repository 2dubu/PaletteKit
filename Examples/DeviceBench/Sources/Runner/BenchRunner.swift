import Foundation
import UIKit

/// Runs the selected experiments in order and reports the results on standard output and in
/// `Documents/results.json`.
struct BenchRunner: Sendable {
    static let resultsFileName = "results.json"

    let options: LaunchOptions
    /// Receives one line per progress update, on the benchmark task and not on the main actor.
    let reportProgress: @Sendable (String) -> Void

    /// Runs to completion, then exits the process when `LaunchOptions.exitWhenDone` is set.
    ///
    /// Call this from a detached task: the measured work must not share the main actor with the UI.
    func run() async {
        let sink = ResultSink(
            resultsURL: URL.documentsDirectory.appendingPathComponent(Self.resultsFileName),
            runID: options.runID
        )
        // An earlier launch may have left a finished file that a caller could mistake for this run.
        await sink.persist(done: false)

        // A suspended app resumes with timings that include the time it was not running, so the
        // results must show where that happened.
        let backgroundObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didEnterBackgroundNotification,
            object: nil,
            queue: nil
        ) { _ in
            Task {
                await sink.emitFailure(
                    experiment: "run",
                    message: "The app entered the background; timings measured around this record are unreliable.",
                    subject: [:]
                )
            }
        }
        defer {
            NotificationCenter.default.removeObserver(backgroundObserver)
        }

        let experiments: [any Experiment]
        do {
            experiments = try ExperimentRegistry.resolve(options.requestedExperiments)
        } catch {
            Console.writeLine("\(Console.errorPrefix) \(error)")
            reportProgress("Failed: \(error)")
            if options.exitWhenDone {
                exit(2)
            }
            return
        }

        // Launch animations and the first frame would otherwise overlap with the first measurements.
        try? await Task.sleep(for: .seconds(1))

        let context = BenchContext(
            experiment: "",
            selectedExperiments: experiments.map(\.name),
            options: options,
            images: TestImageStore(),
            sink: sink,
            reportProgress: reportProgress
        )
        let runStart = Timing.clock.now
        for experiment in experiments {
            let context = context.scoped(to: experiment.name)
            context.progress(experiment.summary)
            do {
                try await experiment.run(context)
            } catch {
                await context.emitFailure(error)
            }
            await sink.persist(done: false)
        }
        await sink.persist(done: true)

        let seconds = Int((Timing.milliseconds(Timing.clock.now - runStart) / 1000).rounded())
        let recordCount = await sink.recordCount
        let failureCount = await sink.failureCount
        reportProgress("Done: \(recordCount) records, \(failureCount) failures, \(seconds) s")
        Console.writeLine(Console.doneMarker)
        if options.exitWhenDone {
            exit(0)
        }
    }
}
