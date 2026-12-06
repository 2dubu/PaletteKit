import Foundation

/// How fast an ``AnimatedPaletteGraphic`` moves.
///
/// Use ``slow``, ``regular``, or ``fast``, or create a speed from a
/// multiplier of your own.
public struct FlowSpeed: Sendable, Equatable, Hashable {
    /// The rate of motion. `0` holds the gradient still, and ``regular`` is
    /// `0.2`.
    public let multiplier: Double

    /// Creates a speed from a multiplier. Negative values become `0`.
    public init(_ multiplier: Double) { self.multiplier = max(0, multiplier) }

    /// A slow drift, at half the regular speed.
    public static let slow = FlowSpeed(0.1)
    /// The default speed.
    public static let regular = FlowSpeed(0.2)
    /// One and a half times the regular speed.
    public static let fast = FlowSpeed(0.3)
}
