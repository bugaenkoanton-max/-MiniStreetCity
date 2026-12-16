import XCTest
@testable import GameCore

final class PickupAltitudeTests: XCTestCase {
    func testHelicopterLeavesStreetPickupInPlaceUntilBackNearGround() throws {
        var game = GameState(bossMissionEnabled: true, bossStart: [78, 80])
        game.pickups = []
        let pad = game.vehicle(.helicopter).position
        game.player.position = pad + [2.8, 0]
        _ = game.update(deltaTime: 1.0 / 60, movement: .zero, cameraYaw: 0, interact: true)
        XCTAssertEqual(game.drivenVehicle, .helicopter)

        // Rotate and climb above the same plot, using normal flight input.
        for _ in 0..<140 {
            _ = game.update(deltaTime: 1.0 / 60, movement: [1, 0], cameraYaw: 0)
        }
        XCTAssertGreaterThan(game.vehicle(.helicopter).altitude, 7)
        XCTAssertEqual(game.vehicle(.helicopter).position, pad)
        game.pickups = [.init(id: 900, position: pad, amount: 25)]

        for _ in 0..<8 {
            let events = game.update(deltaTime: 1.0 / 60, movement: [1, 0], cameraYaw: 0)
            XCTAssertFalse(events.contains(.collected(amount: 25)))
        }
        XCTAssertEqual(game.pickups.map(\.id), [900])
        XCTAssertEqual(game.money, 0)

        var collectionAltitudes: [Float] = []
        for _ in 0..<360 {
            let events = game.update(deltaTime: 1.0 / 60, movement: .zero, cameraYaw: 0)
            if events.contains(.collected(amount: 25)) {
                collectionAltitudes.append(game.vehicle(.helicopter).altitude)
            }
        }
        XCTAssertEqual(collectionAltitudes.count, 1)
        XCTAssertLessThan(try XCTUnwrap(collectionAltitudes.first), 3)
        XCTAssertTrue(game.pickups.isEmpty)
        XCTAssertEqual(game.money, 25)
        XCTAssertEqual(game.vehicle(.helicopter).altitude, 0, accuracy: 0.01)
    }
}
