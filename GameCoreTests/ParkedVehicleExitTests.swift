import XCTest
@testable import GameCore

final class ParkedVehicleExitTests: XCTestCase {
    private func state(ferrariX: Float, ferrariY: Float) -> GameState {
        var s = GameState()
        s.car.position = [0, 29]
        s.car.yaw = 0
        s.player.position = s.car.position
        s.drivenVehicle = .cityCar
        s.ferrari.position = [ferrariX, ferrariY]
        s.enemies = [EnemyState(id: 0, position: [0, 33])]
        return s
    }

    func testExitUsesOppositeDoorWhenNeighbourCrossesLeftPathButNotLandingPoint() {
        var s = state(ferrariX: -1.45, ferrariY: 31.15)
        XCTAssertTrue(s.canExitCar)
        s.update(deltaTime: 0.01, movement: .zero, cameraYaw: 0, interact: true)
        XCTAssertNil(s.drivenVehicle)
        XCTAssertEqual(s.player.position.x, 2.57, accuracy: 0.001)
    }

    func testExitStillPrefersLeftWhenNeighbourDoesNotCrossIt() {
        var s = state(ferrariX: -1.45, ferrariY: 31.30)
        XCTAssertTrue(s.canExitCar)
        s.update(deltaTime: 0.01, movement: .zero, cameraYaw: 0, interact: true)
        XCTAssertNil(s.drivenVehicle)
        XCTAssertEqual(s.player.position.x, -2.57, accuracy: 0.001)
    }
}
