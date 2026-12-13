import XCTest
@testable import GameCore

final class TrafficRouteEnduranceTests: XCTestCase {
    func testBackgroundTrafficKeepsCirculatingWithPedestriansForTwoAndAHalfMinutes() {
        var game = GameState(bossMissionEnabled: true, bossStart: [78, 80])
        game.player.position = [0, -84]
        let cars: [VehicleID] = [.ferrari, .gelandewagen, .lada, .zhiguli, .bentley]
        let dt: Float = 1.0 / 60
        var distance = Array(repeating: Float.zero, count: cars.count)
        var stationary = Array(repeating: 0, count: cars.count)
        var longestStop = stationary
        XCTAssertFalse(game.pedestrians.isEmpty)

        for _ in 0..<9000 {
            let previous = cars.map { game.vehicle($0).position }
            game.update(deltaTime: dt, movement: .zero, cameraYaw: 0)
            for (index, id) in cars.enumerated() {
                let step = length(game.vehicle(id).position - previous[index])
                distance[index] += step
                stationary[index] = step < 0.001 ? stationary[index] + 1 : 0
                longestStop[index] = max(longestStop[index], stationary[index])
            }
        }

        XCTAssertFalse(game.isGameOver)
        for (index, id) in cars.enumerated() {
            XCTAssertTrue(game.isVehicleCruising(id), "\(id)")
            // More than two laps of the longest route; ordinary yield stops remain valid.
            XCTAssertGreaterThan(distance[index], 360, "\(id) must continue circulating")
            XCTAssertLessThan(longestStop[index], 8 * 60, "\(id) did not resume after yielding")
        }
    }
}
