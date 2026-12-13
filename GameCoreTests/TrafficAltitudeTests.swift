import XCTest
@testable import GameCore

final class TrafficAltitudeTests: XCTestCase {
    private let driverFarAway = SIMD2<Float>(0, -84)
    private let crossing = SIMD2<Float>(-2.65, 17)
    private let layout = CityLayout.downtown

    private func run(helicopterAltitude: Float, player: SIMD2<Float>, playerVehicle: VehicleID? = nil,
                     in traffic: inout Traffic, fleet: inout [VehicleID: CarState]) {
        fleet[.helicopter] = CarState(position: crossing, altitude: helicopterAltitude)
        for _ in 0..<90 {
            traffic.update(fleet: &fleet, layout: layout, player: player, deltaTime: 1.0 / 60,
                           playerVehicle: playerVehicle)
        }
    }

    private func ferrariFleet() throws -> [VehicleID: CarState] {
        [.ferrari: try XCTUnwrap(Traffic.initialFleet[.ferrari])]
    }

    func testRoadTrafficDoesNotStopAtAirborneVehicleProjection() throws {
        var traffic = Traffic()
        var fleet = try ferrariFleet()
        run(helicopterAltitude: 8, player: driverFarAway, in: &traffic, fleet: &fleet)
        let ferrari = try XCTUnwrap(fleet[.ferrari])
        XCTAssertGreaterThan(ferrari.position.y, crossing.y)
        XCTAssertGreaterThan(ferrari.speed, 4)
    }

    func testPilotAboveRoadDoesNotBrakeCarsButGroundPlayerDoes() throws {
        var airTraffic = Traffic()
        var airFleet = try ferrariFleet()
        // The pilot crosses the real route with the helicopter at its 3 m ground threshold.
        run(helicopterAltitude: 3, player: crossing, playerVehicle: .helicopter,
            in: &airTraffic, fleet: &airFleet)
        let airbornePass = try XCTUnwrap(airFleet[.ferrari])
        XCTAssertGreaterThan(airbornePass.position.y, crossing.y)
        XCTAssertGreaterThan(airbornePass.speed, 4)

        var footTraffic = Traffic()
        var footFleet = try ferrariFleet()
        run(helicopterAltitude: 8, player: crossing, in: &footTraffic, fleet: &footFleet)
        XCTAssertLessThan(try XCTUnwrap(footFleet[.ferrari]).position.y, crossing.y)
    }

    func testRoadTrafficStillStopsForLandedAndLowHoveringHelicopter() throws {
        for altitude: Float in [0, 2.9] {
            var traffic = Traffic()
            var fleet = try ferrariFleet()
            run(helicopterAltitude: altitude, player: driverFarAway, in: &traffic, fleet: &fleet)
            XCTAssertLessThan(try XCTUnwrap(fleet[.ferrari]).position.y, crossing.y)
        }
    }
}
