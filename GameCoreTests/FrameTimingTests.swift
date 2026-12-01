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
        XCTAssertEqual(timing.p95UpperMilliseconds, 20)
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

    func testSlowFramesRemainVisible() {
        var timing = FrameTiming()
        for _ in 0..<94 { timing.record(seconds: 0.016) }
        for _ in 0..<6 { timing.record(seconds: 0.060) }
        XCTAssertEqual(timing.p95UpperMilliseconds, 65)
        XCTAssertLessThan(timing.averageFPS, 60)
        timing = FrameTiming()
        timing.record(seconds: 0.73)
        XCTAssertEqual(timing.p95UpperMilliseconds,730)
    }
}
