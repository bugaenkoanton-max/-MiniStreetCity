import XCTest
@testable import GameCore

final class FrameTimingTests: XCTestCase {
    func testMeasuresActualIntervalsAndRejectsInvalidValues() {
        var timing = FrameTiming()
        timing.record(seconds: .nan)
        timing.record(seconds: -1)
        timing.record(seconds: 0)
        XCTAssertEqual(timing.count, 0)
        for _ in 0..<60 { timing.record(seconds: 1.0/60) }
        XCTAssertEqual(timing.count, 60)
        XCTAssertEqual(timing.averageFPS, 60, accuracy: 0.001)
        XCTAssertEqual(timing.p95UpperMilliseconds, 17)
    }

    func testSessionSeparatesStartupWithoutHidingLaterStalls() {
        var session = SessionFrameTiming()
        session.record(seconds:2.5)
        for _ in 0..<60 { session.record(seconds:1.0/60) }
        session.record(seconds:0.25)
        XCTAssertEqual(session.startup.count,1)
        XCTAssertEqual(session.startup.maximumMilliseconds,2500,accuracy:0.001)
        XCTAssertEqual(session.steady.count,61)
        XCTAssertEqual(session.steady.maximumMilliseconds,250,accuracy:0.001)
        XCTAssertEqual(session.total.count,62)
        XCTAssertEqual(session.total.seconds,3.75,accuracy:0.001)
        XCTAssertLessThan(session.steady.averageFPS,60)
    }

    func testSteadyStallAfterExactlyOneSecondAt120HzIsNotClassifiedAsStartup() {
        for rate in [120, 144] {
            var s = SessionFrameTiming()
            for _ in 0..<rate { s.record(seconds: 1.0 / Double(rate)) }
            s.record(seconds: 0.25)
            XCTAssertEqual(s.startup.count, rate)
            XCTAssertEqual(s.steady.count, 1)
            XCTAssertEqual(s.steady.maximumMilliseconds, 250)
            XCTAssertEqual(s.steady.gapsOver50Milliseconds, 1)
            XCTAssertEqual(s.total.count, rate + 1)
        }
    }

    func testGenuineIntervalCrossingOneSecondStillBelongsToStartup() {
        var s = SessionFrameTiming()
        s.record(seconds: 0.999)
        s.record(seconds: 0.25)
        s.record(seconds: 0.017)
        XCTAssertEqual(s.startup.count, 2)
        XCTAssertEqual(s.steady.count, 1)
        XCTAssertEqual(s.steady.maximumMilliseconds, 17)
    }

    func testRareLongOutlierDoesNotReplaceTailPercentile() {
        var timing = FrameTiming()
        for _ in 0..<94 { timing.record(seconds: 0.016) }
        for _ in 0..<5 { timing.record(seconds: 0.75) }
        timing.record(seconds: 12)

        XCTAssertEqual(timing.count, 100)
        XCTAssertEqual(timing.p95UpperMilliseconds, 750)
        XCTAssertEqual(timing.maximumMilliseconds, 12_000)
    }

    func testPercentileBoundsAcrossHistogramTiers() {
        for (interval, upper) in [(0.0001, 1), (0.100, 100), (0.1001, 101),
                                  (0.999, 999), (1.001, 1001), (10.001, 10001),
                                  (60, 60000)] {
            var timing = FrameTiming()
            timing.record(seconds: interval)
            XCTAssertEqual(timing.p95UpperMilliseconds, upper)
        }
        for (interval, upper) in [(0.1001, 110), (1.001, 1100), (10.001, 11000)] {
            var timing = FrameTiming()
            for _ in 0..<95 { timing.record(seconds: interval) }
            for _ in 0..<5 { timing.record(seconds: 60) }
            XCTAssertEqual(timing.p95UpperMilliseconds, upper)
            XCTAssertEqual(timing.maximumMilliseconds, 60_000)
        }
    }

    func testLongCallbackDelayIsNotSilentlyDiscarded() {
        var session = SessionFrameTiming()
        session.record(seconds: 1)
        for _ in 0..<94 { session.record(seconds: 0.016) }
        for _ in 0..<5 { session.record(seconds: 65.25) }
        session.record(seconds: 72)
        XCTAssertEqual(session.startup.count, 1)
        XCTAssertEqual(session.steady.count, 100)
        XCTAssertEqual(session.steady.p95UpperMilliseconds, 72_000)
        XCTAssertEqual(session.steady.maximumMilliseconds, 72_000, accuracy: 0.001)
        XCTAssertEqual(session.total.seconds, 400.754, accuracy: 0.001)
        XCTAssertLessThan(session.steady.averageFPS, 1)

        // Reject intervals whose millisecond representation cannot be reported.
        session.record(seconds: .greatestFiniteMagnitude)
        XCTAssertEqual(session.total.count, 101)
    }

    func testRareSteadyGapsAreCountedEvenWithNormalP95() {
        var session = SessionFrameTiming()
        session.record(seconds: 1.1)
        for _ in 0..<96 { session.record(seconds: 0.016) }
        session.record(seconds: 0.0499)
        session.record(seconds: 0.0500)
        session.record(seconds: 0.0501)
        session.record(seconds: 75)
        session.record(seconds: .infinity)
        XCTAssertEqual(session.steady.count, 100)
        XCTAssertEqual(session.steady.p95UpperMilliseconds, 16)
        XCTAssertEqual(session.steady.gapsOver50Milliseconds, 2)
        XCTAssertEqual(session.startup.gapsOver50Milliseconds, 1)
        XCTAssertEqual(session.total.gapsOver50Milliseconds, 3)
        XCTAssertEqual(FrameTiming().gapsOver50Milliseconds, 0)
    }

    func testSlowFramesRemainVisible() {
        var timing = FrameTiming()
        for _ in 0..<94 { timing.record(seconds: 0.016) }
        for _ in 0..<6 { timing.record(seconds: 0.060) }
        XCTAssertEqual(timing.p95UpperMilliseconds, 60)
        XCTAssertLessThan(timing.averageFPS, 60)
        timing = FrameTiming()
        timing.record(seconds: 0.73)
        XCTAssertEqual(timing.p95UpperMilliseconds,730)
    }
}
