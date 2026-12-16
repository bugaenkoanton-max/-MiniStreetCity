import Foundation

/// Scene callback timing, not GPU or display presentation timing.
/// Bounded 5 ms histogram; samples above 500 ms share the last bucket.
public struct FrameTiming: Sendable {
    private var histogram = Array(repeating: 0, count: 101)
    public private(set) var count = 0
    public private(set) var seconds: Double = 0
    private var roundingError: Double = 0
    public private(set) var maximumMilliseconds: Double = 0
    public var averageFPS: Double { seconds > 0 ? Double(count) / seconds : 0 }
    public var p95UpperMilliseconds: Int {
        guard count > 0 else { return 0 }
        let target = Int(ceil(Double(count) * 0.95))
        var sum = 0
        for (index, value) in histogram.enumerated() {
            sum += value
            if sum >= target {
                return index == 100 ? Int(ceil(maximumMilliseconds)) : (index + 1) * 5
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
        histogram[min(100,Int(ms / 5))] += 1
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
