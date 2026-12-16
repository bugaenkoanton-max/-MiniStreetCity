import XCTest
@testable import GameCore

final class TrafficPathYieldTests: XCTestCase {
    func testDriverYieldsOnActualRouteBeforeVisualHeadingCatchesUp() throws {
        do {
            var traffic = Traffic()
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

extension TrafficPathYieldTests {
    func testBorrowedCrowdCoordinatesMatchOwnedPositionsThroughoutCurbStop() throws {
        let layout = CityLayout.downtown
        let start = try XCTUnwrap(Traffic.initialFleet[.ferrari])
        for rounded in [false, true] {
            var borrowed = Traffic(roundTurns: rounded)
            var owned = Traffic(roundTurns: rounded)
            var borrowedFleet = Traffic.initialFleet
            var ownedFleet = borrowedFleet
            for frame in 0..<420 {
                if frame == 90 {
                    borrowed.requestStop(.ferrari, vehicle: try XCTUnwrap(borrowedFleet[.ferrari]), layout: layout)
                    owned.requestStop(.ferrari, vehicle: try XCTUnwrap(ownedFleet[.ferrari]), layout: layout)
                }
                let crowd: [PedestrianState] = (90..<130).contains(frame)
                    ? (0..<20).map { index in
                        let offset = index == 0
                            ? SIMD2<Float>(0, 7 + Float(frame - 90) * 0.025)
                            : SIMD2<Float>(Float(index), -30)
                        return PedestrianState(id: index, position: start.position + offset)
                    } : []
                borrowed.update(fleet: &borrowedFleet, layout: layout, player: [88, 88],
                                deltaTime: 1 / 60, crowd: crowd)
                owned.update(fleet: &ownedFleet, layout: layout, player: [88, 88],
                             deltaTime: 1 / 60, pedestrians: crowd.map(\.position))
                for vehicle in VehicleID.allCases {
                    XCTAssertEqual(borrowedFleet[vehicle]?.position, ownedFleet[vehicle]?.position)
                    XCTAssertEqual(borrowedFleet[vehicle]?.speed, ownedFleet[vehicle]?.speed)
                    XCTAssertEqual(borrowedFleet[vehicle]?.yaw, ownedFleet[vehicle]?.yaw)
                    XCTAssertEqual(borrowed.isCruising(vehicle), owned.isCruising(vehicle))
                }
            }
        }
    }
}
