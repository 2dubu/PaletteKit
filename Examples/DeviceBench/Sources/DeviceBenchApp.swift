import SwiftUI
import UIKit

/// Starts the benchmark and holds the progress lines shown on screen while it runs.
@MainActor
@Observable
final class ProgressModel {
    private(set) var lines: [String] = []
    private var hasStarted = false

    /// Starts the benchmark the first time the progress screen appears.
    ///
    /// Starting from the screen, not from `App.init()`, keeps a prewarmed process, which the
    /// system creates before the user opens the app, from running the experiments unseen.
    func startIfNeeded() {
        guard !hasStarted else {
            return
        }
        hasStarted = true
        // A device that locks itself suspends the app in the middle of a run.
        UIApplication.shared.isIdleTimerDisabled = true

        let options = LaunchOptions(arguments: ProcessInfo.processInfo.arguments)
        // Detached so that no measured work inherits the main actor.
        Task.detached(priority: .userInitiated) { [weak self] in
            let runner = BenchRunner(options: options) { line in
                Task { @MainActor in self?.append(line) }
            }
            await runner.run()
        }
    }

    private func append(_ line: String) {
        lines.append(line)
        if lines.count > 200 {
            lines.removeFirst(lines.count - 200)
        }
    }
}

@main
struct DeviceBenchApp: App {
    @State private var model = ProgressModel()

    var body: some Scene {
        WindowGroup {
            ProgressScreen(model: model)
        }
    }
}

private struct ProgressScreen: View {
    let model: ProgressModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("PaletteKit DeviceBench")
                .font(.headline)
            Text(model.lines.last ?? "Starting…")
                .font(.subheadline)
            ScrollView {
                Text(model.lines.suffix(60).joined(separator: "\n"))
                    .font(.caption2.monospaced())
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .defaultScrollAnchor(.bottom)
        }
        .padding()
        .task {
            model.startIfNeeded()
        }
    }
}
