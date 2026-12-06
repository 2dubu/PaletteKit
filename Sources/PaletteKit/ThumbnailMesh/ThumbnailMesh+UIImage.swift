#if canImport(UIKit)
import UIKit

extension ThumbnailMesh {
    /// Fits a mesh to a `UIImage`.
    ///
    /// The image is read with its orientation applied, so a photo taken in
    /// portrait gives an upright mesh. A tint color or a symbol configuration
    /// is not applied.
    ///
    /// - Parameters:
    ///   - image: The image to approximate.
    ///   - columns: The number of control points across, from 2 through 6.
    ///   - rows: The number of control points down, from 2 through 6.
    /// - Throws: ``PaletteError`` when the image has no pixels or a grid size
    ///   is out of range, and `CancellationError` when the calling task is
    ///   cancelled.
    @_disfavoredOverload
    public init(fitting image: UIImage, columns: Int = 4, rows: Int = 4) async throws {
        try self.init(columns: columns, rows: rows) { edgeLimit in
            try image.rasterize(maxEdge: edgeLimit, gamut: .sRGB)
        }
    }
}
#endif
