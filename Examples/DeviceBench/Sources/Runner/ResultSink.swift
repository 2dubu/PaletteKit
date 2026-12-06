import Foundation

/// Writes protocol lines to standard output without `stdio` buffering.
///
/// `print` buffers whole blocks when standard output is a pipe, which would hold results back
/// until the process exits and lose them if it is killed.
enum Console {
    static let resultPrefix = "DEVICEBENCH_RESULT"
    static let progressPrefix = "DEVICEBENCH_PROGRESS"
    static let errorPrefix = "DEVICEBENCH_ERROR"
    static let doneMarker = "DEVICEBENCH_DONE"

    static func writeLine(_ line: String) {
        try? FileHandle.standardOutput.write(contentsOf: Data((line + "\n").utf8))
    }
}

extension ProcessInfo.ThermalState {
    var label: String {
        switch self {
        case .nominal: "nominal"
        case .fair: "fair"
        case .serious: "serious"
        case .critical: "critical"
        @unknown default: "unknown"
        }
    }
}

/// Collects result records, prints each as one `DEVICEBENCH_RESULT <json>` line and mirrors
/// them to `Documents/results.json`.
actor ResultSink {
    /// The fields added to every record, next to which the payload encodes its own fields.
    private struct Envelope<Payload: Encodable>: Encodable {
        let experiment: String
        let sequence: Int
        let elapsedSeconds: Double
        /// Recorded per record because a rising thermal state explains slower timings later in a run.
        let thermalState: String
        let payload: Payload

        private enum CodingKeys: String, CodingKey {
            case experiment
            case sequence
            case elapsedSeconds
            case thermalState
        }

        func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(experiment, forKey: .experiment)
            try container.encode(sequence, forKey: .sequence)
            try container.encode(elapsedSeconds, forKey: .elapsedSeconds)
            try container.encode(thermalState, forKey: .thermalState)
            try payload.encode(to: encoder)
        }
    }

    private struct FailureRecord: Encodable, Sendable {
        let error: String
        let subject: [String: String]
    }

    private static let persistInterval = Duration.seconds(2)

    private let resultsURL: URL
    private let runID: String?
    private let encoder: JSONEncoder
    private let start = Timing.clock.now
    private var records: [Data] = []
    private var lastPersisted = Timing.clock.now
    private(set) var failureCount = 0

    init(resultsURL: URL, runID: String?) {
        self.resultsURL = resultsURL
        self.runID = runID
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        encoder.nonConformingFloatEncodingStrategy = .convertToString(
            positiveInfinity: "inf",
            negativeInfinity: "-inf",
            nan: "nan"
        )
        self.encoder = encoder
    }

    func emit<Payload: Encodable & Sendable>(experiment: String, payload: Payload) {
        let envelope = Envelope(
            experiment: experiment,
            sequence: records.count,
            elapsedSeconds: Timing.milliseconds(Timing.clock.now - start).rounded() / 1000,
            thermalState: ProcessInfo.processInfo.thermalState.label,
            payload: payload
        )
        do {
            let data = try encoder.encode(envelope)
            records.append(data)
            Console.writeLine("\(Console.resultPrefix) \(String(decoding: data, as: UTF8.self))")
        } catch {
            failureCount += 1
            Console.writeLine("\(Console.errorPrefix) could not encode a \(experiment) record: \(error)")
        }
        // Rewriting the file for every record would cost more than the records of a long run.
        if Timing.clock.now - lastPersisted >= Self.persistInterval {
            persist(done: false)
        }
    }

    func emitFailure(experiment: String, message: String, subject: [String: String]) {
        failureCount += 1
        emit(experiment: experiment, payload: FailureRecord(error: message, subject: subject))
    }

    /// Writes the results collected so far, replacing any file left by an earlier launch.
    func persist(done: Bool) {
        lastPersisted = Timing.clock.now
        let runIDJSON = runID.flatMap { try? encoder.encode($0) }.map { String(decoding: $0, as: UTF8.self) } ?? "null"
        var document = Data("{\"schema_version\":1,\"run_id\":\(runIDJSON),\"done\":\(done),\"results\":[".utf8)
        for (index, record) in records.enumerated() {
            document.append(contentsOf: (index == 0 ? "\n" : ",\n").utf8)
            document.append(record)
        }
        document.append(contentsOf: "\n]}\n".utf8)
        do {
            try document.write(to: resultsURL, options: .atomic)
        } catch {
            Console.writeLine("\(Console.errorPrefix) could not write \(resultsURL.lastPathComponent): \(error)")
        }
    }

    var recordCount: Int {
        records.count
    }
}
