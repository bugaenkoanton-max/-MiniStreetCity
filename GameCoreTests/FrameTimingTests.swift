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
        XCTAssertEqual(timing.p95UpperMilliseconds, 16.7)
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

    func testStallAfterOneSecondBelongsToSteadyFrames() {
        for hz in [30, 60, 120] {
            var session = SessionFrameTiming()
            for _ in 0..<hz { session.record(seconds: 1 / Double(hz)) }
            session.record(seconds: 0.25)
            XCTAssertEqual(session.startup.count, hz, "\(hz) Hz")
            XCTAssertEqual(session.steady.maximumMilliseconds, 250, "\(hz) Hz")
            XCTAssertEqual(session.total.count, hz + 1)
        }
    }

    func testIntervalStartingJustBeforeOneSecondStaysInStartup() {
        var session = SessionFrameTiming()
        session.record(seconds: Double(1).nextDown)
        session.record(seconds: 0.25)
        XCTAssertEqual(session.startup.count, 2)
        XCTAssertEqual(session.steady.count, 0)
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

extension FrameTimingTests {
    func testTailSeparatesAStableSixtyHertzFrameFromAMissedBudget() {
        var smooth = FrameTiming()
        var delayed = FrameTiming()
        for _ in 0..<120 {
            smooth.record(seconds: 1.0 / 60)
            delayed.record(seconds: 0.019)
        }
        XCTAssertEqual(smooth.p95UpperMilliseconds, 16.7)
        XCTAssertEqual(delayed.p95UpperMilliseconds, 19)
        XCTAssertGreaterThan(delayed.p95UpperMilliseconds, smooth.p95UpperMilliseconds)
    }
}
