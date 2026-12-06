import PaletteKit
import SwiftUI
import UIKit

struct CardLabView: View {
    let palette: Palette
    let swatches: SwatchMap?

    @State private var direction: GradientDirection = .linear
    @State private var axis: LabAxis = .bottomLeftToTopRight
    @State private var colorCount: ColorCount = .two
    @State private var strategy: SwatchStrategy = .vibrant
    @State private var shape: LabShape = .rectangle
    @State private var grain: GrainStyle = .standard
    @State private var shareImage: UIImage?
    @State private var showShare = false

    /// Demo-only — picker selection driving which `Shape` is applied via
    /// `.clipShape(...)` after `PaletteGraphic`. Real consumers pass any
    /// SwiftUI `Shape` directly to `.clipShape`.
    enum LabShape: String, CaseIterable, Identifiable {
        case circle = "Circle"
        case rectangle = "Rectangle"

        var id: String { rawValue }
    }

    /// Demo-only — preset axis directions for the linear gradient picker.
    /// Real consumers pass any `UnitPoint` pair to `Configuration.linearStart`
    /// / `linearEnd`.
    enum LabAxis: String, CaseIterable, Identifiable {
        case bottomLeftToTopRight = "↗"
        case topLeftToBottomRight = "↘"
        case leftToRight          = "→"
        case topToBottom          = "↓"

        var id: String { rawValue }

        var start: UnitPoint {
            switch self {
            case .bottomLeftToTopRight: return .bottomLeading
            case .topLeftToBottomRight: return .topLeading
            case .leftToRight:          return .leading
            case .topToBottom:          return .top
            }
        }
        var end: UnitPoint {
            switch self {
            case .bottomLeftToTopRight: return .topTrailing
            case .topLeftToBottomRight: return .bottomTrailing
            case .leftToRight:          return .trailing
            case .topToBottom:          return .bottom
            }
        }
    }

    private var configuration: PaletteGraphic.Configuration {
        .init(
            direction: direction,
            linearStart: axis.start,
            linearEnd: axis.end,
            colorCount: colorOptions.selection(preserving: colorCount),
            swatchStrategy: strategy,
            grain: grain
        )
    }

    /// Demo-only color set — center/edge gradient anchors plus
    /// background/accent helpers used by the swatch chip bar and footer
    /// label. Library consumers don't need this: ``PaletteGraphic`` resolves
    /// `center`/`edge` internally. Replicated here purely so the lab can
    /// surface every resolved color visually for inspection.
    private struct ResolvedColors {
        let center: PaletteColor
        let edge: PaletteColor
        let background: PaletteColor
        let accent: PaletteColor

        init(palette: Palette, swatches: SwatchMap?, strategy: SwatchStrategy) {
            let dominant = palette.dominant ?? .black
            let darkest = palette.colors.min(by: { $0.luminance < $1.luminance }) ?? dominant
            let lightest = palette.colors.max(by: { $0.luminance < $1.luminance }) ?? dominant

            switch strategy {
            case .vibrant:
                self.center = swatches?.vibrant?.color
                    ?? swatches?.lightVibrant?.color
                    ?? dominant
                self.edge = swatches?.darkVibrant?.color
                    ?? swatches?.darkMuted?.color
                    ?? darkest
            case .contrast:
                self.center = swatches?.lightVibrant?.color
                    ?? swatches?.vibrant?.color
                    ?? lightest
                self.edge = swatches?.darkMuted?.color
                    ?? swatches?.darkVibrant?.color
                    ?? darkest
            case .muted:
                self.center = swatches?.muted?.color
                    ?? swatches?.lightMuted?.color
                    ?? dominant
                self.edge = swatches?.darkMuted?.color
                    ?? swatches?.darkVibrant?.color
                    ?? darkest
            }

            self.background = swatches?.lightMuted?.color
                ?? swatches?.lightVibrant?.color
                ?? lightest
            self.accent = swatches?.darkVibrant?.color
                ?? swatches?.vibrant?.color
                ?? darkest
        }
    }

    private var resolvedColors: ResolvedColors {
        ResolvedColors(palette: palette, swatches: swatches, strategy: strategy)
    }

    private var colorOptions: GraphicColorOptions {
        GraphicColorOptions(palette: palette, swatches: swatches, strategy: strategy)
    }

    var body: some View {
        let cp = resolvedColors
        VStack(spacing: 12) {
            directionPicker
                .padding(.horizontal, 16)
                .padding(.top, 12)

            if direction == .linear {
                axisPicker
                    .padding(.horizontal, 16)
            }

            stopsPicker
                .padding(.horizontal, 16)

            strategyPicker
                .padding(.horizontal, 16)

            shapePicker
                .padding(.horizontal, 16)

            grainPicker
                .padding(.horizontal, 16)

            graphicArea(cp: cp)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            swatchChipBar(cp: cp)
                .padding(.horizontal, 24)

            footerLabel(cp: cp)
                .padding(.horizontal, 24)
                .padding(.bottom, 14)
        }
        .background(Color(cp.background).opacity(0.55).ignoresSafeArea())
        .navigationTitle("Graphic Lab")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: colorOptions, initial: true) { _, options in
            colorCount = options.selection(preserving: colorCount)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task { await captureAndShare() }
                } label: {
                    Image(systemName: "square.and.arrow.up")
                }
                .accessibilityLabel("Share PNG")
            }
        }
        .sheet(isPresented: $showShare) {
            if let shareImage {
                ShareSheet(items: [shareImage])
            }
        }
    }

    private var directionPicker: some View {
        Picker("Direction", selection: $direction) {
            ForEach(GradientDirection.allCases, id: \.self) { d in Text(d.label).tag(d) }
        }
        .pickerStyle(.segmented)
    }

    private var axisPicker: some View {
        Picker("Axis", selection: $axis) {
            ForEach(LabAxis.allCases) { a in Text(a.rawValue).tag(a) }
        }
        .pickerStyle(.segmented)
    }

    private var stopsPicker: some View {
        let options = colorOptions
        return VStack(spacing: 4) {
            GraphicColorCountPicker(selection: $colorCount, options: options)
                .fixedSize(horizontal: false, vertical: true)

            if options.isSingleColor {
                Text("The current combination produces a single color.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("graphic.singleColor")
            }
        }
    }

    private var strategyPicker: some View {
        Picker("Strategy", selection: $strategy) {
            ForEach(SwatchStrategy.allCases, id: \.self) { s in Text(s.label).tag(s) }
        }
        .pickerStyle(.segmented)
    }

    private var shapePicker: some View {
        Picker("Shape", selection: $shape) {
            ForEach(LabShape.allCases) { s in Text(s.rawValue).tag(s) }
        }
        .pickerStyle(.segmented)
    }

    private var grainPicker: some View {
        Picker("Grain", selection: $grain) {
            ForEach(GrainStyle.allCases, id: \.self) { s in Text(s.label).tag(s) }
        }
        .pickerStyle(.segmented)
    }

    @ViewBuilder
    private func graphicArea(cp: ResolvedColors) -> some View {
        let graphic = PaletteGraphic(palette: palette, swatches: swatches, configuration: configuration)
            .aspectRatio(1.0, contentMode: .fit)

        Group {
            switch shape {
            case .circle:    graphic.clipShape(Circle())
            case .rectangle: graphic.clipShape(Rectangle())
            }
        }
        .padding(.horizontal, 36)
        .shadow(color: Color(cp.edge).opacity(0.18), radius: 18, x: 0, y: 12)
    }

    private func swatchChipBar(cp: ResolvedColors) -> some View {
        HStack(spacing: 8) {
            chip(label: "center", color: cp.center, cp: cp)
            chip(label: "edge", color: cp.edge, cp: cp)
            chip(label: "bg", color: cp.background, cp: cp)
        }
        .frame(maxWidth: .infinity, alignment: .center)
    }

    private func chip(label: String, color: PaletteColor, cp: ResolvedColors) -> some View {
        VStack(spacing: 3) {
            RoundedRectangle(cornerRadius: 6)
                .fill(Color(color))
                .frame(width: 44, height: 24)
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(Color.black.opacity(0.08), lineWidth: 0.5)
                )
            Text(color.hex)
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(Color(cp.accent).opacity(0.6))
            Text(label)
                .font(.system(size: 8, design: .rounded))
                .foregroundStyle(Color(cp.accent).opacity(0.45))
        }
    }

    private func footerLabel(cp: ResolvedColors) -> some View {
        VStack(spacing: 2) {
            Text("\(direction.label) · \(strategy.label) · \(grain.label)")
                .font(.system(.caption, design: .rounded, weight: .semibold))
                .foregroundStyle(Color(cp.accent).opacity(0.85))
            Text(direction.subtitle)
                .font(.system(size: 10, design: .rounded))
                .foregroundStyle(Color(cp.accent).opacity(0.55))
        }
        .frame(maxWidth: .infinity, alignment: .center)
    }

    @MainActor
    private func captureAndShare() async {
        let size = CGSize(width: 1080, height: 1350)
        let baseGraphic = PaletteGraphic(palette: palette, swatches: swatches, configuration: configuration)
            .frame(width: size.width, height: size.height)
        switch shape {
        case .circle:
            shareImage = CardExport.snapshot(baseGraphic.clipShape(Circle()), size: size)
        case .rectangle:
            shareImage = CardExport.snapshot(baseGraphic.clipShape(Rectangle()), size: size)
        }
        showShare = true
    }
}

// MARK: - Labels

// PaletteKit's option types carry no display text, so the demo names them.

private extension GradientDirection {
    var label: String {
        switch self {
        case .linear: "Linear"
        case .radial: "Radial"
        }
    }

    var subtitle: String {
        switch self {
        case .linear: "diagonal flow"
        case .radial: "off-center radial"
        }
    }
}

private extension SwatchStrategy {
    var label: String {
        switch self {
        case .vibrant: "Vibrant"
        case .contrast: "Contrast"
        case .muted: "Muted"
        }
    }
}

private extension GrainStyle {
    var label: String {
        switch self {
        case .none: "None"
        case .subtle: "Subtle"
        case .standard: "Standard"
        case .heavy: "Heavy"
        }
    }
}
