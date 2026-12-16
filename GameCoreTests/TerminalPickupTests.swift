import XCTest
@testable import GameCore

final class TerminalPickupTests: XCTestCase {
    func testTimeoutDoesNotCollectCashInTheLosingStep() {
        var game = GameState(bossMissionEnabled: true, bossDuration: 0.01)
        game.pickups = [PickupState(id: 99, position: game.player.position, amount: 25)]

        _ = game.update(deltaTime: 0.02, movement: .zero, cameraYaw: 0)

        XCTAssertEqual(game.bossMission?.outcome, .lostTime)
        XCTAssertEqual(game.money, 0)
        XCTAssertEqual(game.pickups.map(\.id), [99])
    }

    func testActiveMissionStillCollectsNearbyCash() {
        var game = GameState(bossMissionEnabled: true)
        game.pickups = [PickupState(id: 99, position: game.player.position, amount: 25)]

        _ = game.update(deltaTime: 0.02, movement: .zero, cameraYaw: 0)

        XCTAssertEqual(game.bossMission?.outcome, .playing)
        XCTAssertEqual(game.money, 25)
        XCTAssertTrue(game.pickups.isEmpty)
    }

    func testLastPickupStillWinsTheLegacyMode() {
        var game = GameState()
        game.enemies = []
        game.pickups = [PickupState(id: 99, position: game.player.position, amount: 25)]

        _ = game.update(deltaTime: 0.1, movement: .zero, cameraYaw: 0)

        XCTAssertTrue(game.isVictory)
        XCTAssertEqual(game.money, 25)
    }
}
