# ``PaletteKit``

Extract color palettes from images, and show a gradient placeholder of a few
dozen bytes while an image loads.

## Overview

PaletteKit reads an image and tells you which colors it is made of.
``PaletteExtractor`` returns the most common color, a palette ordered by how
much of the image each color covers, or a color for each of six roles such as
vibrant and dark muted. The colors are grouped in OKLab, a color space in which
equal distances look about equally different, so a palette holds the colors a
person would name rather than the ones that happen to be far apart in RGB.

```swift
import PaletteKit

let extractor = PaletteExtractor()
let (palette, swatches) = try await extractor.paletteAndSwatches(from: .url(fileURL))

for color in palette {
    print(color.hex, color.proportion)
}
let accent = swatches.color(for: .vibrant, fallback: palette.dominant ?? .black)
```

``ThumbnailMesh`` fits a small mesh gradient to an image. It travels as 21 to 27
bytes and ``ThumbnailMeshGraphic`` draws it while the image loads:

```swift
let mesh = try await ThumbnailMesh(fitting: .url(fileURL))
let bytes = mesh.data   // 27 bytes
```

Extraction stands on its own. When you also want a decorative graphic in an
image's colors, PaletteKit can draw one from a palette: a gradient with film
grain (``PaletteGraphic``), a mesh gradient (``PaletteMeshGraphic``), or a
slowly moving gradient (``AnimatedPaletteGraphic``).

Extraction, ``ThumbnailMesh``, and ``ThumbnailMeshGraphic`` run on iOS 17 and
macOS 14 and later. The palette graphic views need UIKit.

## Topics

### Essentials

- <doc:GettingStarted>
- <doc:ChoosingAnExtractionResult>
- <doc:MigratingToPaletteKit3>

### Extracting colors

- <doc:ImageColorExtraction>
- <doc:Options>
- ``PaletteExtractor``
- ``ImageSource``
- ``FallbackStrategy``
- ``PaletteError``

### Colors and palettes

- ``Palette``
- ``PaletteColor``
- ``RGB``
- ``HSL``
- ``OKLCH``

### Swatches

- ``SwatchMap``
- ``Swatch``
- ``SwatchRole``
- ``SwatchClassifier``

### Image placeholders

- <doc:ImagePlaceholders>
- ``ThumbnailMesh``
- ``ThumbnailMeshGraphic``

### Optional palette graphics

- <doc:Card>
- ``PaletteGraphic``
- ``PaletteGraphicView``
- ``PaletteMeshGraphic``
- ``AnimatedPaletteGraphic``
- ``AnimatedPaletteGraphicView``
- ``ColorCount``
- ``SwatchStrategy``
- ``GradientDirection``
- ``GrainStyle``
- ``FlowSpeed``

### Loading graphics from an image

- <doc:AsyncLoading>
- ``AsyncPaletteGraphic``
- ``AsyncPaletteGraphicView``
- ``AsyncPaletteGraphicPhase``
- ``AsyncPaletteGraphicTransition``
- ``PaletteCache``

### How it works

- <doc:AlgorithmDeepDive>
- <doc:ColorSpaces>
- <doc:PerformanceTuning>
- <doc:FAQ>

### Version

- ``paletteKitVersion``
