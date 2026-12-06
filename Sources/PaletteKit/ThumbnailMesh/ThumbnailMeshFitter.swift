import Foundation

/// Finds the mesh that best reproduces an image.
///
/// A mesh on a grid of straight lines renders each pixel as a weighted sum of
/// the control colors, and the weights depend only on where the grid lines
/// are. For fixed lines the best colors are therefore the solution of a small
/// linear least-squares problem. The lines themselves are found by
/// alternating between the axes: with the rows held in place every allowed
/// arrangement of the columns is tried, then the same for the rows.
enum ThumbnailMeshFitter {
    /// The longest edge the image is reduced to before fitting. A mesh cannot
    /// express detail anywhere near this fine.
    static let workingEdge = 96

    /// The closest two grid lines may come, in sixteenths. Lines nearer than
    /// this render as a visible narrow band.
    static let minimumGap = 3

    /// How many times each axis is searched. The second pass lets the first
    /// axis react to where the other one settled.
    private static let sweeps = 2

    static func fit(_ image: RasterImage, columns: Int, rows: Int) -> ThumbnailMesh {
        let target = Target(image)
        var columnSteps = initialSteps(count: columns)
        var rowSteps = initialSteps(count: rows)
        for _ in 0..<sweeps {
            columnSteps = target.bestSteps(startingFrom: columnSteps, along: .horizontal, across: rowSteps)
            rowSteps = target.bestSteps(startingFrom: rowSteps, along: .vertical, across: columnSteps)
        }
        let colors = target.colors(columnSteps: columnSteps, rowSteps: rowSteps)
        return ThumbnailMesh(columnSteps: columnSteps, rowSteps: rowSteps, colorLevels: colors.map(quantize))
    }

    /// The best control colors for fixed grid lines, before quantization.
    static func colors(for image: RasterImage, columnSteps: [UInt8], rowSteps: [UInt8]) -> [SIMD3<Double>] {
        Target(image).colors(columnSteps: columnSteps, rowSteps: rowSteps)
    }

    /// Evenly spaced lines, rounded to whole steps.
    static func initialSteps(count: Int) -> [UInt8] {
        (0..<count).map { UInt8((Double($0 * ThumbnailMesh.stepsPerAxis) / Double(count - 1)).rounded()) }
    }

    /// Every way to place `count` lines from the first step to the last while
    /// keeping ``minimumGap`` between neighbors.
    static func arrangements(count: Int) -> [[UInt8]] {
        var result: [[UInt8]] = []
        func extend(_ steps: [UInt8]) {
            let remaining = count - steps.count
            if remaining == 1 {
                result.append(steps + [UInt8(ThumbnailMesh.stepsPerAxis)])
                return
            }
            let first = Int(steps.last!) + minimumGap
            // Leave room for the lines still to come.
            let last = ThumbnailMesh.stepsPerAxis - minimumGap * (remaining - 1)
            guard first <= last else { return }
            for step in first...last { extend(steps + [UInt8(step)]) }
        }
        extend([0])
        return result
    }

    /// How much each control point along one axis contributes to each pixel:
    /// `weights[point][pixel]`.
    ///
    /// Between two neighboring lines the weight moves from one point to the
    /// other along a smoothstep curve, which matches how SwiftUI's
    /// `MeshGradient` blends colors when `smoothsColors` is on.
    static func weights(steps: [UInt8], pixelCount: Int) -> [[Double]] {
        var weights = [[Double]](repeating: [Double](repeating: 0, count: pixelCount), count: steps.count)
        let positions = steps.map { Double($0) / Double(ThumbnailMesh.stepsPerAxis) }
        for pixel in 0..<pixelCount {
            let center = (Double(pixel) + 0.5) / Double(pixelCount)
            var lower = 0
            while lower < positions.count - 2, center >= positions[lower + 1] { lower += 1 }
            let linear = (center - positions[lower]) / (positions[lower + 1] - positions[lower])
            let smooth = linear * linear * (3 - 2 * linear)
            weights[lower][pixel] = 1 - smooth
            weights[lower + 1][pixel] = smooth
        }
        return weights
    }

    enum Axis { case horizontal, vertical }

    private static func quantize(_ color: SIMD3<Double>) -> SIMD3<UInt8> {
        func level(_ value: Double) -> UInt8 {
            UInt8((min(max(value, 0), 1) * Double(ThumbnailMesh.maxColorLevel)).rounded())
        }
        return SIMD3(level(color.x), level(color.y), level(color.z))
    }
}

/// The image a mesh is fitted to, as encoded sRGB values from 0 through 1.
private struct Target {
    let width: Int
    let height: Int
    /// One plane per channel, in row order.
    let channels: [[Double]]
    /// The sum of every squared value, the error of an all-black mesh.
    let energy: Double

    init(_ image: RasterImage) {
        // An image narrower than the grid would leave control points with no
        // pixel to answer to. Repeating its pixels gives every point some.
        let repeatX = (ThumbnailMesh.stepsPerAxis + image.width - 1) / image.width
        let repeatY = (ThumbnailMesh.stepsPerAxis + image.height - 1) / image.height
        width = image.width * repeatX
        height = image.height * repeatY

        var planes = [[Double]](repeating: [Double](repeating: 0, count: width * height), count: 3)
        var energy = 0.0
        for y in 0..<height {
            for x in 0..<width {
                let source = ((y / repeatY) * image.width + x / repeatX) * 4
                // Premultiplied color over a white backdrop.
                let backdrop = 255 - Int(image.pixels[source + 3])
                for channel in 0..<3 {
                    let value = Double(min(255, Int(image.pixels[source + channel]) + backdrop)) / 255
                    planes[channel][y * width + x] = value
                    energy += value * value
                }
            }
        }
        channels = planes
        self.energy = energy
    }

    /// The control colors, in row order, that minimize the squared difference
    /// to the image for the given grid lines.
    func colors(columnSteps: [UInt8], rowSteps: [UInt8]) -> [SIMD3<Double>] {
        let reduction = Reduction(self, along: .horizontal, across: rowSteps)
        let solution = reduction.solve(steps: columnSteps)
        var colors = [SIMD3<Double>](repeating: .zero, count: columnSteps.count * rowSteps.count)
        for channel in 0..<3 {
            for row in rowSteps.indices {
                for column in columnSteps.indices {
                    colors[row * columnSteps.count + column][channel] = solution.colors[channel][row][column]
                }
            }
        }
        return colors
    }

    /// The arrangement of lines along `axis` with the smallest error while the
    /// other axis keeps `crossSteps`. `steps` stays unless another arrangement
    /// is measurably better.
    func bestSteps(
        startingFrom steps: [UInt8],
        along axis: ThumbnailMeshFitter.Axis,
        across crossSteps: [UInt8]
    ) -> [UInt8] {
        let reduction = Reduction(self, along: axis, across: crossSteps)
        var best = steps
        var bestError = reduction.solve(steps: steps).error
        for candidate in ThumbnailMeshFitter.arrangements(count: steps.count) {
            let error = reduction.solve(steps: candidate).error
            // The margin keeps rounding noise from moving a line.
            if error < bestError - 1e-9 {
                bestError = error
                best = candidate
            }
        }
        return best
    }
}

/// The image with one axis already folded into its control points, so trying
/// an arrangement of lines along the other axis costs a few small sums.
///
/// With `X` and `Y` the weight matrices of the two axes and `P` a channel
/// plane, the best colors `C` solve `(Y Yᵀ) C (X Xᵀ) = Y P Xᵀ`. The fold
/// computes `Y P` once; each candidate then supplies only `X`.
private struct Reduction {
    /// `folded[channel][crossPoint][pixel along the searched axis]`.
    private let folded: [[[Double]]]
    private let crossGram: [[Double]]
    private let length: Int
    private let energy: Double

    init(_ target: Target, along axis: ThumbnailMeshFitter.Axis, across crossSteps: [UInt8]) {
        let horizontal = axis == .horizontal
        length = horizontal ? target.width : target.height
        let crossLength = horizontal ? target.height : target.width
        let crossWeights = ThumbnailMeshFitter.weights(steps: crossSteps, pixelCount: crossLength)
        crossGram = Self.gram(crossWeights)
        energy = target.energy

        let length = self.length
        folded = target.channels.map { plane in
            crossWeights.map { weights in
                var sums = [Double](repeating: 0, count: length)
                for cross in 0..<crossLength where weights[cross] != 0 {
                    for along in 0..<length {
                        let index = horizontal ? cross * target.width + along : along * target.width + cross
                        sums[along] += weights[cross] * plane[index]
                    }
                }
                return sums
            }
        }
    }

    /// The best colors for lines at `steps` along the searched axis, as
    /// `colors[channel][crossPoint][point]`, and the squared error they leave.
    func solve(steps: [UInt8]) -> (colors: [[[Double]]], error: Double) {
        let weights = ThumbnailMeshFitter.weights(steps: steps, pixelCount: length)
        let gram = Self.gram(weights)
        var explained = 0.0
        let colors = folded.map { channel -> [[Double]] in
            let projected = channel.map { sums in
                weights.map { weight in
                    var sum = 0.0
                    for pixel in 0..<length where weight[pixel] != 0 { sum += weight[pixel] * sums[pixel] }
                    return sum
                }
            }
            let halfSolved = Self.solve(crossGram, projected)
            let solved = Self.transpose(Self.solve(gram, Self.transpose(halfSolved)))
            for (solvedRow, projectedRow) in zip(solved, projected) {
                for (color, projection) in zip(solvedRow, projectedRow) { explained += color * projection }
            }
            return solved
        }
        return (colors, energy - explained)
    }

    private static func gram(_ weights: [[Double]]) -> [[Double]] {
        let count = weights.count
        var gram = [[Double]](repeating: [Double](repeating: 0, count: count), count: count)
        for a in 0..<count {
            for b in a..<count {
                var sum = 0.0
                for pixel in 0..<weights[a].count { sum += weights[a][pixel] * weights[b][pixel] }
                gram[a][b] = sum
                gram[b][a] = sum
            }
        }
        // Keeps the system solvable if a point ends up with almost no pixels,
        // without changing a well-posed fit.
        let trace = (0..<count).reduce(0.0) { $0 + gram[$1][$1] }
        for index in 0..<count { gram[index][index] += 1e-9 * max(trace, 1) }
        return gram
    }

    private static func transpose(_ matrix: [[Double]]) -> [[Double]] {
        guard let first = matrix.first else { return [] }
        return first.indices.map { column in matrix.map { $0[column] } }
    }

    /// Solves `matrix · X = rightHandSide` by Gaussian elimination with
    /// partial pivoting. `matrix` is square and at most 6 by 6.
    private static func solve(_ matrix: [[Double]], _ rightHandSide: [[Double]]) -> [[Double]] {
        var a = matrix
        var b = rightHandSide
        let count = a.count
        for column in 0..<count {
            var pivot = column
            for row in (column + 1)..<count where abs(a[row][column]) > abs(a[pivot][column]) { pivot = row }
            a.swapAt(column, pivot)
            b.swapAt(column, pivot)
            for row in (column + 1)..<count {
                let factor = a[row][column] / a[column][column]
                guard factor != 0 else { continue }
                for index in column..<count { a[row][index] -= factor * a[column][index] }
                for index in b[row].indices { b[row][index] -= factor * b[column][index] }
            }
        }
        for row in stride(from: count - 1, through: 0, by: -1) {
            for index in b[row].indices {
                var value = b[row][index]
                for column in (row + 1)..<count { value -= a[row][column] * b[column][index] }
                b[row][index] = value / a[row][row]
            }
        }
        return b
    }
}
