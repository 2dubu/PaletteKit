import Darwin
import Foundation
import os

/// Reads the memory footprint that iOS charges to this process.
enum MemoryProbe {
    /// Returns `task_vm_info.phys_footprint` in bytes, or `nil` when the kernel call fails.
    static func footprint() -> UInt64? {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), rebound, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        return info.phys_footprint
    }
}

/// Polls `MemoryProbe.footprint()` on its own thread to catch the transient peak of one operation.
///
/// Timed runs never use a sampler: the polling thread would compete with the measured work.
final class PeakFootprintSampler: Sendable {
    private struct State {
        var peak: UInt64 = 0
        var isRunning = true
    }

    private let state = OSAllocatedUnfairLock(initialState: State())
    private let finished = DispatchSemaphore(value: 0)

    init(intervalMicroseconds: UInt32 = 1000) {
        let state = state
        let finished = finished
        let thread = Thread {
            while state.withLock({ $0.isRunning }) {
                if let footprint = MemoryProbe.footprint() {
                    state.withLock { $0.peak = max($0.peak, footprint) }
                }
                usleep(intervalMicroseconds)
            }
            finished.signal()
        }
        thread.name = "DeviceBench.PeakFootprintSampler"
        thread.qualityOfService = .userInteractive
        thread.start()
    }

    /// Stops polling and returns the highest footprint seen, or `nil` when no sample succeeded.
    func stop() -> UInt64? {
        state.withLock { $0.isRunning = false }
        finished.wait()
        let peak = state.withLock { $0.peak }
        return peak == 0 ? nil : peak
    }
}
