import XCTest
@testable import GameCore

final class StreetWheelIdleTests: XCTestCase {
    func testParkedWheelsSkipOnlyAnUnchangedPoseAndSteeringSource() {
        var parked = CarState(position: [4, 8], yaw: 0.5)
        parked.steeringAngle = 0.13
        func needs(_ current: CarState, from previous: CarState? = nil, driverChanged: Bool = false) -> Bool {
            VehicleVisualMotion.needsStreetWheelUpdate(previous: previous, current: current,
                                                        steeringSourceChanged: driverChanged)
        }
        XCTAssertTrue(needs(parked))
        XCTAssertFalse(needs(parked, from: parked))
        XCTAssertTrue(needs(parked, from: parked, driverChanged: true))
        var moved = parked
        moved.position += [0, 0.01]
        XCTAssertTrue(needs(moved, from: parked))
        var turned = parked
        turned.yaw += 0.01
        XCTAssertTrue(needs(turned, from: parked))
        var steered = parked
        steered.steeringAngle += 0.01
        XCTAssertTrue(needs(steered, from: parked))
        var braking = parked
        braking.speed = -0.05
        XCTAssertTrue(needs(parked, from: braking))
        XCTAssertTrue(needs(braking, from: parked))
    }

    func testFirstPoseAndPositionResetKeepTheDriversSteering() {
        let parked = CarState(position: [4, 8], yaw: 0.3, steeringAngle: -0.31)
        let moved = CarState(position: [30, 8], yaw: 0.3, steeringAngle: -0.31)
        for (prior, current) in [(nil as CarState?, parked), (parked, moved)] {
            let driver = VehicleVisualMotion.wheelMotion(previous: prior, current: current, radius: 0.4,
                                                          previousRoll: 2, usesDriverSteering: true)
            XCTAssertEqual(driver.roll, 0)
            XCTAssertEqual(driver.steering, -0.31)
            let traffic = VehicleVisualMotion.wheelMotion(previous: prior, current: current, radius: 0.4,
                                                           previousRoll: 2, usesDriverSteering: false)
            XCTAssertEqual(traffic.steering, 0)
        }
        XCTAssertFalse(VehicleVisualMotion.needsStreetWheelUpdate(previous: parked, current: parked,
                                                                  steeringSourceChanged: false))
    }

    func testRetainedParkedPoseIsTheSameAsRunningTravelCalculation() {
        let parked = CarState(position: [4, 8], yaw: 1.25, speed: 0)
        for usesDriverSteering in [true, false] {
            let roll: Float = -1.17
            let motion = VehicleVisualMotion.wheelMotion(previous: parked, current: parked, radius: 0.4,
                                                         previousRoll: roll, usesDriverSteering: usesDriverSteering)
            XCTAssertEqual(motion.roll, roll)
            XCTAssertEqual(motion.steering, 0)
        }
    }
}
