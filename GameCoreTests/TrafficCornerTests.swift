import XCTest
@testable import GameCore

final class TrafficCornerTests: XCTestCase {
    func testCruisingCarsFollowRoundedTurnsWithoutSlidingSideways() throws {
        let layout = CityLayout.downtown
        let movingCars: [VehicleID] = [.ferrari, .gelandewagen, .lada, .zhiguli, .bentley]
        for id in movingCars {
            let initial = try XCTUnwrap(Traffic.initialFleet[id])
            var fleet = [id: initial]
            var traffic = Traffic(roundTurns: true)
            var minAlignment: Float = 1
            var maxTurn: Float = 0
            var travel: Float = 0
            var previousDirection: SIMD2<Float>?
            for _ in 0..<2900 {
                let previous = try XCTUnwrap(fleet[id])
                traffic.update(fleet: &fleet, layout: layout, player: [0,-84], deltaTime: 1.0 / 60)
                let car = try XCTUnwrap(fleet[id])
                let displacement = car.position - previous.position
                let step = length(displacement)
                travel += step
                if step <= 0.02 { continue }
                let direction = displacement / step
                minAlignment = min(minAlignment, dot(direction, forward(car.yaw)))
                if let previousDirection {
                    let change = acos(max(-1, min(1,dot(direction,previousDirection))))
                    maxTurn = max(maxTurn, change)
                }
                previousDirection = direction
                XCTAssertTrue(layout.isClear(at: car.position, radius: GameState.carRadius))
            }
            XCTAssertGreaterThan(travel, 100, "\(id) must continue through its route")
            XCTAssertGreaterThan(minAlignment, 0.78, "\(id) should not slide across the lane")
            XCTAssertGreaterThan(maxTurn, 0.06, "\(id) should not just drive straight")
            XCTAssertLessThan(maxTurn, 0.64, "\(id) should not snap to a right-angle direction")
        }
    }

    func testTrafficSharesIntersectionsAndCanStillPullOverInsideATurn() throws {
        var traffic = Traffic(roundTurns: true)
        var fleet = Traffic.initialFleet
        let movingCars: [VehicleID] = [.ferrari, .gelandewagen, .lada, .zhiguli, .bentley]
        for _ in 0..<1800 {
            traffic.update(fleet: &fleet, layout: .downtown, player: [0,-84], deltaTime: 1.0 / 60)
            for (index, id) in movingCars.enumerated() {
                let first = try XCTUnwrap(fleet[id])
                for other in movingCars.dropFirst(index + 1) {
                    let second = try XCTUnwrap(fleet[other])
                    XCTAssertGreaterThanOrEqual(length(second.position - first.position),
                                                GameState.carRadius * 2 - 0.0002)
                }
            }
        }

        traffic = Traffic(roundTurns: true)
        fleet = [.ferrari: try XCTUnwrap(Traffic.initialFleet[.ferrari])]
        var started = false
        for _ in 0..<600 {
            traffic.update(fleet: &fleet, layout: .downtown, player: [0,-84], deltaTime: 1.0 / 60)
            let car = try XCTUnwrap(fleet[.ferrari])
            if car.position.x > -2.52, car.position.x < -1.5, car.position.y < 39.32 {
                traffic.requestStop(.ferrari, vehicle: car, layout: .downtown)
                started = true
                break
            }
        }
        XCTAssertTrue(started, "the route has a rounded corner to stop within")
        for _ in 0..<180 {
            traffic.update(fleet: &fleet, layout: .downtown, player: [0,-84], deltaTime: 1.0 / 60)
        }
        XCTAssertFalse(traffic.isCruising(.ferrari))
        XCTAssertEqual(try XCTUnwrap(fleet[.ferrari]).speed, 0)
    }

}
