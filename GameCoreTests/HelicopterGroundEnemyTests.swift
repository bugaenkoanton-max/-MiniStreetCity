import XCTest
@testable import GameCore

final class HelicopterGroundEnemyTests: XCTestCase {
    func testLandingWaitsWhenRobotIsInTheLandingEnvelope() {
        var game = GameState()
        game.enemies = []
        let pad = game.vehicle(.helicopter).position
        let tick: Float = 1.0 / 60
        game.player.position = pad + [2.8, 0]
        game.update(deltaTime: tick, movement: .zero, cameraYaw: 0, interact: true)
        XCTAssertEqual(game.drivenVehicle, .helicopter)
        for _ in 0..<140 {
            game.update(deltaTime: tick, movement: [1, 0], cameraYaw: 0)
        }
        XCTAssertGreaterThan(game.vehicle(.helicopter).altitude, 7)
        // A robot exactly below the aircraft cannot move away while it is airborne.
        game.enemies = [EnemyState(id: 90, position: pad)]
        for _ in 0..<270 {
            game.update(deltaTime: tick, movement: .zero, cameraYaw: 0)
        }
        XCTAssertGreaterThanOrEqual(game.vehicle(.helicopter).altitude, 3)
        XCTAssertFalse(game.canExitCar)
        XCTAssertEqual(game.enemies.first?.position, pad)

        game.enemies = []
        for _ in 0..<330 {
            game.update(deltaTime: tick, movement: .zero, cameraYaw: 0)
        }
        XCTAssertEqual(game.vehicle(.helicopter).altitude, 0)
        XCTAssertTrue(game.canExitCar)
    }

    func testStreetRobotCannotStrikeWhileHelicopterIsAboveRoad() {
        var game = GameState()
        game.enemies = []
        let pad = game.vehicle(.helicopter).position
        let tick: Float = 1.0 / 60
        game.player.position = pad + [2.8, 0]
        game.update(deltaTime: tick, movement: .zero, cameraYaw: 0, interact: true)
        XCTAssertEqual(game.drivenVehicle, .helicopter)
        for _ in 0..<140 {
            game.update(deltaTime: tick, movement: [1, 0], cameraYaw: 0)
        }
        XCTAssertGreaterThan(game.vehicle(.helicopter).altitude, 7)
        XCTAssertEqual(game.player.position, pad)

        let robot = EnemyState(id: 90, position: pad + [2.55, 0])
        game.enemies = [robot]
        let before = game.player.health
        let airborne = game.update(deltaTime: tick, movement: [1, 0], cameraYaw: 0)
        XCTAssertFalse(airborne.contains(.damaged(amount: 9)))
        XCTAssertEqual(game.player.health, before)

        game.enemies = []
        for _ in 0..<330 {
            game.update(deltaTime: tick, movement: .zero, cameraYaw: 0)
        }
        XCTAssertEqual(game.vehicle(.helicopter).altitude, 0)
        game.enemies = [robot]
        let grounded = game.update(deltaTime: tick, movement: .zero, cameraYaw: 0)
        XCTAssertTrue(grounded.contains(.damaged(amount: 9)))
    }
}
