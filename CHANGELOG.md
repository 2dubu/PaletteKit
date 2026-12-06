# Changelog

All notable changes to PaletteKit are documented here.

## Unreleased

### Added
- `PaletteExtractor` methods and `ThumbnailMesh(fitting:)` accept a `UIImage`
  directly and apply its orientation, which `UIImage.cgImage` leaves out. An
  image backed by a `CIImage` is rendered at the size that is read, in Display
  P3 unless it is known to fit sRGB. A tint color or a symbol configuration is
  not applied.

### Changed
- `ImageMesh` is renamed `ThumbnailMesh`, and `ImageMeshPlaceholder` is
  renamed `ThumbnailMeshGraphic`. The new names say what the mesh is for, and
  the view draws a mesh wherever it is used, not only as a placeholder. The
  old names remain as deprecated aliases until PaletteKit 4.
- The README, the documentation, and the demo app lead with extraction and
  image placeholders, and present palette graphics as an optional step. The
  article on placeholders is now "Showing a Placeholder While an Image Loads"
  at `imageplaceholders`.
- `Examples/DeviceBench` no longer keeps the list of paired devices in its
  logs.

## 3.0.0

### Added
- `ImageMesh`, a mesh gradient fitted to an image by least squares that
  travels as 21 to 27 bytes, and `ImageMeshPlaceholder`, which shows it while
  the image loads. `ImageMesh.makeCGImage(width:height:)` renders it without
  SwiftUI.
- `PaletteExtractor.paletteAndSwatches(from:configuration:)` returns a palette
  and swatches from one read of the image.
- `Palette`, `SwatchMap`, and `PaletteExtractor.Configuration` are `Hashable`.
- `Examples/DeviceBench`, a command-line harness that measures extraction and
  image mesh fitting on a connected iPhone.

### Changed
- Palettes are clustered in OKLab by cutting where the squared error drops
  most, and each color is the mean of its pixels. Against 2.3.1, the color
  error to the source falls by about a quarter on the CQ100 and Kodak sets,
  neutral images stay neutral, and near-duplicate colors become rare.
- Images are read at a longest edge of 256 pixels by default, and every pixel
  is used, instead of every tenth pixel of up to a million.
- Encoded images are decoded at a fraction of their size, and a HEIC file that
  stores a large enough thumbnail, as iPhone photos do, is read from it. A
  default extraction of a 12 MP iPhone HEIC takes 2 ms instead of 26 ms on an
  iPhone 18 Pro, and 5 ms instead of 42 ms on an iPhone 12 mini.
- Translucent pixels contribute their own color instead of a darkened one,
  and the white filter sees that color.
- Swatch roles are chosen from a fixed set of 32 clusters and no longer change
  with the number of palette colors.
- Display P3 colors outside sRGB keep their hue and lightness and lose chroma,
  instead of clipping each channel.
- `ExtractionOptions` is now `PaletteExtractor.Configuration`, passed as
  `configuration:`. Its properties are named `maximumColorCount`,
  `ignoresWhite`, and `minimumSaturation`, and `maximumPixelSize`, an optional
  `Int`, replaces `downsample` and the `Downsample` type. The async views take
  `extractionConfiguration`.
- `maximumColorCount` accepts 1 through 256 in every method. A value outside
  that range, or a `maximumPixelSize` that is not positive, throws the new
  `PaletteError.invalidConfiguration` instead of being adjusted or reported as
  `decodingFailed`.
- `dominantColor(from:configuration:)` returns a non-optional `PaletteColor`.
- An image with no visible pixel throws `PaletteError.allPixelsFiltered`
  instead of returning black.
- Color components are spelled out. `RGB` has `red`, `green`, and `blue`,
  `HSL` has `hue`, `saturation`, and `lightness`, and `OKLCH` has `lightness`,
  `chroma`, and `hue`, in the initializers as well as the properties.
  `PaletteColor(r:g:b:population:proportion:)` is
  `PaletteColor(red:green:blue:population:proportion:)`.
- `SwatchStrategy`, `GradientDirection`, and `GrainStyle` no longer have
  `String` raw values or conform to `Identifiable`, and
  `GradientDirection.subtitle` is removed. Label the cases in your own code,
  where the text can be localized.
- `Swatch.titleTextColor` and `bodyTextColor`, which always held the same
  color, are one property, `textColor`, and `SwatchMap.textColor(for:fallback:)`
  replaces the two lookups.
- `AsyncPaletteGraphicPhase.success` and `AsyncPaletteGraphicView.onSuccess`
  pass a `SwatchMap` that is no longer optional.
- `PaletteCache.clear()` is `removeAll()`, and
  `PaletteGraphicView.snapshotImage(scale:)` is `makeImage(scale:)`.

### Fixed
- EXIF orientations 6 and 8 no longer rotate the wrong way when an image is
  decoded at full size.
- Downsampling applies to CMYK, indexed, and extended-range `CGImage` sources.
- Sampling no longer lines up with image columns, which made a striped image
  report a single color.
- `PaletteMeshGraphic` renders the same mesh for the same palette on every
  launch.
- `AsyncPaletteGraphic` cross-fades from its placeholder instead of dropping
  it and fading the graphic in over the background, and shows a cached result
  in its first frame.
- `AsyncPaletteGraphicView` leaves subviews added by the caller in place and
  removes its placeholder once the graphic is shown.
- `PaletteGraphic` without grain skips its Core Image pass, and render sizes
  that are not finite or exceed 16,384 pixels return `nil` instead of trapping.
- The DocC articles are part of the `PaletteKit` target, so they are built
  with the documentation. They are rewritten for 3.0.0, with new guides for
  `ImageMesh` and for migrating from version 2.

### Removed
- `ExtractionOptions.quality`, `colorSpace`, `autoOrient`, `quantizer`, and
  `collectTimings`, with `Quality`, `ColorSpace`, `QuantizerSelection`,
  `Downsample.automatic`, and `FallbackStrategy.averageOnly`.
- `Palette.colorSpaceUsed`, `Palette.timings`, and `ExtractionTimings`.
- The `Quantizer` protocol and `MmcqQuantizer`.
- The Metal quantizer: `QuantizerSelection.metal`, `MetalMmcqQuantizer`, and
  `PaletteError.metalUnavailable`. Measured on an iPhone 18 Pro and an iPhone
  12 mini, it was slower than the CPU for the pixel counts the default options
  produce, and its results were identical.
- Pipeline types that were public without being part of the intended API:
  `PixelLoader`, `PixelBuffer`, `PixelSampler`, `SampledPixels`,
  `PaletteBuilder`, `PixelTriplet`, `QuantizedColor`, `BatchConversion`, and
  `OKLCHConversion`. Read `PaletteColor.oklch` for OKLCH coordinates.
- `PaletteError.cancelled` and `.unsupportedSource`, which were never thrown.
- `PaletteCache.entry(forKey:)` and `set(palette:swatches:forKey:)`. The async
  views never read entries stored through them.
- The experimental image-positioned mesh (`@_spi(SpatialPrototype)`), its demo
  screen, and the comparison harness. `ImageMesh` replaces it.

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
