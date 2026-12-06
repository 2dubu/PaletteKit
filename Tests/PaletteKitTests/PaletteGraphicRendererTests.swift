#if canImport(UIKit)
import Testing
import CoreGraphics
@testable import PaletteKit

@Suite("PaletteGraphicRenderer")
struct PaletteGraphicRendererTests {
    private let palette = Palette(
        colors: [
            PaletteColor(red: 200, green: 80, blue: 40),
            PaletteColor(red: 150, green: 110, blue: 90),
            PaletteColor(red: 70, green: 50, blue: 35),
            PaletteColor(red: 30, green: 20, blue: 10)
        ]
    )

    @Test("resolveStopColors with count=2 returns [first, last] anchors")
    func twoStopAnchors() {
        let (center, edge) = PaletteGraphicRenderer.resolveAnchors(
            palette: palette, swatches: nil, strategy: .vibrant
        )
        let stops = PaletteGraphicRenderer.resolveStopColors(
            palette: palette, swatches: nil, center: center, edge: edge, count: 2
        )
        #expect(stops.count == 2)
        #expect(stops.first?.luminance ?? 0 >= stops.last?.luminance ?? 1)
    }

    @Test("resolveStopColors monotonic luminance for any count")
    func monotonicLuminance() {
        let (center, edge) = PaletteGraphicRenderer.resolveAnchors(
            palette: palette, swatches: nil, strategy: .vibrant
        )
        for count in 2...5 {
            let stops = PaletteGraphicRenderer.resolveStopColors(
                palette: palette, swatches: nil, center: center, edge: edge, count: count
            )
            for i in 1..<stops.count {
                #expect(stops[i].luminance <= stops[i - 1].luminance,
                        "non-monotonic at count=\(count), i=\(i)")
            }
        }
    }

    @Test("cumulative bisection: count N stops are subset of count N+1 stops (anchors invariant)")
    func cumulativeProperty() {
        let (center, edge) = PaletteGraphicRenderer.resolveAnchors(
            palette: palette, swatches: nil, strategy: .vibrant
        )
        for count in 2...4 {
            let small = PaletteGraphicRenderer.resolveStopColors(
                palette: palette, swatches: nil, center: center, edge: edge, count: count
            )
            let big = PaletteGraphicRenderer.resolveStopColors(
                palette: palette, swatches: nil, center: center, edge: edge, count: count + 1
            )
            #expect(small.first?.hex == big.first?.hex)
            #expect(small.last?.hex == big.last?.hex)
        }
    }

    @Test("makeCGImage returns non-nil for a valid palette + small size")
    func makeCGImageHappyPath() {
        let configuration = PaletteGraphic.Configuration()
        let cg = PaletteGraphicRenderer.makeCGImage(
            palette: palette,
            swatches: nil,
            configuration: configuration,
            pixelSize: CGSize(width: 64, height: 64)
        )
        #expect(cg != nil)
    }

    @Test("a graphic without grain is the plain gradient")
    func noGrainIsPlainGradient() throws {
        let flat = Palette(colors: [PaletteColor(red: 200, green: 80, blue: 40)])
        let image = try #require(PaletteGraphicRenderer.makeCGImage(
            palette: flat, swatches: nil,
            configuration: .init(grain: .none), pixelSize: CGSize(width: 24, height: 16)
        ))
        let raster = try ImageRasterizer().rasterize(.cgImage(image), maxEdge: nil, gamut: .sRGB)

        #expect(raster.dimensions == "24x16")
        for y in 0..<raster.height {
            for x in 0..<raster.width {
                #expect(raster.rgb(x: x, y: y) == RGB(red: 200, green: 80, blue: 40))
            }
        }
    }

    @Test("unusable sizes return nil instead of trapping", arguments: [
        CGSize(width: CGFloat.infinity, height: 10),
        CGSize(width: 10, height: CGFloat.nan),
        CGSize(width: 0, height: 10),
        CGSize(width: -4, height: 10),
        CGSize(width: 1e12, height: 10),
    ])
    func unusableSizes(size: CGSize) {
        #expect(PaletteGraphicRenderer.makeCGImage(
            palette: palette, swatches: nil, configuration: .init(), pixelSize: size
        ) == nil)
    }

    @Test("makeCGImage returns the same CGImage instance on cache hit")
    func cacheReturnsIdentity() {
        let configuration = PaletteGraphic.Configuration()
        let size = CGSize(width: 64, height: 64)
        let first = PaletteGraphicRenderer.makeCGImage(
            palette: palette, swatches: nil,
            configuration: configuration, pixelSize: size
        )
        let second = PaletteGraphicRenderer.makeCGImage(
            palette: palette, swatches: nil,
            configuration: configuration, pixelSize: size
        )
        #expect(first === second, "expected NSCache to return same CGImage")
    }

    // MARK: - resolveAnchors strategy fallback (ported from GraphicPaletteTests)

    private var fullSwatches: SwatchMap {
        let swatch = { (c: PaletteColor, role: SwatchRole) in
            Swatch(color: c, role: role, titleTextColor: .white, bodyTextColor: .white)
        }
        return SwatchMap(
            vibrant:      swatch(PaletteColor(red: 200, green: 80, blue: 40), .vibrant),
            muted:        swatch(PaletteColor(red: 150, green: 110, blue: 90), .muted),
            darkVibrant:  swatch(PaletteColor(red: 90, green: 30, blue: 10), .darkVibrant),
            darkMuted:    swatch(PaletteColor(red: 70, green: 50, blue: 35), .darkMuted),
            lightVibrant: swatch(PaletteColor(red: 240, green: 150, blue: 110), .lightVibrant),
            lightMuted:   swatch(PaletteColor(red: 230, green: 200, blue: 180), .lightMuted)
        )
    }

    @Test("resolveAnchors .vibrant uses vibrant + darkVibrant")
    func vibrantStrategy() {
        let (center, edge) = PaletteGraphicRenderer.resolveAnchors(
            palette: palette, swatches: fullSwatches, strategy: .vibrant
        )
        #expect(center.hex == "#c85028")
        #expect(edge.hex == "#5a1e0a")
    }

    @Test("resolveAnchors .contrast uses lightVibrant + darkMuted")
    func contrastStrategy() {
        let (center, edge) = PaletteGraphicRenderer.resolveAnchors(
            palette: palette, swatches: fullSwatches, strategy: .contrast
        )
        #expect(center.hex == "#f0966e")
        #expect(edge.hex == "#463223")
    }

    @Test("resolveAnchors .muted uses muted + darkMuted")
    func mutedStrategy() {
        let (center, edge) = PaletteGraphicRenderer.resolveAnchors(
            palette: palette, swatches: fullSwatches, strategy: .muted
        )
        #expect(center.hex == "#966e5a")
        #expect(edge.hex == "#463223")
    }

    @Test("resolveAnchors .vibrant falls back to dominant when vibrant swatch is nil")
    func vibrantFallback() {
        let (center, edge) = PaletteGraphicRenderer.resolveAnchors(
            palette: palette, swatches: SwatchMap(), strategy: .vibrant
        )
        #expect(center.hex == palette.dominant?.hex)
        #expect(edge.hex == palette.colors.min(by: { $0.luminance < $1.luminance })?.hex)
    }

    @Test("resolveAnchors with nil swatches resolves to palette extremes")
    func nilSwatches() {
        let (center, edge) = PaletteGraphicRenderer.resolveAnchors(
            palette: palette, swatches: nil, strategy: .vibrant
        )
        #expect(center.hex == palette.dominant?.hex)
        #expect(edge.hex == palette.colors.min(by: { $0.luminance < $1.luminance })?.hex)
    }

    @Test("SwatchStrategy.allCases enumerates the three strategies")
    func allCasesCount() {
        #expect(SwatchStrategy.allCases.count == 3)
    }
}
#endif
