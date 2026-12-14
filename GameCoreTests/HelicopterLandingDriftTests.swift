import XCTest
@testable import GameCore

final class HelicopterLandingDriftTests: XCTestCase {
    func testDescentCannotTouchDownAfterDriftingIntoBlockedLandingArea() {
        let start = SIMD2<Float>(0, -84)
        let helicopter = CarState(position: start, speed: 1.3, altitude: 0.02, verticalSpeed: -3)
        let direction = forward(helicopter.yaw)
        let blocker = start + direction * (HelicopterFlight.clearanceRadius + 0.005)
        let clear: (SIMD2<Float>) -> Bool = { length($0 - blocker) >= HelicopterFlight.clearanceRadius }
        for input in [SIMD2<Float>.zero, SIMD2<Float>(0.5, 0)] {
            let clearLanding = GameState.advanceHelicopter(helicopter, input: input, delta: 1 / 60,
                                                            layout: .downtown, landingClear: { _ in true })
            XCTAssertNotEqual(clearLanding.position, start)
            XCTAssertEqual(clearLanding.altitude, 0)
            XCTAssertTrue(clear(start))
            XCTAssertFalse(clear(clearLanding.position))

            let blockedLanding = GameState.advanceHelicopter(helicopter, input: input, delta: 1 / 60,
                                                              layout: .downtown, landingClear: clear)
            XCTAssertGreaterThan(blockedLanding.altitude, 0, "input: \(input)")
        }
    }
}
