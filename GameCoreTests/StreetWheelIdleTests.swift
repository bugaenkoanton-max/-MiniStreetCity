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
