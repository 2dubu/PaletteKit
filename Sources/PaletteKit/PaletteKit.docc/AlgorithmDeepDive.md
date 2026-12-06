# How Extraction Works

Follow an image from its encoded bytes to a palette, swatches, and an image
mesh.

## Overview

An extraction has four steps. The first takes most of the time. The others
work on at most 65,536 pixels with the default configuration, whatever the
size of the image.

1. Decode the image at a reduced size.
2. Count its colors in a histogram.
3. Divide the colors into groups that are as uniform as possible.
4. Return the mean color of each group.

## Decoding at a reduced size

A palette describes an image as a whole, so it does not need every pixel.
PaletteKit reads an image whose longest edge is 256 pixels by default
(``PaletteExtractor/Configuration/maximumPixelSize``).

How the small image is obtained matters more than anything else for speed:

- A HEIC file from an iPhone stores a 320-pixel thumbnail. When that
  thumbnail is at least as large as the requested size and has the image's
  shape, it is read instead of the photo.
- Otherwise the image is decoded at a half, a quarter, or an eighth of its
  size, the largest reduction that still leaves twice the requested size.
- One draw then scales the image to its final size, applies the EXIF
  orientation, and converts it to 8-bit sRGB, or Display P3 for a wide-gamut
  image.

## Counting colors

Every pixel is visited once. Its alpha is divided out, the filters in the
configuration decide whether it counts, and it is added to one of 32,768 bins
that divide red, green, and blue into 32 levels each. A bin keeps the number
of pixels in it and the sum of their colors, so the mean of a bin is the true
mean of its pixels, not the center of the bin.

While counting, the extractor also notes each distinct color, up to 256 of
them. An image with no more distinct colors than the palette asks for, such
as a flat illustration, skips the next step and returns exactly its colors.

## Dividing the colors

Each occupied bin becomes one weighted color in OKLab, where distance follows
what people see (see <doc:ColorSpaces>). The colors start as one group. The
extractor then repeats one move until it has as many groups as the palette
asks for: among every group and every place it could be cut along the
lightness axis or either color axis, it makes the cut that lowers the total
squared error the most.

Squared error is the sum, over all pixels, of the squared distance between a
pixel and the mean of its group. Lowering it is the goal of color
quantization, and choosing each cut by how much it lowers the error is the
criterion of Wu's quantizer. The older median cut, which earlier versions of
PaletteKit used, picks a group by its size and divides it at its median,
whether or not that cut helps.

Measured against version 2.3.0 on the 100 images of the CQ100 set, the
average error between an image and its 10-color palette fell from 0.063 to
0.048 in OKLab units, and improved on every image. On the 24 Kodak images it
fell from 0.040 to 0.029.

## Reading the result

Each group becomes one ``PaletteColor``: the mean of its pixels, converted
from OKLab to sRGB, with the group's pixel count as its
``PaletteColor/population``. A mean that lies outside sRGB, which a Display P3
image can produce, is brought inside by lowering its chroma. The colors are
sorted by population.

## Choosing swatches

Swatches come from the same histogram, divided into 32 groups regardless of
the palette size, so that a small but distinctive area of color can still be
found. ``SwatchClassifier`` scores every group against each role. A role
accepts a range of OKLCH lightness and a minimum chroma, and among the colors
inside them it prefers the one nearest the role's target, with a small
preference for common colors. The role with the best match keeps its color,
and a role that loses a color to another takes its next best.

The six roles come from Android's Palette library, and scoring them in OKLCH
follows color-thief.

## Fitting a thumbnail mesh

``ThumbnailMesh`` solves a different problem with related tools. A mesh gradient
on a grid of straight lines draws each pixel as a weighted sum of the control
colors, and the weights depend only on where the grid lines are. For fixed
lines, the control colors that make the gradient closest to the image are the
solution of a linear least-squares problem. The fit alternates between the two
axes: it holds one axis in place, tries every arrangement of lines on the
other, and keeps the best. See <doc:ImagePlaceholders>.

## References

- Xiaolin Wu, "Efficient Statistical Computations for Optimal Color
  Quantization," in *Graphics Gems II*, 1991.
- Paul Heckbert, "Color Image Quantization for Frame Buffer Display,"
  SIGGRAPH 1982.
- Björn Ottosson, [A perceptual color space for image processing](https://bottosson.github.io/posts/oklab/), 2020.
