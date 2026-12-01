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
