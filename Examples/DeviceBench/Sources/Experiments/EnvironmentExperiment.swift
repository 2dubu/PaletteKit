import Darwin
import Foundation
import PaletteKit
import os

/// Describes the device, the operating system and the build that produced the results.
///
/// The thermal state is not a field of this record's payload: `ResultSink` adds `thermal_state`
/// to every record, this one included.
struct EnvironmentExperiment: Experiment {
    static let experimentName = "environment"

    let name = EnvironmentExperiment.experimentName
    let summary = "Device, operating system and build"

    private struct Record: Encodable, Sendable {
        /// The value of `utsname.machine`, which on a simulator is the architecture of the host Mac.
        let machine: String
        /// The hardware model identifier: `machine` on a device, the simulated model on a simulator.
        let model: String
        let isSimulator: Bool
        let osVersion: String
        let osBuild: String
        let processorCount: Int
        let activeProcessorCount: Int
        let performanceCoreCount: Int?
        let efficiencyCoreCount: Int?
        let physicalMemoryBytes: UInt64
        /// The memory the process may still allocate before the system terminates it.
        let availableMemoryBytes: Int
        let footprintBytes: UInt64?
        let lowPowerMode: Bool
        let buildConfiguration: String
        let palettekitVersion: String
        let runId: String?
        let selectedExperiments: [String]
        let fixtureSource: String
        let fixtureCount: Int
        let startedAt: String
        let taskPriority: String
        let runsOnMainThread: Bool
    }

    func run(_ context: BenchContext) async throws {
        let process = ProcessInfo.processInfo
        let version = process.operatingSystemVersion
        let machine = Self.machineIdentifier()
        let baseImages = await context.images.baseImages()

        #if targetEnvironment(simulator)
        let isSimulator = true
        let model = process.environment["SIMULATOR_MODEL_IDENTIFIER"] ?? machine
        #else
        let isSimulator = false
        let model = machine
        #endif

        #if DEBUG
        let buildConfiguration = "Debug"
        #else
        let buildConfiguration = "Release"
        #endif

        await context.emit(
            Record(
                machine: machine,
                model: model,
                isSimulator: isSimulator,
                osVersion: "\(version.majorVersion).\(version.minorVersion).\(version.patchVersion)",
                osBuild: process.operatingSystemVersionString,
                processorCount: process.processorCount,
                activeProcessorCount: process.activeProcessorCount,
                performanceCoreCount: Self.sysctlInteger("hw.perflevel0.physicalcpu"),
                efficiencyCoreCount: Self.sysctlInteger("hw.perflevel1.physicalcpu"),
                physicalMemoryBytes: process.physicalMemory,
                availableMemoryBytes: os_proc_available_memory(),
                footprintBytes: MemoryProbe.footprint(),
                lowPowerMode: process.isLowPowerModeEnabled,
                buildConfiguration: buildConfiguration,
                palettekitVersion: paletteKitVersion,
                runId: context.options.runID,
                selectedExperiments: context.selectedExperiments,
                fixtureSource: baseImages.first?.source ?? "none",
                fixtureCount: baseImages.count,
                startedAt: ISO8601DateFormatter().string(from: Date()),
                taskPriority: Self.priorityLabel(Task.currentPriority),
                runsOnMainThread: Self.isMainThread()
            )
        )
    }

    private static func machineIdentifier() -> String {
        var systemInfo = utsname()
        uname(&systemInfo)
        return withUnsafeBytes(of: &systemInfo.machine) { raw in
            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
    }

    private static func sysctlInteger(_ name: String) -> Int? {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return nil }
        return Int(value)
    }

    private static func priorityLabel(_ priority: TaskPriority) -> String {
        switch priority {
        case .high: "high"
        case .medium: "medium"
        case .low: "low"
        case .background: "background"
        default: "raw-\(priority.rawValue)"
        }
    }

    /// Synchronous so that it can be called from an asynchronous context.
    private static func isMainThread() -> Bool {
        pthread_main_np() != 0
    }
}
