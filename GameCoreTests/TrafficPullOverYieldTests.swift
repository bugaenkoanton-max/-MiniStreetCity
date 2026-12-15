import XCTest
@testable import GameCore

final class TrafficPullOverYieldTests: XCTestCase {
    func testRequestedCurbStopSurvivesTemporaryPedestrianYield() throws {
        for roundTurns in [false, true] {
            var traffic = Traffic(roundTurns: roundTurns)
            var car = try XCTUnwrap(Traffic.initialFleet[.ferrari])
            car.speed = 0
            var fleet = [VehicleID.ferrari: car]
            traffic.requestStop(.ferrari, vehicle: car, layout: .downtown)
            let crossing = car.position + SIMD2<Float>(0, 4.2)
            for _ in 0..<9 {
                traffic.update(fleet: &fleet, layout: .downtown, player: [88, 88],
                               deltaTime: 1.0 / 60, pedestrians: [crossing])
            }
            XCTAssertEqual(fleet[.ferrari]?.position, car.position)
            XCTAssertEqual(fleet[.ferrari]?.speed, 0)
            XCTAssertTrue(traffic.isCruising(.ferrari), "The requested stop is still pending while yielding.")
            for _ in 0..<90 {
                traffic.update(fleet: &fleet, layout: .downtown, player: [88, 88],
                               deltaTime: 1.0 / 60)
            }
            let parked = try XCTUnwrap(fleet[.ferrari])
            XCTAssertLessThan(parked.position.x, car.position.x - 0.6)
            XCTAssertFalse(traffic.isCruising(.ferrari))
            XCTAssertEqual(parked.speed, 0)
        }
    }

    func testObstructedCurbStillStopsInPlaceInsteadOfWaitingForAnotherVehicle() throws {
        var traffic = Traffic(roundTurns: true)
        var car = try XCTUnwrap(Traffic.initialFleet[.ferrari])
        car.speed = 0
        let obstacle = CarState(position: car.position + SIMD2<Float>(-3.7, 0))
        var fleet = [VehicleID.ferrari: car, VehicleID.monsterJeep: obstacle]
        traffic.requestStop(.ferrari, vehicle: car, layout: .downtown)
        traffic.update(fleet: &fleet, layout: .downtown, player: [88, 88],
                       deltaTime: 1.0 / 60)
        XCTAssertFalse(traffic.isCruising(.ferrari))
        XCTAssertEqual(fleet[.ferrari]?.position, car.position)
        XCTAssertEqual(fleet[.ferrari]?.speed, 0)
    }

    func testRepeatedStopAllowsStationaryCarToParkWithoutMovingTowardPedestrian() throws {
        var traffic = Traffic(roundTurns: true)
        var car = try XCTUnwrap(Traffic.initialFleet[.ferrari])
        car.speed = 0
        var fleet = [VehicleID.ferrari: car]
        let crossing = car.position + SIMD2<Float>(0, 4.2)
        traffic.requestStop(.ferrari, vehicle: car, layout: .downtown)
        for _ in 0..<60 {
            traffic.update(fleet: &fleet, layout: .downtown, player: [88, 88],
                           deltaTime: 1.0 / 60, pedestrians: [crossing])
        }
        let waiting = try XCTUnwrap(fleet[.ferrari])
        XCTAssertTrue(traffic.isCruising(.ferrari))
        XCTAssertEqual(waiting.position, car.position)
        var moving = waiting
        moving.speed = 1
        traffic.requestStop(.ferrari, vehicle: moving, layout: .downtown)
        XCTAssertTrue(traffic.isCruising(.ferrari), "Repeat stop must not cancel a moving route.")
        traffic.requestStop(.ferrari, vehicle: waiting, layout: .downtown)
        XCTAssertFalse(traffic.isCruising(.ferrari))
        traffic.update(fleet: &fleet, layout: .downtown, player: [88, 88],
                       deltaTime: 1.0 / 60, pedestrians: [crossing])
        XCTAssertEqual(fleet[.ferrari]?.position, car.position)
        XCTAssertEqual(fleet[.ferrari]?.speed, 0)
    }
}
