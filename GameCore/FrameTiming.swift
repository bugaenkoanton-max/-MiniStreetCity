import Foundation

/// Scene callback timing, not GPU or display presentation timing.
/// Bounded histogram with 1 ms buckets around the 60 FPS target and
/// wider buckets for stalls and one overflow bucket above 60 seconds.
/// The worst interval is reported separately.
public struct FrameTiming: Sendable {
    private static let bucketUpperMilliseconds =
        Array(1...100)
        + Array(stride(from: 110, through: 1_000, by: 10))
        + Array(stride(from: 1_100, through: 10_000, by: 100))
        + Array(stride(from: 11_000, through: 60_000, by: 1_000))
    private var histogram = Array(repeating: 0, count: FrameTiming.bucketUpperMilliseconds.count + 1)
    public private(set) var count = 0
    public private(set) var seconds: Double = 0
    private var secondsRoundingError: Double = 0
    public private(set) var maximumMilliseconds: Double = 0
    public var averageFPS: Double { seconds > 0 ? Double(count) / seconds : 0 }
    /// Callback gaps strictly longer than 50 ms, including overflow stalls.
    /// The first 50 (1 ms) histogram buckets end at precisely 50 ms.
    public var gapsOver50Milliseconds: Int { histogram.dropFirst(50).reduce(0, +) }

    public var p95UpperMilliseconds: Int {
        guard count > 0 else { return 0 }
        let target = Int(ceil(Double(count) * 0.95))
        var sum = 0
        for (index, value) in histogram.enumerated() {
            sum += value
            if sum >= target {
                let maximum = Int(ceil(maximumMilliseconds))
                if index == Self.bucketUpperMilliseconds.count { return maximum }
                return min(Self.bucketUpperMilliseconds[index], maximum)
            }
        }
        return 0
    }
    public init() {}
    public mutating func record(seconds interval: Double) {
        let ms = interval * 1000
        guard ms.isFinite, ms > 0, ms < Double(Int.max) else { return }
        let up = Int(ceil(ms))
        let index: Int
        switch up {
        case ...100: index = up - 1
        case ...1_000: index = 100 + (up - 101) / 10
        case ...10_000: index = 190 + (up - 1_001) / 100
        case ...60_000: index = 280 + (up - 10_001) / 1_000
        default: index = Self.bucketUpperMilliseconds.count
        }
        count += 1
        // Compensate rounding so the first-second split does not absorb the
        // next callback after a full second of high-refresh-rate samples.
        let correctedInterval = interval - secondsRoundingError
        let newTotal = seconds + correctedInterval
        secondsRoundingError = (newTotal - seconds) - correctedInterval
        seconds = newTotal
        maximumMilliseconds = max(maximumMilliseconds, ms)
        histogram[index] += 1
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
        if startup.seconds < 1 { startup.record(seconds:interval) }
        else { steady.record(seconds:interval) }
        total.record(seconds:interval)
    }
}
