import Foundation

/// Scene callback timing, not GPU or display presentation timing.
/// 0.1 ms buckets through 50 ms, then 5 ms buckets through 500 ms.
/// Keep precise refresh-rate budgets without expanding the long-stall tail.
public struct FrameTiming: Sendable {
    private static let preciseBins = 500
    private static let overflowBin = 591
    private var histogram = Array(repeating: 0, count: overflowBin + 1)
    public private(set) var count = 0
    public private(set) var seconds: Double = 0
    private var roundingError: Double = 0
    public private(set) var maximumMilliseconds: Double = 0
    public var averageFPS: Double { seconds > 0 ? Double(count) / seconds : 0 }
    public var p95UpperMilliseconds: Double {
        guard count > 0 else { return 0 }
        let target = Int(ceil(Double(count) * 0.95))
        var sum = 0
        for (index, value) in histogram.enumerated() {
            sum += value
            if sum >= target {
                if index <= Self.preciseBins { return Double(index) / 10 }
                if index == Self.overflowBin { return ceil(maximumMilliseconds * 10) / 10 }
                return 50 + Double(index - Self.preciseBins) * 5
            }
        }
        return 0
    }
    public init() {}
    public mutating func record(seconds interval: Double) {
        guard interval.isFinite, interval > 0, interval <= 60 else { return }
        let ms = interval * 1000
        count += 1
        // Compensated summation keeps a whole second of fractional frames on the session boundary.
        let adjusted = interval - roundingError
        let sum = seconds + adjusted
        roundingError = (sum - seconds) - adjusted
        seconds = sum
        maximumMilliseconds = max(maximumMilliseconds, ms)
        let bucket: Int
        if ms <= 50 { bucket = Int(ceil(ms * 10)) }
        else if ms <= 500 { bucket = Self.preciseBins + Int(ceil((ms - 50) / 5)) }
        else { bucket = Self.overflowBin }
        histogram[bucket] += 1
    }
}

/// Separates the first wall-clock second of callbacks from subsequent samples.
/// The crossing interval stays in startup; later stalls are never discarded.
public struct SessionFrameTiming: Sendable {
    public private(set) var startup = FrameTiming()
    public private(set) var steady = FrameTiming()
    public private(set) var total = FrameTiming()
    public init() {}
    public mutating func record(seconds interval: Double) {
        guard interval.isFinite, interval > 0, interval <= 60 else { return }
        if startup.seconds < 1 { startup.record(seconds:interval) }
        else { steady.record(seconds:interval) }
        total.record(seconds:interval)
    }
}
