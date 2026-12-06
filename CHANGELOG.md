# Changelog

All notable changes to PaletteKit are documented here.

## Unreleased

### Removed
- The Metal quantizer: `QuantizerSelection.metal`, `MetalMmcqQuantizer`, and
  `PaletteError.metalUnavailable`. Measured on an iPhone 18 Pro and an iPhone
  12 mini, it was slower than the CPU for the pixel counts the default options
  produce, and its results were identical. Use `.auto` or `.cpu`.
- The experimental image-positioned mesh (`@_spi(SpatialPrototype)`), its demo
  screen, and the comparison harness. A fitted replacement follows.

## 2.3.1

### Fixed
- `AnimatedPaletteGraphicView` no longer crashes when Low Power Mode changes,
  and stops rendering while frozen, hidden, or outside a window.

## 2.3.0

### Added
- Palette-only `PaletteGraphic` and `PaletteGraphicView` initializers, and a
  default no-op `Quantizer.prepare()`.

### Fixed
- Correct Display P3-to-OKLCH conversion; OKLCH results, including the average
  fallback, are consistently sRGB.
- Return exact colors for images with no more distinct colors than `colorCount`,
  and merge palette entries that share an RGB value.
- Respect row padding in pixel buffers; reject malformed layouts and nonpositive
  downsample limits.
- Cancelled async palette requests no longer report late failures and can
  restart; failed requests can be retried with the same source.
- UIKit async graphics show their placeholder while loading, after failure, or
  after clearing the source, and honor `configuration.swatchStrategy`.
- Async palette cache keys preserve typed caller keys and source identity;
  `reload()` replaces the cached result.
- Swatch roles no longer reuse the same RGB color.

## 2.2.0

### Added
- `PaletteGraphic.resolvedStopColors` for inspecting resolved gradient colors.
- Experimental image-positioned 3×3/4×4 meshes, with demo comparison and sharing.

### Changed
- Improve color conversion and quantization performance; reuse preprocessing for
  async palette graphics.

### Fixed
- Graphic Lab disables unsupported color counts and handles single-color results.

## 2.1.1

### Fixed
- Prevented MMCQ crashes when distinct 8-bit colors collapse into a single
  5-bit histogram cell, leaving no valid median-cut boundary (#15, #17).
- Unsplittable boxes no longer block queue progress, and median cut can fall
  back to another occupied axis while preserving positive-population boxes.

## 2.1.0

### Added
- `PaletteKitInsights` (iOS 26+ / macOS 26+ / visionOS 26+, separate optional product): `PaletteInsightsGenerator` produces a `PaletteInsights` (`name` + `summary`) from a `Palette` via on-device FoundationModels, with optional caller `guidance` and locale-aware output.
- `PaletteInsightsError` for availability, unsupported-language, and generation failures.

## 2.0.0

### Added
- `AnimatedPaletteGraphic` (SwiftUI) and `AnimatedPaletteGraphicView` (UIKit)
  — an animated "living gradient" that renders a `Palette` as a multi-point,
  LAB-blended flow with organic, non-periodic (spring-driven) motion.
  - `Configuration`: `colorCount` (`.two`…`.five`), `speed`
    (`FlowSpeed`: `.slow` / `.regular` / `.fast`), `isAnimated`.
  - Honors Reduce Motion and Low Power Mode (holds a static frame) and
    pauses while off-screen.
  - SwiftUI and UIKit share one inline-source Metal renderer (no `.metallib`
    resource bundle); the SwiftUI view wraps the UIKit view.

### Changed
- `ColorCount` moved to its own file so it is shared by `PaletteGraphic` and
  `AnimatedPaletteGraphic`. No API change.

## 1.7.0

### Added
- Convenience lookups on `SwatchMap` for the common `<role>?.color /
  textColor ?? fallback` pattern.
  - `color(for:fallback:)`
  - `titleTextColor(for:fallback:)`
  - `bodyTextColor(for:fallback:)`
- The same convenience on `Optional<SwatchMap>` so callers holding a
  `SwatchMap?` (e.g. `PaletteGraphic.swatches`) can skip an extra
  unwrap.

## 1.6.0

### Added
- `PaletteMeshGraphic` — SwiftUI multi-color mesh gradient primitive on
  top of iOS 18+ `MeshGradient`. Sibling to `PaletteGraphic`.
  - `gridSize`: `.compact` (2×2), `.standard` (3×3, default), `.rich` (4×4)
  - `makeImage(size:scale:)`: ImageRenderer-based UIImage export
  - Color slots are allocated proportional to each palette color's
    `population`, so the mesh inherits the source photo's color dominance.
    `PaletteMeshGraphic` deliberately does **not** consume `SwatchMap` —
    callers only need a `Palette`.
