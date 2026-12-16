import XCTest
@testable import GameCore

final class PickupVisibilityTests: XCTestCase {
    func testPlayerCannotCollectAcrossStandingCorner() throws {
        var game = GameState()
        game.enemies = []
        let lot = try XCTUnwrap(game.layout.buildings.first)
        let corner = lot.position - lot.size / 2
        let position = corner + [-0.43, 0.53]
        let cash = corner + [0.50, -0.35]
        let offset = cash - position
        let distance = length(offset)
        XCTAssertLessThan(distance, 1.3)
        XCTAssertTrue(game.layout.isClear(at: position, radius: GameState.playerRadius))
        XCTAssertTrue(game.layout.isClear(at: cash, radius: 0.1))
        XCTAssertLessThan(game.layout.clearDistance(from: position, direction: offset, maximum: distance), distance)
        game.player.position = position
        game.pickups = [.init(id: 90, position: cash, amount: 25)]

        let blocked = game.update(deltaTime: 0.01, movement: .zero, cameraYaw: 0)
        XCTAssertFalse(blocked.contains(.collected(amount: 25)))
        XCTAssertEqual(game.pickups.map(\.id), [90])
        XCTAssertEqual(game.money, 0)
        guard game.money == 0 else { return }

        game.player.position = corner + [0.5, -0.7]
        let clear = game.update(deltaTime: 0.01, movement: .zero, cameraYaw: 0)
        XCTAssertTrue(clear.contains(.collected(amount: 25)))
        XCTAssertEqual(game.money, 25)
        XCTAssertTrue(game.pickups.isEmpty)
    }
}
