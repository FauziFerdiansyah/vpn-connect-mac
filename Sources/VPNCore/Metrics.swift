import Foundation

public struct RateSample: Equatable, Identifiable {
    public let time: Date
    public let down: Double
    public let up: Double
    /// Seconds of traffic this sample covers, so the chart can span it exactly.
    public let period: Double
    public var id: Date { time }
    public init(time: Date, down: Double, up: Double, period: Double = 1) {
        self.time = time
        self.down = down
        self.up = up
        self.period = period
    }
}

/// Turns OpenVPN's cumulative byte counters into per-second rates and session totals.
public struct RateSeries {
    public let capacity: Int
    public private(set) var samples: [RateSample] = []
    public private(set) var totalDown: UInt64 = 0
    public private(set) var totalUp: UInt64 = 0
    private var last: (time: Date, rx: UInt64, tx: UInt64)?

    public init(capacity: Int) { self.capacity = capacity }

    public mutating func record(rx: UInt64, tx: UInt64, at time: Date) {
        defer { last = (time, rx, tx) }
        // Counters restart from zero when OpenVPN renegotiates the link.
        guard let last, rx >= last.rx, tx >= last.tx else { return }
        let dt = time.timeIntervalSince(last.time)
        guard dt > 0 else { return }
        let drx = rx - last.rx, dtx = tx - last.tx
        totalDown += drx
        totalUp += dtx
        samples.append(RateSample(time: time, down: Double(drx) / dt, up: Double(dtx) / dt, period: dt))
        if samples.count > capacity { samples.removeFirst(samples.count - capacity) }
    }

    public mutating func reset() {
        samples = []
        totalDown = 0
        totalUp = 0
        last = nil
    }
}

public func humanBytes(_ n: UInt64) -> String {
    let units = ["B", "KB", "MB", "GB", "TB"]
    var value = Double(n), i = 0
    while value >= 1024, i < units.count - 1 { value /= 1024; i += 1 }
    return i == 0 ? "\(n) B" : String(format: value >= 100 ? "%.0f %@" : "%.1f %@", value, units[i])
}

public func humanRate(_ bytesPerSecond: Double) -> String {
    humanBytes(UInt64(max(bytesPerSecond, 0).rounded())) + "/s"
}

public func formatClock(_ seconds: Int) -> String {
    let s = max(seconds, 0)
    return String(format: "%02d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
}
