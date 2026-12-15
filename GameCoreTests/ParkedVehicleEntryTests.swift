import XCTest
@testable import GameCore

final class ParkedVehicleEntryTests: XCTestCase {
    private func state(neighborX: Float) -> GameState {
        var state = GameState()
        state.enemies = []
        state.car.position = [0, 29]
        state.car.yaw = 0
        state.player.position = [0, 25.57]
        // Outside the selection radius, but close enough to clip the player
        // halfway along the route to the parked city car.
        state.ferrari.position = [neighborX, 28.37]
        return state
    }

    func testNeighboringCarBlocksBoardingOnlyWhenItCutsTheApproach() {
        var blocked = state(neighborX: 2.23)
        XCTAssertGreaterThan(length(blocked.ferrari.position - blocked.player.position), 3.5)
        XCTAssertNil(blocked.nearbyVehicle)
        blocked.update(deltaTime: 0.01, movement: .zero, cameraYaw: 0, interact: true)
        XCTAssertNil(blocked.drivenVehicle)

        var clear = state(neighborX: 2.31)
        XCTAssertEqual(clear.nearbyVehicle, .cityCar)
        clear.update(deltaTime: 0.01, movement: .zero, cameraYaw: 0, interact: true)
        XCTAssertEqual(clear.drivenVehicle, .cityCar)
    }
}
