# Generating Palette Graphics

Draw a gradient with film grain, a mesh gradient, or a moving gradient from a
palette.

## Overview

Palette graphics are an optional step after extraction. You extract a
``Palette`` first, and then hand it to a graphic view when you want a
decorative rectangle in the image's colors.

``PaletteGraphic`` in SwiftUI and ``PaletteGraphicView`` in UIKit take a
``Palette`` and, optionally, a ``SwatchMap``. Both views use the same
renderer, so they produce the same pixels.

These graphics arrange a palette's colors by rule, so they share an image's
colors but not its layout. For a picture that follows the image itself, see
<doc:ImagePlaceholders>.

## SwiftUI

```swift
import PaletteKit
import SwiftUI

struct PaletteCard: View {
    let palette: Palette
    let swatches: SwatchMap?

    var body: some View {
        PaletteGraphic(palette: palette, swatches: swatches, configuration: .init(
            direction: .linear,
            linearStart: .bottomLeading,
            linearEnd: .topTrailing,
            colorCount: .three,
            swatchStrategy: .vibrant,
            grain: .standard
        ))
        .frame(width: 320, height: 320)
        .clipShape(RoundedRectangle(cornerRadius: 24))
    }
}
```

For a static `UIImage` (sharing, caching), call ``PaletteGraphic/makeImage(size:scale:)``:

```swift
let image: UIImage? = PaletteGraphic(palette: palette, swatches: swatches)
    .makeImage(size: CGSize(width: 1080, height: 1080))
```

## UIKit

```swift
import PaletteKit
import UIKit

let view = PaletteGraphicView(
    palette: palette,
    swatches: swatches,
    configuration: .init(direction: .linear, colorCount: .three)
)
view.translatesAutoresizingMaskIntoConstraints = false
container.addSubview(view)
NSLayoutConstraint.activate([
    view.widthAnchor.constraint(equalToConstant: 320),
    view.heightAnchor.constraint(equalToConstant: 320),
    view.centerXAnchor.constraint(equalTo: container.centerXAnchor),
    view.centerYAnchor.constraint(equalTo: container.centerYAnchor)
])

// Changes take effect on the next layout pass.
view.configuration.colorCount = .four
view.palette = newPalette
```

## Configuration

``PaletteGraphic/Configuration`` has four settings:

- ``GradientDirection`` is `.linear`, which runs between two unit points you
  choose, or `.radial`, which spreads from the upper right.
- ``ColorCount`` is the number of colors in the gradient, from two through
  five. The first and last come from the swatch strategy, and raising the
  count adds colors between them without changing the ones already there.
- ``SwatchStrategy`` picks the two anchor colors: `.vibrant` runs from the
  vibrant swatch to the dark vibrant one, `.contrast` from light vibrant to
  dark muted for the widest range of lightness, and `.muted` from muted to
  dark muted.
- ``GrainStyle`` is the amount of film grain: `.none`, `.subtle`,
  `.standard`, or `.heavy`.

The option types have no display names. To show them in a picker, label the
cases yourself:

```swift
Picker("Grain", selection: $grain) {
    ForEach(GrainStyle.allCases, id: \.self) { style in
        Text(label(for: style)).tag(style)
    }
}
```

## Shape clipping

`PaletteGraphic` and `PaletteGraphicView` both render rectangular content.
Apply a non-rectangular silhouette through standard clipping:

- SwiftUI: `.clipShape(Circle())`, `.clipShape(RoundedRectangle(cornerRadius:))`,
  `.mask { … }`, or any custom `Shape`.
- UIKit: `view.layer.cornerRadius` for rounded rects;
  `view.layer.mask = CAShapeLayer()` with a `UIBezierPath` for arbitrary shapes.

## Performance

The renderer keeps the images it has drawn in a cache, so drawing again with
the same palette, configuration, and size costs nothing. A graphic with
`grain: .none` skips the grain pass.

## Start from an image

When you have an image rather than a palette, ``AsyncPaletteGraphic`` and
``AsyncPaletteGraphicView`` extract the palette for you. See
<doc:AsyncLoading> for caching, transitions, and failures.

```swift
AsyncPaletteGraphic(image: .url(url)) {
    Color.gray.opacity(0.1)
}
.frame(width: 320, height: 320)
.clipShape(RoundedRectangle(cornerRadius: 24))
```

## Mesh gradient

For a softer gradient that changes in every direction, use
``PaletteMeshGraphic``, which draws with SwiftUI's `MeshGradient` and needs
iOS 18:

```swift
PaletteMeshGraphic(palette: palette)
    .frame(width: 320, height: 320)
    .clipShape(RoundedRectangle(cornerRadius: 24))
```

``PaletteMeshGraphic`` takes no swatches. It gives each palette color a
number of control points in proportion to its population, so the mesh keeps
the balance of colors in the image, and the same palette always draws the
same mesh.

``PaletteMeshGraphic/GridSize`` sets the number of control points: `.compact`
is 2 by 2, `.standard` is 3 by 3, and `.rich` is 4 by 4. Larger grids look
smoother and need a palette with more distinct colors.

A ``PaletteMeshGraphic`` is a picture of a palette. To draw a picture of the
image itself as a placeholder, see <doc:ImagePlaceholders>.

For a static `UIImage` (sharing, caching), call
``PaletteMeshGraphic/makeImage(size:scale:)``:

```swift
let image: UIImage? = PaletteMeshGraphic(palette: palette)
    .makeImage(size: CGSize(width: 1080, height: 1080))
```

``PaletteMeshGraphic/makeImage(size:scale:)`` runs on the main actor, because
it uses SwiftUI's `ImageRenderer`.

## Moving gradient

``AnimatedPaletteGraphic`` drifts the palette's colors slowly around the
frame. It holds a still frame when Reduce Motion or Low Power Mode is on, and
stops drawing while it is hidden or off screen.

```swift
AnimatedPaletteGraphic(
    palette: palette,
    configuration: .init(colorCount: .three, speed: .regular)
)
.frame(width: 320, height: 420)
.clipShape(RoundedRectangle(cornerRadius: 24))
```

In UIKit, use ``AnimatedPaletteGraphicView``.
