import XCTest
@testable import GameCore

final class HelicopterExitTests: XCTestCase {
    func testPilotCanOnlyExitAfterTouchdown() {
        var state = GameState()
        state.drivenVehicle = .helicopter
        state.player.position = state.vehicle(.helicopter).position
        state.update(deltaTime: 1.0 / 60, movement: [0, 1], cameraYaw: 0)
        let altitude = state.vehicle(.helicopter).altitude
        XCTAssertGreaterThan(altitude, 0)
        XCTAssertLessThan(altitude, 0.1)
        XCTAssertFalse(state.canExitCar)
        state.update(deltaTime: 1.0 / 60, movement: .zero, cameraYaw: 0, interact: true)
        XCTAssertEqual(state.drivenVehicle, .helicopter)
        for _ in 0..<90 {
            state.update(deltaTime: 1.0 / 60, movement: .zero, cameraYaw: 0)
        }
        XCTAssertEqual(state.vehicle(.helicopter).altitude, 0)
        XCTAssertTrue(state.canExitCar)
        state.update(deltaTime: 1.0 / 60, movement: .zero, cameraYaw: 0, interact: true)
        XCTAssertFalse(state.isDriving)
    }
}
