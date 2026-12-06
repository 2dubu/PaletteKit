import PaletteKit
import SwiftUI

struct ExtractionOptionsSheet: View {
    let initialOptions: ExtractionOptions
    let onDone: (ExtractionOptions) -> Void

    @State private var working: ExtractionOptions
    @State private var downsampleKind: DownsampleKind
    @State private var maxEdge: Int

    @Environment(\.dismiss) private var dismiss

    init(initialOptions: ExtractionOptions, onDone: @escaping (ExtractionOptions) -> Void) {
        self.initialOptions = initialOptions
        self.onDone = onDone

        _working = State(initialValue: initialOptions)
        switch initialOptions.downsample {
        case .maxEdge(let edge):
            _downsampleKind = State(initialValue: .maxEdge)
            _maxEdge = State(initialValue: edge)
        case .disabled:
            _downsampleKind = State(initialValue: .disabled)
            _maxEdge = State(initialValue: 256)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                resultSection
                filterSection
                performanceSection
            }
            .navigationTitle("Options")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Reset") { resetToDefaults() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { commitAndDismiss() }
                        .bold()
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var resultSection: some View {
        Section("Result") {
            Stepper(value: $working.colorCount, in: 1...20) {
                LabeledContent("Color count", value: "\(working.colorCount)")
            }
        }
    }

    private var filterSection: some View {
        Section("Filters") {
            Toggle(isOn: $working.ignoreWhite) {
                HelpLabel(
                    title: "Ignore white pixels",
                    help: "Filters out near-white pixels (above whiteThreshold) so a white background doesn't dominate the palette."
                )
            }
            VStack(alignment: .leading, spacing: 6) {
                LabeledContent {
                    Text(String(format: "%.2f", working.minSaturation))
                } label: {
                    HelpLabel(
                        title: "Min saturation",
                        help: "Filters out grayish pixels below this HSV saturation. 0 = keep all (default). Raise to skip muted backgrounds and keep only vivid colors."
                    )
                }
                Slider(value: $working.minSaturation, in: 0...1, step: 0.05)
            }
        }
    }

    private var performanceSection: some View {
        Section("Performance") {
            LabeledContent {
                Picker("", selection: $downsampleKind) {
                    ForEach(DownsampleKind.allCases) { kind in
                        Text(kind.label).tag(kind)
                    }
                }
                .labelsHidden()
            } label: {
                HelpLabel(title: "Downsample", help: """
                    How far the image is reduced before its pixels are read.

                    • Max edge — cap the longest side (default 256 px). Palettes barely change above this size, and decoding stays fast.
                    • Disabled — read every pixel of the full image. Slowest.
                    """)
            }
            switch downsampleKind {
            case .maxEdge:
                LabeledContent("Max edge (px)", value: "\(maxEdge)")
                Slider(
                    value: Binding(
                        get: { Double(maxEdge) },
                        set: { maxEdge = Int($0.rounded()) }
                    ),
                    in: 64 ... 2048,
                    step: 64
                )
            case .disabled:
                Text("Reads every pixel of the full image.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func resetToDefaults() {
        working = ExtractionOptions()
        downsampleKind = .maxEdge
        maxEdge = 256
    }

    private func commitAndDismiss() {
        var out = working
        out.downsample = downsampleKind == .disabled ? .disabled : .maxEdge(maxEdge)
        onDone(out)
        dismiss()
    }
}

private struct HelpLabel: View {
    let title: String
    let help: String

    @State private var showHelp = false

    var body: some View {
        HStack(spacing: 4) {
            Text(title)
            Button {
                showHelp = true
            } label: {
                Image(systemName: "info.circle")
                    .imageScale(.small)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Help: \(title)")
            .popover(isPresented: $showHelp) {
                VStack(alignment: .leading, spacing: 12) {
                    Text(title)
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(help)
                        .font(.callout)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(16)
                .frame(width: 300, alignment: .leading)
                .presentationCompactAdaptation(.popover)
            }
        }
    }
}

enum DownsampleKind: String, Hashable, CaseIterable, Identifiable {
    case maxEdge
    case disabled

    var id: String { rawValue }

    var label: String {
        switch self {
        case .maxEdge: return "Max edge"
        case .disabled: return "Disabled"
        }
    }
}

#Preview("Default") {
    ExtractionOptionsSheet(initialOptions: ExtractionOptions()) { _ in }
}
