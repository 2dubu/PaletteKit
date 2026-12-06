# Migrating to PaletteKit 3

Update code written for PaletteKit 2 and know which results change.

## Overview

Version 3 replaces the way colors are grouped, reads images faster, and adds
``ThumbnailMesh``. It also renames the extraction settings and removes options
that no longer have a job. Most projects need the renames in the first table
and nothing else.

## What changes without touching your code

- **Palettes are different, and closer to the image.** Colors are grouped in
  OKLab by the cut that lowers the error most, and each color is the mean of
  its pixels. Two nearly identical colors in one palette become rare, and
  neutral images stay neutral. If you stored palettes from version 2, extract
  them again rather than comparing old and new.
- **Extraction is faster.** A default extraction of a 12-megapixel iPhone
  photo takes 2 to 5 milliseconds instead of 26 to 42.
- **Swatches no longer depend on the color count.** They are chosen from a
  fixed set of 32 groups.
- **Translucent pixels keep their color** instead of contributing a darkened
  one.
- **Display P3 colors outside sRGB keep their hue** and lose chroma, instead
  of having each channel clipped.
- **A mesh graphic looks the same on every launch.** ``PaletteMeshGraphic``
  used to arrange a palette differently each time the app started.

## Renames

| Version 2 | Version 3 |
| --- | --- |
| `ExtractionOptions` | ``PaletteExtractor/Configuration`` |
| `options:` | `configuration:` |
| `extractionOptions:` on the async views | `extractionConfiguration:` |
| `colorCount` | ``PaletteExtractor/Configuration/maximumColorCount`` |
| `ignoreWhite` | ``PaletteExtractor/Configuration/ignoresWhite`` |
| `minSaturation` | ``PaletteExtractor/Configuration/minimumSaturation`` |
| `downsample: .maxEdge(n)` | `maximumPixelSize: n` |
| `downsample: .disabled` | `maximumPixelSize: nil` |
| `RGB.r`, `g`, `b` | ``RGB/red``, ``RGB/green``, ``RGB/blue`` |
| `HSL.h`, `s`, `l` | ``HSL/hue``, ``HSL/saturation``, ``HSL/lightness`` |
| `OKLCH.l`, `c`, `h` | ``OKLCH/lightness``, ``OKLCH/chroma``, ``OKLCH/hue`` |
| `PaletteColor(r:g:b:)` | ``PaletteColor/init(red:green:blue:population:proportion:)`` |
| `Swatch.titleTextColor`, `bodyTextColor` | ``Swatch/textColor`` |
| `SwatchMap.titleTextColor(for:fallback:)`, `bodyTextColor(for:fallback:)` | ``SwatchMap/textColor(for:fallback:)`` |
| `PaletteGraphicView.snapshotImage(scale:)` | ``PaletteGraphicView/makeImage(scale:)`` |
| `PaletteCache.clear()` | ``PaletteCache/removeAll()`` |
| `PaletteError.invalidOptions` | ``PaletteError/invalidConfiguration(reason:)`` |

```swift
// Version 2
let palette = try await extractor.palette(
    from: source,
    options: ExtractionOptions(colorCount: 8, downsample: .disabled)
)

// Version 3
let palette = try await extractor.palette(
    from: source,
    configuration: .init(maximumColorCount: 8, maximumPixelSize: nil)
)
```

## Signatures that changed

- ``PaletteExtractor/dominantColor(from:configuration:)-(ImageSource,_)`` returns a
  ``PaletteColor`` that is not optional. Remove the unwrapping. An image with
  no visible pixel throws ``PaletteError/allPixelsFiltered`` instead of
  returning black.
- ``AsyncPaletteGraphicPhase/success(palette:swatches:fromCache:)`` and
  ``AsyncPaletteGraphicView/onSuccess`` pass a ``SwatchMap`` that is not
  optional.
- ``PaletteExtractor/Configuration/maximumColorCount`` accepts 1 through 256
  in every method. A value outside that range throws
  ``PaletteError/invalidConfiguration(reason:)``; version 2 adjusted some
  values silently.
- ``SwatchStrategy``, ``GradientDirection``, and ``GrainStyle`` have no raw
  values and are not `Identifiable`, and `GradientDirection.subtitle` is
  gone. Label the cases yourself, and write `ForEach(GrainStyle.allCases, id: \.self)`.

## Removed options

| Removed | Instead |
| --- | --- |
| `quality` and `Quality` | Every pixel of the reduced image is read. To trade detail for time, change ``PaletteExtractor/Configuration/maximumPixelSize``. |
| `Downsample.automatic(maxPixels:)` | ``PaletteExtractor/Configuration/maximumPixelSize``, the longest edge in pixels |
| `colorSpace` and `ColorSpace` | Colors are always grouped in OKLab and returned in sRGB. |
| `Palette.colorSpaceUsed` | Nothing. Results are sRGB. |
| `autoOrient` | Orientation is always applied. It does not affect colors. |
| `quantizer`, `QuantizerSelection`, `Quantizer`, `MmcqQuantizer`, `MetalMmcqQuantizer` | Nothing. There is one method. |
| `collectTimings`, `Palette.timings`, `ExtractionTimings` | Signposts, or a clock around the call. See <doc:PerformanceTuning>. |
| `FallbackStrategy.averageOnly` | ``FallbackStrategy/relax`` |
| `PaletteError.cancelled`, `.unsupportedSource`, `.metalUnavailable` | They were never thrown, or belonged to the Metal quantizer. Cancellation throws `CancellationError`. |
| `OKLCHConversion` | ``PaletteColor/oklch`` |
| `PaletteCache.entry(forKey:)`, `set(palette:swatches:forKey:)` | Nothing. The async views never read entries stored through them. |
| `PixelLoader`, `PixelBuffer`, `PixelSampler`, `SampledPixels`, `PaletteBuilder`, `PixelTriplet`, `QuantizedColor`, `BatchConversion` | Nothing. These were parts of the old pipeline. |

## Read a palette and swatches together

Version 2 code that needed both often extracted a palette of 16 colors and
classified it. That still compiles, but
``PaletteExtractor/paletteAndSwatches(from:configuration:)-(ImageSource,_)`` gives better
swatches, because it chooses them from 32 groups whatever the palette size:

```swift
// Version 2
let palette = try await extractor.palette(from: source, options: .init(colorCount: 16))
let swatches = SwatchClassifier().classify(palette: palette)

// Version 3
let (palette, swatches) = try await extractor.paletteAndSwatches(from: source)
```

## The default size

Version 2 read up to about a million pixels and looked at every tenth one.
Version 3 reads an image whose longest edge is 256 pixels and looks at every
pixel. That is faster and loses nothing you can see: against the palette of
the full image, the difference is about a third of the smallest step people
notice. To read more of the image, raise
``PaletteExtractor/Configuration/maximumPixelSize``.
