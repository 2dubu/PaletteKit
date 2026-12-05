# Changelog

All notable changes to PaletteKit are documented here.

## Unreleased

### Added
- Palette-only initialization for `PaletteGraphic` and `PaletteGraphicView`
  without an explicit `swatches: nil` argument.
- A default no-op `Quantizer.prepare()` for custom quantizers that need no setup.

### Fixed
- Correct Display P3-to-OKLCH conversion to use the P3-to-sRGB matrix direction
  while preserving out-of-gamut intermediate values. Clarify that OKLCH
  quantization returns sRGB colors.
- Prevent swatch roles from reusing the same RGB color when palette entries
  have different population metadata. `PaletteColor` equality and hashing
  continue to include population and proportion.
- Honor `AsyncPaletteGraphicView.configuration.swatchStrategy`; the top-level
  `swatchStrategy` property now accesses the same setting, so the latest
  assignment through either property applies.
- Correct custom transition documentation: timing comes from the animation;
  the separate optional duration remains compatibility metadata.
- Async palette cache keys preserve typed caller keys and stable image source identity.
- Explicit reloads bypass cached palettes and replace them with newly extracted results.
- Respect row padding when sampling and averaging public pixel buffers; reject
  malformed layouts before reading bytes. The nonthrowing average API returns
  an empty palette for invalid layouts.
- Reject nonpositive downsample limits with an error instead of attempting an
  invalid conversion or silently replacing the limit.
- Cancelled async palette requests no longer report late failures and can be restarted.
- UIKit async graphics show their placeholder while loading, after failure, or after
  clearing the source, and preserve source changes made by completion callbacks.
- Merge palette entries that resolve to the same RGB value, so each color
  appears once with its combined population.
- Return an image's own colors from OKLCH extraction when it has no more
  distinct sampled colors than `colorCount`, converting Display P3 sources to
  sRGB; they were previously rounded through quantized OKLCH coordinates, which
  could also collapse close shades. Custom quantizers are unaffected.
- Convert the average fallback of a Display P3 source to sRGB in OKLCH
  extraction, matching quantized colors. Direct modes keep the raw average.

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
