#if canImport(SwiftUI) && canImport(UIKit)
import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import SwiftUI
import UIKit

/// A view that draws a gradient with film grain from a palette.
///
/// The graphic fills a rectangle that you compose into cards, posters, or
/// images to share. Clip it with `clipShape(_:)` or `mask(_:)` for other
/// shapes. In UIKit, use ``PaletteGraphicView``.
///
/// ```swift
/// PaletteGraphic(palette: palette, swatches: swatches, configuration: .init(
///     direction: .linear,
///     colorCount: .three,
///     swatchStrategy: .vibrant,
///     grain: .standard
/// ))
/// .frame(width: 320, height: 320)
/// .clipShape(RoundedRectangle(cornerRadius: 24))
/// ```
public struct PaletteGraphic: View {
    /// The palette the gradient colors come from.
    public let palette: Palette
    /// The swatches that anchor the gradient, or `nil` to use the palette alone.
    public let swatches: SwatchMap?
    /// The style of the gradient.
    public let configuration: Configuration

    @Environment(\.displayScale) private var displayScale

    /// Creates a graphic from a palette, optionally using classified swatches.
    /// Omit `swatches` to choose gradient colors directly from the palette.
    public init(
        palette: Palette,
        swatches: SwatchMap? = nil,
        configuration: Configuration = .init()
    ) {
        self.palette = palette
        self.swatches = swatches
        self.configuration = configuration
    }

    public var body: some View {
        GeometryReader { geo in
            let scale = max(displayScale, 1)
            let size = CGSize(
                width: max(geo.size.width * scale, 1),
                height: max(geo.size.height * scale, 1)
            )
            if let cg = PaletteGraphicRenderer.makeCGImage(
                palette: palette, swatches: swatches,
                configuration: configuration, pixelSize: size
            ) {
                Image(uiImage: UIImage(cgImage: cg, scale: scale, orientation: .up))
                    .resizable()
                    .scaledToFill()
            } else {
                Color(PaletteGraphicRenderer.resolveAnchors(
                    palette: palette, swatches: swatches,
                    strategy: configuration.swatchStrategy
                ).center)
            }
        }
    }

    /// The actual gradient stop colors, ordered from lightest to darkest.
    ///
    /// Uses the same resolution as rendering, without creating an image.
    /// There may be fewer stops than ``Configuration/colorCount`` requests
    /// when no more eligible colors are available. Identical anchors remain
    /// as two stops, so use distinct RGB values to detect a single-color
    /// result or to decide whether a requested count is available:
    ///
    /// ```swift
    /// let distinctCount = Set(graphic.resolvedStopColors.map(\.rgb)).count
    /// ```
    public var resolvedStopColors: [PaletteColor] {
        PaletteGraphicRenderer.resolveStopColors(
            palette: palette, swatches: swatches, configuration: configuration
        )
    }

    /// Renders the graphic into an image without a view hierarchy.
    ///
    /// The image is rectangular. Clip it yourself for other shapes.
    ///
    /// - Parameters:
    ///   - size: The size of the image in points.
    ///   - scale: The number of pixels per point. The default of `2` gives
    ///     the same image on every device; pass the display scale to match
    ///     the screen.
    /// - Returns: The image, or `nil` when the size is not finite or exceeds
    ///   16,384 pixels on a side.
    public func makeImage(size: CGSize, scale: CGFloat = 2.0) -> UIImage? {
        let pixelSize = CGSize(
            width: max(size.width * scale, 1),
            height: max(size.height * scale, 1)
        )
        guard let cg = PaletteGraphicRenderer.makeCGImage(
            palette: palette, swatches: swatches,
            configuration: configuration, pixelSize: pixelSize
        ) else { return nil }
        return UIImage(cgImage: cg, scale: scale, orientation: .up)
    }
}

extension PaletteGraphic {
    /// The style of a ``PaletteGraphic`` or a ``PaletteGraphicView``.
    ///
    /// Every property has a default, so set only the ones you want to change.
    public struct Configuration: Sendable, Equatable, Hashable {
        /// The shape of the gradient. The default is `.linear`.
        public var direction: GradientDirection
        /// Start anchor for the linear gradient flow. Ignored when
        /// ``direction`` is `.radial`. Uses SwiftUI's standard
        /// `SwiftUI.UnitPoint` (origin top-leading, y down).
        public var linearStart: UnitPoint
        /// End anchor for the linear gradient flow. Ignored when
        /// ``direction`` is `.radial`.
        public var linearEnd: UnitPoint
        /// How many colors compose the gradient.
        ///
        /// First and last colors are anchored to the strategy's resolved
        /// center / edge. Middle colors are pulled from the source palette
        /// + any available `SwatchMap` roles via cumulative bisection so
        /// raising the count adds one color at a time.
        public var colorCount: ColorCount
        /// The swatch roles that anchor the gradient. The default is `.vibrant`.
        public var swatchStrategy: SwatchStrategy
        /// The amount of film grain over the gradient. The default is
        /// `.standard`.
        public var grain: GrainStyle

        /// Creates a configuration. Every parameter has a default.
        public init(
            direction: GradientDirection = .linear,
            linearStart: UnitPoint = .bottomLeading,
            linearEnd: UnitPoint = .topTrailing,
            colorCount: ColorCount = .two,
            swatchStrategy: SwatchStrategy = .vibrant,
            grain: GrainStyle = .standard
        ) {
            self.direction = direction
            self.linearStart = linearStart
            self.linearEnd = linearEnd
            self.colorCount = colorCount
            self.swatchStrategy = swatchStrategy
            self.grain = grain
        }
    }
}

/// How a ``PaletteGraphic`` flows its color stops across the bounds.
public enum GradientDirection: CaseIterable, Hashable, Sendable {
    /// Diagonal flow from `linearStart` to `linearEnd`. Default anchors
    /// run bottom-leading → top-trailing.
    case linear

    /// Concentric color rings radiating from an off-center anchor in the
    /// upper-right quadrant.
    case radial
}

/// Film-grain texture intensity for ``PaletteGraphic``.
public enum GrainStyle: CaseIterable, Hashable, Sendable {
    /// No grain.
    case none
    /// A light texture that is barely visible.
    case subtle
    /// The default amount of grain.
    case standard
    /// A coarse, clearly visible texture.
    case heavy

    /// Numeric weight applied to the grain ColorMatrix inside the renderer.
    public var intensity: Double {
        switch self {
        case .none:     return 0.0
        case .subtle:   return 0.3
        case .standard: return 0.55
        case .heavy:    return 0.85
        }
    }
}
#endif
