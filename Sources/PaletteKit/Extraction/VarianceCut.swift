import Foundation
import simd

/// A group of similar colors: their mean in OKLab and how many pixels it covers.
struct ColorCluster: Sendable {
    var lab: SIMD3<Double>
    var population: Double
}

/// Divides colors into clusters by repeatedly making the cut that removes the
/// most squared error, the criterion of Wu's color quantizer.
///
/// Each step considers every box and every axis-aligned cut through it, and
/// applies the single cut whose two halves have means furthest apart for
/// their sizes. Compared with median cut this spends clusters where they
/// reduce the visible error most, not where the most pixels are.
enum VarianceCut {
    private static let stepsPerAxis = 32

    private struct Split {
        var gain: Double
        var axis: Int
        /// Colors whose cell on `axis` is at most this value form the lower half.
        var cut: UInt8
    }

    private struct Box {
        var range: Range<Int>
        var split: Split?
    }

    /// - Returns: At most `maxCount` clusters. Fewer come back when the colors
    ///   occupy fewer grid cells than that.
    static func clusters(of colors: [WeightedColor], maxCount: Int) -> [ColorCluster] {
        guard !colors.isEmpty, maxCount > 0 else { return [] }

        // `order` holds indices into `colors`; each box owns a contiguous run.
        var order = Array(colors.indices)
        var boxes = [Box(range: 0..<order.count, split: bestSplit(of: order[...], in: colors))]

        while boxes.count < maxCount {
            var chosen: Int?
            for (index, box) in boxes.enumerated() {
                guard let split = box.split else { continue }
                if chosen == nil || split.gain > boxes[chosen!].split!.gain {
                    chosen = index
                }
            }
            guard let chosen, let split = boxes[chosen].split else { break }

            let range = boxes[chosen].range
            let middle = order[range].partition { colors[$0].cell[split.axis] > split.cut }
            let lower = range.lowerBound..<middle
            let upper = middle..<range.upperBound
            boxes[chosen] = Box(range: lower, split: bestSplit(of: order[lower], in: colors))
            boxes.append(Box(range: upper, split: bestSplit(of: order[upper], in: colors)))
        }

        return boxes.map { box in
            var weight = 0.0
            var sum = SIMD3<Double>.zero
            for index in order[box.range] {
                weight += colors[index].weight
                sum += colors[index].lab * colors[index].weight
            }
            return ColorCluster(lab: sum / weight, population: weight)
        }
    }

    /// Finds the cut that most reduces the box's squared error, or `nil` when
    /// all of its colors share one grid cell.
    private static func bestSplit(of indices: ArraySlice<Int>, in colors: [WeightedColor]) -> Split? {
        guard indices.count > 1 else { return nil }

        // Per axis and grid step: the weight and weighted color sum of the
        // colors on that step.
        var weights = [Double](repeating: 0, count: 3 * stepsPerAxis)
        var sums = [SIMD3<Double>](repeating: .zero, count: 3 * stepsPerAxis)
        var totalWeight = 0.0
        var totalSum = SIMD3<Double>.zero
        for index in indices {
            let color = colors[index]
            let weighted = color.lab * color.weight
            totalWeight += color.weight
            totalSum += weighted
            for axis in 0..<3 {
                let slot = axis * stepsPerAxis + Int(color.cell[axis])
                weights[slot] += color.weight
                sums[slot] += weighted
            }
        }

        var best: Split?
        for axis in 0..<3 {
            var lowerWeight = 0.0
            var lowerSum = SIMD3<Double>.zero
            for step in 0..<(stepsPerAxis - 1) {
                let slot = axis * stepsPerAxis + step
                lowerWeight += weights[slot]
                lowerSum += sums[slot]
                let upperWeight = totalWeight - lowerWeight
                guard lowerWeight > 0, upperWeight > 0 else { continue }

                // The error removed by a cut is the weighted squared distance
                // between the means of its two halves.
                let difference = lowerSum / lowerWeight - (totalSum - lowerSum) / upperWeight
                let gain = lowerWeight * upperWeight / totalWeight * simd_length_squared(difference)
                if gain > (best?.gain ?? 0) {
                    best = Split(gain: gain, axis: axis, cut: UInt8(step))
                }
            }
        }
        return best
    }
}
