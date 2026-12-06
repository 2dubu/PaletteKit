# Choosing an Extraction Result

Decide between a dominant color, a palette, and swatches.

## Overview

``PaletteExtractor`` answers three questions about an image. They share one
analysis, so the choice is about what your interface needs, not about cost.

| You need | Call | Returns |
| --- | --- | --- |
| One color that stands for the image | ``PaletteExtractor/dominantColor(from:configuration:)-(ImageSource,_)`` | ``PaletteColor`` |
| The image's colors, most common first | ``PaletteExtractor/palette(from:configuration:)-(ImageSource,_)`` | ``Palette`` |
| A color for a role, such as an accent or a dark background | ``PaletteExtractor/swatches(from:configuration:)-(ImageSource,_)`` | ``SwatchMap`` |
| A palette and swatches together | ``PaletteExtractor/paletteAndSwatches(from:configuration:)-(ImageSource,_)`` | Both, from one read of the image |

## The dominant color

Use the dominant color for a single background, a tint, or a placeholder
behind an image.

```swift
let color = try await PaletteExtractor().dominantColor(from: .data(imageData))
```

It is the largest group of similar colors in the image, which is not always the
color a person would call the subject. A portrait against a wall returns the
wall. When you want the color that stands out, read the vibrant swatch
instead.

The result depends on ``PaletteExtractor/Configuration/maximumColorCount``,
because a larger count divides broad areas into more groups before the largest
is picked. Keep the count the same wherever you compare dominant colors.

## A palette

Use a palette when you show several colors, or when you need to know how much
of the image a color covers.

```swift
var configuration = PaletteExtractor.Configuration()
configuration.maximumColorCount = 8

let palette = try await PaletteExtractor().palette(from: .data(imageData), configuration: configuration)

for color in palette {
    print(color.hex, color.population, color.proportion)
}
```

Colors are ordered by ``PaletteColor/population``. An image with fewer distinct
colors than you asked for returns exactly its colors: a flat image of two
colors returns those two.

## Swatches

Use swatches when the color has a job. Each role is defined by lightness and
colorfulness in OKLCH:

| Role | Lightness | Colorfulness |
| --- | --- | --- |
| ``SwatchRole/vibrant`` | Medium | Colorful |
| ``SwatchRole/muted`` | Medium | Subdued |
| ``SwatchRole/darkVibrant`` | Dark | Colorful |
| ``SwatchRole/darkMuted`` | Dark | Subdued |
| ``SwatchRole/lightVibrant`` | Light | Colorful |
| ``SwatchRole/lightMuted`` | Light | Subdued |

```swift
let swatches = try await PaletteExtractor().swatches(from: .data(imageData))

let background = swatches.color(for: .darkMuted, fallback: .black)
let text = swatches.textColor(for: .darkMuted, fallback: .white)
```

A role is `nil` when no color in the image fits it, and a color fills at most
one role. Always provide a fallback.

Swatches are chosen from a fixed set of 32 groups of colors, so they do not
change with ``PaletteExtractor/Configuration/maximumColorCount``.

## Both at once

``PaletteExtractor/paletteAndSwatches(from:configuration:)-(ImageSource,_)`` returns the same
values as the two separate calls and reads the image once:

```swift
let (palette, swatches) = try await PaletteExtractor().paletteAndSwatches(from: .url(fileURL))
```

To classify a palette you built or edited yourself, use ``SwatchClassifier``.
