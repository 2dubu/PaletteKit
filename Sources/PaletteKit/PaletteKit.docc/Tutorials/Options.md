# Configuring an Extraction

Choose how many colors to return, which pixels to leave out, and how large an
image to read.

## Overview

Every ``PaletteExtractor`` method takes a ``PaletteExtractor/Configuration``.
The defaults suit photographs, so create one and change only what you need:

```swift
var configuration = PaletteExtractor.Configuration()
configuration.maximumColorCount = 6
configuration.minimumSaturation = 0.15

let palette = try await PaletteExtractor().palette(from: source, configuration: configuration)
```

| Property | Default | Meaning |
| --- | --- | --- |
| ``PaletteExtractor/Configuration/maximumColorCount`` | `10` | The most colors a palette holds, from 1 through 256 |
| ``PaletteExtractor/Configuration/ignoresWhite`` | `true` | Whether near-white pixels are left out |
| ``PaletteExtractor/Configuration/whiteThreshold`` | `250` | A pixel is white when all three channels exceed this |
| ``PaletteExtractor/Configuration/alphaThreshold`` | `125` | The lowest alpha a pixel needs to count |
| ``PaletteExtractor/Configuration/minimumSaturation`` | `0` | The lowest HSV saturation a pixel needs to count, from 0 through 1 |
| ``PaletteExtractor/Configuration/fallbackStrategy`` | `.relax` | What happens when the filters leave no pixels |
| ``PaletteExtractor/Configuration/maximumPixelSize`` | `256` | The longest edge the image is read at, or `nil` for full resolution |

## Choose the number of colors

``PaletteExtractor/Configuration/maximumColorCount`` is an upper bound. An
image with fewer distinct colors returns fewer, and when it has no more
distinct colors than the count, the palette is exactly those colors.

A larger count splits broad areas into more colors. It does not find rare
colors first; for a color that stands out, read a swatch. Swatches ignore the
count.

A value outside 1 through 256 throws ``PaletteError/invalidConfiguration(reason:)``.

## Leave pixels out

Three filters decide which pixels count:

- **White.** Backgrounds of product photos and scans are often white and
  would otherwise dominate. With
  ``PaletteExtractor/Configuration/ignoresWhite`` on, a pixel whose red, green,
  and blue all exceed ``PaletteExtractor/Configuration/whiteThreshold`` is
  left out.
- **Transparency.** A pixel whose alpha is below
  ``PaletteExtractor/Configuration/alphaThreshold`` is left out, and a fully
  transparent pixel never counts. A translucent pixel that passes contributes
  its own color, not that color darkened toward black.
- **Saturation.** Raise ``PaletteExtractor/Configuration/minimumSaturation``
  to leave out grays and near-grays.

```swift
// Keep white, for an image where white is a color you care about.
configuration.ignoresWhite = false

// Only clearly colored pixels.
configuration.minimumSaturation = 0.3
```

## Decide what happens when nothing is left

A white logo on a white background, or a gray photo with a saturation floor,
can lose every pixel to the filters.
``PaletteExtractor/Configuration/fallbackStrategy`` decides what happens then:

- ``FallbackStrategy/relax`` tries again without the white filter, and then
  without any filter. An extraction throws only when the image has no visible
  pixel at all.
- ``FallbackStrategy/fail`` throws ``PaletteError/allPixelsFiltered``, which
  lets you tell "no matching pixels" apart from a result.

## Choose the size the image is read at

PaletteKit reduces an image so that its longest edge is
``PaletteExtractor/Configuration/maximumPixelSize`` pixels before it reads the
colors. At the default of 256, a palette differs from the full-resolution one
by about a third of the smallest difference people can see, and the extraction
takes a fraction of the time, because most of the time goes to decoding.

```swift
// More detail, for images with small but important areas of color.
configuration.maximumPixelSize = 512

// Every pixel of the original.
configuration.maximumPixelSize = nil
```

Values below 64 are raised to 64, an image is never enlarged, and a value that
is not positive throws ``PaletteError/invalidConfiguration(reason:)``.

A HEIC file that stores a thumbnail at least as large as the requested size,
as iPhone photos do, is read from that thumbnail. This is many times faster
than decoding the photo and gives a nearly identical image. Pass a larger size
or `nil` to read the photo itself.

## Use the same configuration for the async views

``AsyncPaletteGraphic`` and ``AsyncPaletteGraphicView`` take the same value as
`extractionConfiguration`, and include it in their cache key:

```swift
AsyncPaletteGraphic(image: .url(url), extractionConfiguration: configuration)
```
