import SwiftUI

/// A view that draws a ``ThumbnailMesh`` as a smooth gradient.
///
/// The most common use is as a placeholder while the image the mesh was
/// fitted to loads. The gradient fills the space it is given, so give it the
/// image's frame, clip shape, and transition as you would the image itself:
///
/// ```swift
/// AsyncImage(url: photo.url) { image in
///     image.resizable()
/// } placeholder: {
///     ThumbnailMeshGraphic(photo.mesh)
/// }
/// .aspectRatio(photo.aspectRatio, contentMode: .fit)
/// ```
///
/// The same view works as a backdrop that echoes an image, for example behind
/// album art.
///
/// On iOS 18 and macOS 15 the view draws with `MeshGradient`. Earlier systems
/// show a small bitmap from ``ThumbnailMesh/makeCGImage(width:height:)``
/// scaled to fit, which looks the same.
public struct ThumbnailMeshGraphic: View {
    private let mesh: ThumbnailMesh

    /// Creates a view that draws the given mesh.
    public init(_ mesh: ThumbnailMesh) {
        self.mesh = mesh
    }

    public var body: some View {
        if #available(iOS 18, macOS 15, *) {
            MeshGradient(
                width: mesh.columns,
                height: mesh.rows,
                bezierPoints: mesh.bezierPoints,
                colors: mesh.colors.map {
                    Color(.sRGB, red: Double($0.red) / 255, green: Double($0.green) / 255, blue: Double($0.blue) / 255)
                },
                smoothsColors: true
            )
        } else if let image = mesh.makeCGImage(width: Self.fallbackSize, height: Self.fallbackSize) {
            Image(decorative: image, scale: 1)
                .resizable()
                .interpolation(.high)
        }
    }

    /// The bitmap size used before `MeshGradient` exists. A mesh holds no
    /// detail finer than this, so scaling the bitmap up loses nothing.
    private static let fallbackSize = 64
}

/// The earlier name of ``ThumbnailMeshGraphic``, kept until PaletteKit 4.
@available(*, deprecated, renamed: "ThumbnailMeshGraphic")
public typealias ImageMeshPlaceholder = ThumbnailMeshGraphic

@available(iOS 18, macOS 15, *)
extension ThumbnailMesh {
    /// The control points with handles one third of the way along each grid
    /// edge. Those handles make every patch straight-edged and evenly
    /// parameterized, which is what the fitted colors assume; the default
    /// handles would bend color across unevenly spaced lines.
    var bezierPoints: [MeshGradient.BezierPoint] {
        let xs = columnPositions.map { Float($0) }
        let ys = rowPositions.map { Float($0) }
        var points: [MeshGradient.BezierPoint] = []
        points.reserveCapacity(columns * rows)
        for row in 0..<rows {
            for column in 0..<columns {
                let x = xs[column]
                let y = ys[row]
                let leading = column > 0 ? (x - xs[column - 1]) / 3 : 0
                let trailing = column < columns - 1 ? (xs[column + 1] - x) / 3 : 0
                let top = row > 0 ? (y - ys[row - 1]) / 3 : 0
                let bottom = row < rows - 1 ? (ys[row + 1] - y) / 3 : 0
                points.append(MeshGradient.BezierPoint(
                    position: SIMD2(x, y),
                    leadingControlPoint: SIMD2(x - leading, y),
                    topControlPoint: SIMD2(x, y - top),
                    trailingControlPoint: SIMD2(x + trailing, y),
                    bottomControlPoint: SIMD2(x, y + bottom)
                ))
            }
        }
        return points
    }
}
