import Foundation

/// The launch arguments that `run.sh` passes to the app.
///
/// - `--run <name[,name...]>`: the experiments to run. Omitted or `all` runs every experiment.
/// - `--exit-when-done`: terminate the process after the last experiment.
/// - `--run-id <id>`: an opaque token copied into the results so that a caller can tell its run
///   from a `results.json` left by an earlier launch.
struct LaunchOptions: Sendable {
    var requestedExperiments: [String]?
    var exitWhenDone = false
    var runID: String?

    init(arguments: [String]) {
        var remaining = arguments.dropFirst().makeIterator()
        while let argument = remaining.next() {
            switch argument {
            case "--run":
                if let value = remaining.next() {
                    setRequestedExperiments(value)
                }
            case "--exit-when-done":
                exitWhenDone = true
            case "--run-id":
                runID = remaining.next()
            default:
                // Xcode and the system append their own arguments, so unknown ones are ignored.
                if argument.hasPrefix("--run=") {
                    setRequestedExperiments(String(argument.dropFirst("--run=".count)))
                }
            }
        }
    }

    private mutating func setRequestedExperiments(_ value: String) {
        let names =
            value
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
            .filter { !$0.isEmpty }
        requestedExperiments = names.isEmpty || names.contains("all") ? nil : names
    }
}
