# Display P3, OKLab, and the Colors You Get Back

Understand which color space an image is read in, where its colors are
compared, and what the returned values mean.

## Overview

Three color spaces are involved in an extraction:

1. **The image is read in sRGB or Display P3.** An image tagged with a wide
   gamut, as iPhone photos are, is drawn into Display P3, so saturated colors
   are not clipped before they are measured. Everything else is drawn into
   sRGB.
2. **Colors are compared in OKLab.** Grouping similar colors needs a distance
   between two colors. In RGB, equal distances do not look equal: the same
   numeric step is obvious between some colors and invisible between others.
   OKLab is designed so that distance matches what people see, so the groups,
   and the mean color of each group, follow perception.
3. **Results are returned in sRGB.** Each ``PaletteColor`` holds 8-bit sRGB
   channels, and its SwiftUI, UIKit, and Core Graphics forms are tagged sRGB.

## Colors outside sRGB

A Display P3 image can hold colors that sRGB cannot show, such as the red of
a traffic light photographed on an iPhone. When the mean color of a group is
outside sRGB, PaletteKit lowers its chroma until it fits and keeps its
lightness and hue. Clipping each channel instead shifts the hue: a saturated
orange moves toward yellow.

The result is the closest color of the same hue and lightness that sRGB can
show. PaletteKit does not return Display P3 values.

## Why not return Display P3?

A palette is used for backgrounds, text, and gradients that have to look the
same next to other interface colors, on every display, and in formats such as
hex strings and CSS that mean sRGB. Returning P3 would make each of those a
decision for the caller. If your app needs wide-gamut output, this is the
place where PaletteKit does not help yet.

## OKLCH

``PaletteColor/oklch`` gives a color's lightness, chroma, and hue in OKLCH,
the polar form of OKLab. It is the space the swatch roles are defined in, and
it is convenient for adjusting a color: change ``OKLCH/lightness`` to make a
color lighter or darker without shifting its hue.

```swift
let color = palette.dominant ?? .black
let oklch = color.oklch
print(oklch.lightness, oklch.chroma, oklch.hue)
print(color.css(.oklch))   // "oklch(0.283 0.039 249.3)"
```

## Transparency

Pixels are stored premultiplied by alpha while an image is read. PaletteKit
divides the alpha back out before it measures a color, so a half-transparent
red counts as red, not as dark red.

## Grayscale, CMYK, and indexed images

Any image ImageIO or Core Graphics can draw is converted to sRGB or Display P3
in the same step that reduces it, so these images need no special handling.
