import XCTest
@testable import GameCore

final class ParkedVehicleExitTests: XCTestCase {
    func testPassengerExitClearsPedestrianAtDoorAndLanding() throws {
        for offset: Float in [1.5, 2.54, 3.5] {
            var game = GameState(bossMissionEnabled: true)
            let walker = try XCTUnwrap(game.pedestrians.first)
            let center = walker.position - SIMD2<Float>(offset, 0)
            game.car.position = center
            game.car.yaw = 0
            game.player.position = center - [2.5, 0]
            let body = CityCarFootprint(center: center, yaw: 0)
            XCTAssertTrue(body.isClear(in: game.layout))
            XCTAssertFalse(body.overlaps(circleAt: walker.position, radius: PedestrianCrowd.radius))
            game.update(deltaTime: 0.01, movement: .zero, cameraYaw: 0, interact: true)
            XCTAssertEqual(game.drivenVehicle, .cityCar)
            game.update(deltaTime: 0.01, movement: .zero, cameraYaw: 0, interact: true)
            XCTAssertFalse(game.isDriving)
            for friend in game.companions {
                XCTAssertNil(friend.seat)
                XCTAssertFalse(body.overlaps(circleAt: friend.position, radius: CompanionRoute.radius))
                let path = friend.position - center
                if offset == 3.5 && friend.id == .tolik {
                    XCTAssertEqual(path.x, 2.54, accuracy: 0.001)
                    XCTAssertEqual(path.y, 0, accuracy: 0.001)
                }
                let t = max(0, min(1, dot(walker.position - center, path) / dot(path, path)))
                let gap = length(walker.position - (center + path * t))
                XCTAssertGreaterThanOrEqual(gap, CompanionRoute.radius + PedestrianCrowd.radius,
                                            "\(friend.id), passenger-side offset \(offset)")
            }
        }
    }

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

    func testTankExitUsesTheOtherSideWhenThereIsACarAlongTheExitPath() {
        for (offset, expectedX): (Float, Float) in [(2.15, -2.57), (2.30, 2.57)] {
            var s = GameState()
            let tank = s.vehicle(.tank)
            s.player.position = tank.position
            s.drivenVehicle = .tank
            s.ferrari.position = tank.position + [1.45, offset]
            s.enemies = [EnemyState(id: 0, position: .zero)]
            XCTAssertTrue(s.canExitCar)
            s.update(deltaTime: 0.01, movement: .zero, cameraYaw: 0, interact: true)
            XCTAssertNil(s.drivenVehicle)
            XCTAssertEqual(s.player.position.x - tank.position.x, expectedX, accuracy: 0.001)
        }
    }

    func testFerrariExitChecksTheCityCarFootprintAlongThePath() {
        for (gap, expectedX): (Float, Float) in [(2.72, -2.57), (2.86, 2.57)] {
            var s = GameState()
            s.ferrari.position = [0, 29]
            s.ferrari.yaw = 0
            s.ferrari.speed = 0
            s.player.position = s.ferrari.position
            s.drivenVehicle = .ferrari
            s.car.position = [1.285, 29 + gap]
            s.car.yaw = 0
            s.enemies = [EnemyState(id: 0, position: .zero)]
            XCTAssertTrue(s.canExitCar)
            s.update(deltaTime: 0.01, movement: .zero, cameraYaw: 0, interact: true)
            XCTAssertNil(s.drivenVehicle)
            XCTAssertEqual(s.player.position.x, expectedX, accuracy: 0.001)
        }
    }

    func testExitStillPrefersLeftWhenNeighbourDoesNotCrossIt() {
        var s = state(ferrariX: -1.45, ferrariY: 31.30)
        XCTAssertTrue(s.canExitCar)
        s.update(deltaTime: 0.01, movement: .zero, cameraYaw: 0, interact: true)
        XCTAssertNil(s.drivenVehicle)
        XCTAssertEqual(s.player.position.x, -2.57, accuracy: 0.001)
    }

    func testPrimaryCarCanExitIntoAUsableNarrowGap() {
        var s = GameState()
        s.car.position = [114, 0]
        s.car.yaw = 0
        s.ferrari.position = [110, 0]
        s.player.position = s.car.position
        s.drivenVehicle = .cityCar
        s.enemies = [EnemyState(id: 0, position: [114, -3.2]),
                     EnemyState(id: 1, position: [114, 3.2])]
        XCTAssertTrue(s.canExitCar)
        s.update(deltaTime: 0.001, movement: .zero, cameraYaw: 0, interact: true)
        XCTAssertNil(s.drivenVehicle)
        XCTAssertEqual(s.player.position.x, 112.32, accuracy: 0.001)
    }
}
