import PaletteKit
import SwiftUI

struct ExtractionOptionsSheet: View {
    let initialConfiguration: PaletteExtractor.Configuration
    let onDone: (PaletteExtractor.Configuration) -> Void

    @State private var working: PaletteExtractor.Configuration
    @State private var readsFullResolution: Bool
    @State private var maximumPixelSize: Int

    @Environment(\.dismiss) private var dismiss

    init(
        initialConfiguration: PaletteExtractor.Configuration,
        onDone: @escaping (PaletteExtractor.Configuration) -> Void
    ) {
        self.initialConfiguration = initialConfiguration
        self.onDone = onDone

        _working = State(initialValue: initialConfiguration)
        _readsFullResolution = State(initialValue: initialConfiguration.maximumPixelSize == nil)
        _maximumPixelSize = State(initialValue: initialConfiguration.maximumPixelSize ?? 256)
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
            Stepper(value: $working.maximumColorCount, in: 1...20) {
                LabeledContent("Maximum color count", value: "\(working.maximumColorCount)")
            }
        }
    }

    private var filterSection: some View {
        Section("Filters") {
            Toggle(isOn: $working.ignoresWhite) {
                HelpLabel(
                    title: "Ignore white pixels",
                    help: "Filters out near-white pixels (above whiteThreshold) so a white background doesn't dominate the palette."
                )
            }
            VStack(alignment: .leading, spacing: 6) {
                LabeledContent {
                    Text(String(format: "%.2f", working.minimumSaturation))
                } label: {
                    HelpLabel(
                        title: "Min saturation",
                        help: "Filters out grayish pixels below this HSV saturation. 0 = keep all (default). Raise to skip muted backgrounds and keep only vivid colors."
                    )
                }
                Slider(value: $working.minimumSaturation, in: 0...1, step: 0.05)
            }
        }
    }

    private var performanceSection: some View {
        Section("Performance") {
            Toggle(isOn: $readsFullResolution) {
                HelpLabel(title: "Read at full resolution", help: """
                    By default the image is reduced before its pixels are read, which keeps decoding fast and barely changes the palette. Turn this on to read every pixel of the full image. Slowest.
                    """)
            }
            if !readsFullResolution {
                LabeledContent("Maximum pixel size", value: "\(maximumPixelSize)")
                Slider(
                    value: Binding(
                        get: { Double(maximumPixelSize) },
                        set: { maximumPixelSize = Int($0.rounded()) }
                    ),
                    in: 64 ... 2048,
                    step: 64
                )
            }
        }
    }

    private func resetToDefaults() {
        working = PaletteExtractor.Configuration()
        readsFullResolution = false
        maximumPixelSize = 256
    }

    private func commitAndDismiss() {
        var out = working
        out.maximumPixelSize = readsFullResolution ? nil : maximumPixelSize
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

#Preview("Default") {
    ExtractionOptionsSheet(initialConfiguration: PaletteExtractor.Configuration()) { _ in }
}
