import XCTest
@testable import GameCore

final class TrafficPathYieldTests: XCTestCase {
    func testDriverYieldsOnActualRouteBeforeVisualHeadingCatchesUp() throws {
        for roundTurns in [false, true] {
            var traffic = Traffic(roundTurns: roundTurns)
            var car = try XCTUnwrap(Traffic.initialFleet[.ferrari])
            car.speed = 0
            car.yaw = 0 // Still faces down the lane; the next route point is up the lane.
            let crossing = car.position + SIMD2<Float>(0, 4.5)
            var fleet = [VehicleID.ferrari: car]
            for _ in 0..<12 {
                traffic.update(fleet: &fleet, layout: .downtown, player: [90, 90],
                               deltaTime: 1.0 / 60, pedestrians: [crossing])
            }
            let yielded = try XCTUnwrap(fleet[.ferrari])
            XCTAssertEqual(yielded.position, car.position)
            XCTAssertEqual(yielded.yaw, car.yaw)
            XCTAssertEqual(yielded.speed, 0)
            traffic.update(fleet: &fleet, layout: .downtown, player: [90, 90],
                           deltaTime: 1.0 / 60, pedestrians: [crossing + SIMD2<Float>(3, 0)])
            let moving = try XCTUnwrap(fleet[.ferrari])
            XCTAssertGreaterThan(moving.position.y, yielded.position.y)
            XCTAssertGreaterThan(moving.speed, 0)
        }
    }
}
