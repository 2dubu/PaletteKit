import CoreGraphics
import Foundation

/// A thumbnail of an image in the form of a mesh gradient: a small grid of
/// control colors that, blended smoothly, shows where the image's colors are.
///
/// A `ThumbnailMesh` is meant as a placeholder shown while the image itself
/// loads. It is built once from the image, when the image is saved or
/// uploaded, and travels with it as a few dozen bytes through ``data``:
///
/// ```swift
/// let mesh = try await ThumbnailMesh(fitting: .url(imageURL))
/// let bytes = mesh.data            // 27 bytes for the default 4×4 grid
///
/// // Later, before the image has loaded:
/// if let mesh = ThumbnailMesh(data: bytes) {
///     ThumbnailMeshGraphic(mesh)
/// }
/// ```
///
/// The control colors are chosen by least squares, so the rendered gradient
/// is as close to the image as a mesh of that size can be, and the grid lines
/// move toward where the image changes most.
public struct ThumbnailMesh: Sendable, Hashable {
    /// The grid sizes a mesh supports along each axis.
    public static let supportedGridSizes = 2...6

    /// The number of control points along the horizontal axis.
    public let columns: Int

    /// The number of control points along the vertical axis.
    public let rows: Int

    /// Where each column of control points sits, in sixteenths of the width.
    /// The first is 0 and the last is 16.
    let columnSteps: [UInt8]

    /// Where each row of control points sits, in sixteenths of the height.
    let rowSteps: [UInt8]

    /// The control colors in row order from the top left, with four bits per
    /// channel.
    let colorLevels: [SIMD3<UInt8>]

    /// The horizontal position of each column of control points, from 0 at
    /// the leading edge to 1 at the trailing edge.
    public var columnPositions: [Double] {
        columnSteps.map { Double($0) / Double(Self.stepsPerAxis) }
    }

    /// The vertical position of each row of control points, from 0 at the top
    /// to 1 at the bottom.
    public var rowPositions: [Double] {
        rowSteps.map { Double($0) / Double(Self.stepsPerAxis) }
    }

    /// The control colors in row order, starting at the top left.
    public var colors: [RGB] {
        colorLevels.map { RGB(red: $0.x * 17, green: $0.y * 17, blue: $0.z * 17) }
    }

    /// Fits a mesh to an image.
    ///
    /// The image is decoded at a small size, so the cost is dominated by
    /// decoding and does not depend on the image's resolution. Transparent
    /// areas are treated as white, and colors outside sRGB are clipped to it.
    ///
    /// - Parameters:
    ///   - source: The image to approximate.
    ///   - columns: The number of control points across, from 2 through 6.
    ///   - rows: The number of control points down, from 2 through 6.
    /// - Throws: ``PaletteError`` when the image cannot be decoded or a grid
    ///   size is out of range, and `CancellationError` when the calling task
    ///   is cancelled.
    public init(fitting source: ImageSource, columns: Int = 4, rows: Int = 4) async throws {
        try self.init(columns: columns, rows: rows) { edgeLimit in
            try ImageRasterizer().rasterize(source, maxEdge: edgeLimit, gamut: .sRGB)
        }
    }

    /// Fits a mesh to the image `rasterize` returns for the longest edge it
    /// is given.
    init(
        columns: Int,
        rows: Int,
        rasterize: (_ edgeLimit: Int) throws -> RasterImage
    ) throws {
        guard Self.supportedGridSizes.contains(columns), Self.supportedGridSizes.contains(rows) else {
            throw PaletteError.invalidConfiguration(
                reason: "A thumbnail mesh needs 2 to 6 columns and rows; got \(columns) by \(rows)."
            )
        }
        try Task.checkCancellation()
        let image = try rasterize(ThumbnailMeshFitter.workingEdge)
        try Task.checkCancellation()
        self = ThumbnailMeshFitter.fit(image, columns: columns, rows: rows)
    }

    init(columnSteps: [UInt8], rowSteps: [UInt8], colorLevels: [SIMD3<UInt8>]) {
        precondition(colorLevels.count == columnSteps.count * rowSteps.count)
        self.columns = columnSteps.count
        self.rows = rowSteps.count
        self.columnSteps = columnSteps
        self.rowSteps = rowSteps
        self.colorLevels = colorLevels
    }

    /// The number of steps positions are measured in along each axis.
    static let stepsPerAxis = 16

    /// The highest value of a four-bit color channel.
    static let maxColorLevel = 15
}

/// The earlier name of ``ThumbnailMesh``, kept until PaletteKit 4.
@available(*, deprecated, renamed: "ThumbnailMesh")
public typealias ImageMesh = ThumbnailMesh
