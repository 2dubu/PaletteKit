import Foundation

/// Wall-clock helpers shared by every experiment.
enum Timing {
    static let clock = ContinuousClock()

    static func milliseconds(_ duration: Duration) -> Double {
        Double(duration.components.seconds) * 1000 + Double(duration.components.attoseconds) / 1e15
    }

    /// Runs `body` once and returns its value with the elapsed milliseconds.
    static func measure<Value>(_ body: () throws -> Value) rethrows -> (value: Value, milliseconds: Double) {
        let start = clock.now
        let value = try body()
        return (value, milliseconds(clock.now - start))
    }

    /// Runs `body` `runs` times and returns the last value with every elapsed time in milliseconds.
    static func repeated<Value>(
        runs: Int,
        _ body: () throws -> Value
    ) rethrows -> (value: Value, samples: [Double]) {
        precondition(runs > 0)
        var value: Value?
        var samples: [Double] = []
        for _ in 0..<runs {
            // Releasing the previous result first keeps large outputs from overlapping in memory.
            value = nil
            let run = try measure(body)
            value = run.value
            samples.append(run.milliseconds)
        }
        return (value!, samples)
    }
}

/// The median, minimum and maximum of repeated timings, in milliseconds.
///
/// The number of samples is reported next to the summary as the record's `runs` field.
struct TimingSummary: Encodable, Sendable {
    let median: Double
    let min: Double
    let max: Double

    init(_ samples: [Double]) {
        precondition(!samples.isEmpty)
        let sorted = samples.sorted()
        let middle = sorted.count / 2
        let median = sorted.count.isMultiple(of: 2) ? (sorted[middle - 1] + sorted[middle]) / 2 : sorted[middle]
        self.median = Self.rounded(median)
        self.min = Self.rounded(sorted[0])
        self.max = Self.rounded(sorted[sorted.count - 1])
    }

    /// Keeps a tenth of a microsecond so that result lines stay compact.
    static func rounded(_ milliseconds: Double) -> Double {
        (milliseconds * 10000).rounded() / 10000
    }
}

/// A failure that is reported in a result record instead of ending the run.
struct BenchError: Error, CustomStringConvertible {
    let description: String

    init(_ description: String) {
        self.description = description
    }
}
