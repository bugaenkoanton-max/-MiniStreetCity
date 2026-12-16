import XCTest
@testable import GameCore

final class StreetWheelSteeringResetTests: XCTestCase {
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
    }

}
