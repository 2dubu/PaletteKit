# Showing a Placeholder While an Image Loads

Fit a mesh gradient to an image, store it in 27 bytes, and draw it until the
image arrives.

## Overview

A list of photos looks unfinished while the photos load. A placeholder that
already has the right colors in the right places makes the wait feel shorter
and keeps the layout from flashing.

A ``ThumbnailMesh`` is a grid of control colors, 4 by 4 by default, that the
system's mesh gradient blends into a smooth picture of the image. It is made
once, when the image is created or uploaded, and travels with the image's
URL as a few bytes:

1. Fit a mesh to the image and store ``ThumbnailMesh/data``.
2. Send the bytes wherever the image's URL goes.
3. Draw the mesh with ``ThumbnailMeshGraphic`` until the image has loaded.

## Fit a mesh

```swift
import PaletteKit

let mesh = try await ThumbnailMesh(fitting: .data(imageData))
let bytes = mesh.data          // 27 bytes
let text = bytes.base64EncodedString()   // 36 characters, for JSON
```

The fit takes about as long as decoding a small version of the image: 2 to 4
milliseconds for a 1-megapixel JPEG on an iPhone. It works on macOS too, so a
Swift server or a build step can do it.

``ThumbnailMesh`` is `Codable` and encodes as its data, so it can be a property of
a model you already send:

```swift
struct Photo: Codable {
    var url: URL
    var aspectRatio: Double
    var mesh: ThumbnailMesh
}
```

## Draw the placeholder

```swift
import PaletteKit
import SwiftUI

struct PhotoCell: View {
    let photo: Photo

    var body: some View {
        AsyncImage(url: photo.url) { image in
            image.resizable()
        } placeholder: {
            ThumbnailMeshGraphic(photo.mesh)
        }
        .aspectRatio(photo.aspectRatio, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}
```

``ThumbnailMeshGraphic`` fills the space it is given, so give it the frame the
image will have. To restore a mesh from bytes you stored yourself, use
``ThumbnailMesh/init(data:)``, which returns `nil` for bytes that are not a mesh.

On iOS 18 and macOS 15 the view draws with `MeshGradient`. On iOS 17 and
macOS 14 it shows a 64-pixel bitmap scaled up, which looks the same because a
mesh holds no fine detail.

## Draw it in UIKit or Core Animation

``ThumbnailMesh/makeCGImage(width:height:)`` renders the mesh into a bitmap. A
small one is enough, since the system smooths it when it scales:

```swift
if let image = mesh.makeCGImage(width: 64, height: 64) {
    imageView.layer.contents = image
    imageView.layer.contentsGravity = .resize
}
```

Rendering 64 by 64 pixels takes about 0.04 milliseconds on an iPhone 12 mini.

## Choose a grid size

More control points follow the image more closely and cost more bytes.

| Grid | Bytes | Base64 characters |
| --- | --- | --- |
| 2 × 2 | 7 | 12 |
| 3 × 3 | 16 | 24 |
| 4 × 3 | 21 | 28 |
| 4 × 4 | 27 | 36 |
| 6 × 6 | 59 | 80 |

```swift
// A wide image may deserve more columns than rows.
let mesh = try await ThumbnailMesh(fitting: source, columns: 4, rows: 3)
```

Each axis takes 2 through 6 points. The default of 4 by 4 is a good balance
for photographs.

## How close it gets

The table compares placeholders by how closely they reproduce the image,
measured as PSNR at a quarter of the image's size, where higher is closer.
The mesh is scored as SwiftUI draws it.

| Images | Placeholder | Bytes | PSNR |
| --- | --- | --- | --- |
| CQ100 (100 images) | BlurHash, 4 × 3 components | 22 | 13.26 dB |
| CQ100 (100 images) | ThumbHash | 21 | 14.09 dB |
| CQ100 (100 images) | ``ThumbnailMesh``, 4 × 3 | 21 | 14.22 dB |
| CQ100 (100 images) | ``ThumbnailMesh``, 4 × 4 | 27 | 14.57 dB |
| Kodak (24 images) | BlurHash, 4 × 3 components | 22 | 16.85 dB |
| Kodak (24 images) | ThumbHash | 21 | 17.87 dB |
| Kodak (24 images) | ``ThumbnailMesh``, 4 × 3 | 21 | 17.84 dB |
| Kodak (24 images) | ``ThumbnailMesh``, 4 × 4 | 27 | 18.24 dB |

At 27 bytes a mesh is closer to the image than ThumbHash on 94 of the 100
CQ100 images and 21 of the 24 Kodak images.

## How the fit works

With `smoothsColors` on, a mesh gradient on a grid of straight lines draws
each pixel as a weighted sum of the control colors, and the weights depend
only on where the lines are. So for fixed lines, the colors that bring the
gradient closest to the image are the solution of a least-squares problem,
which has an exact answer.

The lines are chosen by search. Holding one axis in place, the fit tries
every arrangement of lines on the other axis, on a grid of sixteenths with
neighbors at least three sixteenths apart, and keeps the best. It then does
the same for the other axis, twice over. Lines end up where the image changes
most, such as a horizon.

Positions take four bits each, and colors take four bits per channel. The
first byte records the grid size.

## What a mesh leaves out

- **Transparency.** Transparent areas are fitted as white.
- **Wide color.** Colors are stored in sRGB.
- **Detail.** A mesh is a smooth gradient. Text, faces, and edges are not
  recognizable in it, which also means it gives away little about an image
  that has not loaded.
