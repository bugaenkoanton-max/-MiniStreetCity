import XCTest
@testable import GameCore

final class TrafficStationaryHeadingTests: XCTestCase {
    func testStoppedCarKeepsHeadingUntilItMovesAgain() throws {
        for roundTurns in [false, true] {
            var traffic = Traffic(roundTurns: roundTurns)
            var car = try XCTUnwrap(Traffic.initialFleet[.ferrari])
            car.speed = 0
            car.yaw = .pi - 0.3
            let pedestrian = car.position + forward(car.yaw) * 4.5
            var fleet = [VehicleID.ferrari: car]
            for _ in 0..<12 {
                traffic.update(fleet: &fleet, layout: .downtown, player: SIMD2(90, 90),
                               deltaTime: 1.0 / 60, pedestrians: [pedestrian])
            }
            let stopped = try XCTUnwrap(fleet[.ferrari])
            XCTAssertEqual(stopped.position, car.position)
            XCTAssertEqual(stopped.speed, 0)
            XCTAssertEqual(stopped.yaw, car.yaw, accuracy: 0.0001)
            traffic.update(fleet: &fleet, layout: .downtown, player: SIMD2(90, 90),
                           deltaTime: 1.0 / 60)
            let moving = try XCTUnwrap(fleet[.ferrari])
            XCTAssertGreaterThan(moving.speed, 0)
            XCTAssertNotEqual(moving.position, stopped.position)
            XCTAssertGreaterThan(moving.yaw, stopped.yaw)
        }
    }
}
