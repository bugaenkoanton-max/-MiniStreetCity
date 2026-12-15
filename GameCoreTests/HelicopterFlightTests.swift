import XCTest
@testable import GameCore

final class HelicopterFlightTests: XCTestCase {
    private let layout = CityLayout.downtown
    func testTakeoffAndLandingAreGradual() {
        var state = CarState(position: SIMD2(0, -84))
        state = HelicopterFlight.advance(state, input: SIMD2(0, 1), delta: 0.1, layout: layout, landingClear: true)
        XCTAssertGreaterThan(state.altitude, 0)
        XCTAssertLessThan(state.altitude, 0.2)
        XCTAssertLessThan(state.speed, 2)
        for _ in 0..<15 {
            state = HelicopterFlight.advance(state, input: SIMD2(0, 1), delta: 0.1, layout: layout, landingClear: true)
        }
        XCTAssertGreaterThan(state.altitude, 4)
        for _ in 0..<80 {
            state = HelicopterFlight.advance(state, input: .zero, delta: 0.1, layout: layout, landingClear: true)
        }
        XCTAssertEqual(state.altitude, 0, accuracy: 0.01)
        XCTAssertEqual(state.speed, 0, accuracy: 0.01)
    }
    func testRoofClearanceAndBlockedLanding() {
        let lot = layout.buildings[0]
        let floor = HelicopterFlight.minimumAltitude(at: lot.position, layout: layout)
        XCTAssertGreaterThan(floor, lot.height)
        var state = CarState(position: lot.position, altitude: floor + 1)
        for _ in 0..<80 {
            state = HelicopterFlight.advance(state, input: .zero, delta: 0.1, layout: layout, landingClear: false)
        }
        XCTAssertGreaterThanOrEqual(state.altitude, floor)
        XCTAssertFalse(state.altitude.isNaN)
        var hover = CarState(position: SIMD2(0, -84), altitude: 5)
        for _ in 0..<30 {
            hover = HelicopterFlight.advance(hover, input: .zero, delta: 0.1, layout: layout, landingClear: false)
        }
        XCTAssertEqual(hover.altitude, 5, accuracy: 0.01)
    }
    func testSteeringDuringDescentDoesNotTouchDownOnBlockedPad() {
        let descending = CarState(position: SIMD2(0, -84), altitude: 0.04, verticalSpeed: -4)
        let steering = SIMD2<Float>(0.5, 0)
        let safe = HelicopterFlight.advance(descending, input: steering, delta: 1.0 / 60,
                                            layout: layout, landingClear: false)
        XCTAssertEqual(safe.altitude, descending.altitude)
        XCTAssertEqual(safe.verticalSpeed, 0)
        let climbing = HelicopterFlight.advance(safe, input: steering, delta: 1.0 / 60,
                                                layout: layout, landingClear: false)
        XCTAssertGreaterThan(climbing.altitude, safe.altitude)
        let clear = HelicopterFlight.advance(descending, input: steering, delta: 1.0 / 60,
                                             layout: layout, landingClear: true)
        XCTAssertEqual(clear.altitude, 0)
    }

    func testLowFlightCannotClipRoundedRoofCornerBetweenClearEndpoints() {
        let lot = BuildingLot(position: [0, 0], size: [12, 12], height: 8, style: 0)
        let isolated = CityLayout(halfExtent: 50, roadCenters: [0], roadWidth: 10, buildings: [lot])
        let corner = lot.position + lot.size / 2
        let bisector = SIMD2<Float>(repeating: 1 / sqrt(2))
        let midpoint = corner + bisector * (HelicopterFlight.clearanceRadius - 0.003)
        let start = midpoint - forward(.pi / 4) * 0.2
        let end = midpoint + forward(.pi / 4) * 0.2
        XCTAssertEqual(HelicopterFlight.minimumAltitude(at: start, layout: isolated), 0)
        XCTAssertEqual(HelicopterFlight.minimumAltitude(at: end, layout: isolated), 0)
        let roof = HelicopterFlight.minimumAltitude(at: midpoint, layout: isolated)
        XCTAssertGreaterThan(roof, lot.height)

        let low = CarState(position: start, yaw: .pi / 4, speed: 24, altitude: 4)
        let high = CarState(position: start, yaw: .pi / 4, speed: 24, altitude: roof + 1)
        let dt: Float = 1 / 60
        let lowNext = HelicopterFlight.advance(low, input: [0, 1], delta: dt, layout: isolated, landingClear: false)
        let highNext = HelicopterFlight.advance(high, input: [0, 1], delta: dt, layout: isolated, landingClear: false)
        XCTAssertEqual(lowNext.position, start)
        XCTAssertEqual(lowNext.speed, 0)
        XCTAssertEqual(highNext.position.x, end.x, accuracy: 0.0001)
        XCTAssertEqual(highNext.position.y, end.y, accuracy: 0.0001)
    }

    func testLowFlightCannotEnterBuilding() {
        let lot = layout.buildings[0]
        let z = lot.position.y + lot.size.y / 2 + HelicopterFlight.clearanceRadius + 0.05
        let state = CarState(position: SIMD2(lot.position.x, z), speed: 15)
        let next = HelicopterFlight.advance(state, input: SIMD2(0,1), delta: 0.1, layout: layout, landingClear: true)
        XCTAssertEqual(next.position, state.position)
        XCTAssertEqual(next.speed, 0)
    }
}
