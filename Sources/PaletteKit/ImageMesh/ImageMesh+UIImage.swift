#if canImport(UIKit)
import UIKit

extension ImageMesh {
    /// Fits a mesh to a `UIImage`.
    ///
    /// The image is read as it is displayed, with its orientation applied, so
    /// a photo taken in portrait gives an upright mesh.
    ///
    /// - Parameters:
    ///   - image: The image to approximate.
    ///   - columns: The number of control points across, from 2 through 6.
    ///   - rows: The number of control points down, from 2 through 6.
    /// - Throws: ``PaletteError`` when the image has no bitmap or a grid size
    ///   is out of range, and `CancellationError` when the calling task is
    ///   cancelled.
    public init(fitting image: UIImage, columns: Int = 4, rows: Int = 4) async throws {
        let bitmap = try image.orientedBitmap()
        try self.init(columns: columns, rows: rows) { edgeLimit in
            try ImageRasterizer().rasterize(
                bitmap.image,
                orientation: bitmap.orientation,
                maxEdge: edgeLimit,
                gamut: .sRGB
            )
        }
    }
}
#endif
