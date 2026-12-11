import Foundation

/// Pure geometry for the sweeping traffic chart, same math as the Android app.
/// Positions are fractions of the chart width, 0 = left, 1 = right.
public enum ChartMath {
    public static let spanSecs: Double = 60
    /// The right edge shows this long ago, so a bar's height is known before it slides out from under the edge.
    public static let delaySecs: Double = 1.3
    public static let maxGain: Double = 1.16
    private static let lensAmount = 0.18

    public static func smooth(_ v: Double) -> Double {
        let t = min(max(v, 0), 1)
        return t * t * (3 - 2 * t)
    }

    /// Where the moment `t` sits across the chart when `edge` is the moment at the right edge.
    public static func position(_ t: Date, edge: Date) -> Double {
        1 - edge.timeIntervalSince(t) / spanSecs
    }

    /// Mild fish-eye: both ends stay put, the middle is spread out and the sides squeezed to match.
    public static func lens(_ f: Double) -> Double {
        let u = 2 * f - 1
        return (u + lensAmount * sin(.pi * u) / .pi + 1) / 2
    }

    /// Height gain that goes with `lens`: 1 at the sides, `maxGain` in the middle.
    public static func gain(_ f: Double) -> Double {
        let c = cos(.pi * (min(max(f, 0), 1) - 0.5))
        return 1 + (maxGain - 1) * c * c
    }

    /// Bars grow in over the first seconds after the right edge and sink away before the left edge.
    public static func envelope(_ f: Double) -> Double {
        smooth((1 - f) * spanSecs / 2.5) * smooth(f * spanSecs / 9)
    }
}
