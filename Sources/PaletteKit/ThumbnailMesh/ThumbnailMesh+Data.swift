import Foundation

extension ThumbnailMesh {
    /// A compact binary form of the mesh, suitable for storing next to an
    /// image URL or sending in an API response.
    ///
    /// The first byte holds the grid size. Four-bit values follow: the
    /// positions of the inner grid lines, then three color channels for each
    /// control point. A 4×4 mesh takes 27 bytes and a 4×3 mesh takes 21.
    public var data: Data {
        var nibbles: [UInt8] = []
        nibbles.append(contentsOf: columnSteps.dropFirst().dropLast())
        nibbles.append(contentsOf: rowSteps.dropFirst().dropLast())
        for color in colorLevels {
            nibbles.append(contentsOf: [color.x, color.y, color.z])
        }

        var bytes = [UInt8((columns - 2) << 3 | (rows - 2))]
        for index in stride(from: 0, to: nibbles.count, by: 2) {
            let low = index + 1 < nibbles.count ? nibbles[index + 1] : 0
            bytes.append(nibbles[index] << 4 | low)
        }
        return Data(bytes)
    }

    /// Restores a mesh from ``data``.
    ///
    /// - Returns: `nil` when the bytes do not describe a mesh.
    public init?(data: Data) {
        let bytes = [UInt8](data)
        guard let header = bytes.first, header >> 6 == 0 else { return nil }
        let columns = Int(header >> 3 & 0b111) + 2
        let rows = Int(header & 0b111) + 2
        guard Self.supportedGridSizes.contains(columns), Self.supportedGridSizes.contains(rows) else { return nil }

        let nibbleCount = (columns - 2) + (rows - 2) + columns * rows * 3
        guard bytes.count == 1 + (nibbleCount + 1) / 2 else { return nil }
        var nibbles: [UInt8] = []
        nibbles.reserveCapacity(nibbleCount + 1)
        for byte in bytes.dropFirst() {
            nibbles.append(byte >> 4)
            nibbles.append(byte & 0x0F)
        }

        func steps(_ inner: ArraySlice<UInt8>) -> [UInt8]? {
            let steps = [0] + inner + [UInt8(Self.stepsPerAxis)]
            // Grid lines must run in order, or patches would fold over.
            return zip(steps, steps.dropFirst()).allSatisfy { $0 < $1 } ? steps : nil
        }
        guard let columnSteps = steps(nibbles[0..<(columns - 2)]),
              let rowSteps = steps(nibbles[(columns - 2)..<(columns - 2 + rows - 2)])
        else { return nil }

        let colorStart = columns - 2 + rows - 2
        let colorLevels = (0..<(columns * rows)).map { index in
            SIMD3(nibbles[colorStart + index * 3], nibbles[colorStart + index * 3 + 1], nibbles[colorStart + index * 3 + 2])
        }
        self.init(columnSteps: columnSteps, rowSteps: rowSteps, colorLevels: colorLevels)
    }
}

extension ThumbnailMesh: Codable {
    /// Decodes the mesh from its ``data``, which JSON carries as Base64.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let mesh = ThumbnailMesh(data: try container.decode(Data.self)) else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "The data does not describe a thumbnail mesh."
            )
        }
        self = mesh
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(data)
    }
}
