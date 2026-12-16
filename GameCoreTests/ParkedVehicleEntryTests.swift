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

    func testBoardingChecksTheApproachForOtherParkedVehiclesToo() {
        for gap: Float in [2.20, 2.35] {
            var s = GameState()
            let parked = s.vehicle(.monsterJeep).position
            s.player.position = parked - [3.5, 0]
            s.enemies = [EnemyState(id: 0, position: .zero)]
            s.ferrari.position = parked + [-0.69, gap]
            XCTAssertGreaterThan(length(s.ferrari.position - s.player.position), 3.5)
            let expected: VehicleID? = gap < GameState.carRadius + GameState.playerRadius ? nil : .monsterJeep
            XCTAssertEqual(s.nearbyVehicle, expected)
            s.update(deltaTime: 0.01, movement: .zero, cameraYaw: 0, interact: true)
            XCTAssertEqual(s.drivenVehicle, expected)
        }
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
