import XCTest
@testable import GameCore

final class GameStateTests: XCTestCase {
#if DEBUG
    func testMonsterJeepCaptureEntersAndDrivesUsingNormalControls() {
        var state = GameState(bossMissionEnabled: true)
        state.prepareMonsterJeepCapture()
        let parked = state.vehicle(.monsterJeep).position
        XCTAssertEqual(state.nearbyVehicle, .monsterJeep)
        XCTAssertTrue(state.canEnterCar)
        state.update(deltaTime: 0.01, movement: .zero, cameraYaw: 0, interact: true)
        advance(&state, for: 1, movement: [0, 0.54])
        XCTAssertEqual(state.drivenVehicle, .monsterJeep)
        XCTAssertGreaterThan(state.vehicle(.monsterJeep).speed, 1)
        XCTAssertLessThan(state.vehicle(.monsterJeep).position.y, parked.y - 0.5)
    }
#endif

    func testCitySpawnsAreClearAndRoadsConnectTheMap() {
        let state = GameState()
        let layout = state.layout

        XCTAssertGreaterThan(layout.buildings.count, 16)
        XCTAssertTrue(layout.isClear(at: state.player.position, radius: 0.42))
        XCTAssertTrue(layout.isClear(at: state.car.position, radius: 1.85))
        XCTAssertTrue(state.enemies.allSatisfy { layout.isClear(at: $0.position, radius: 0.54) })
        XCTAssertTrue(state.pickups.allSatisfy { layout.isClear(at: $0.position, radius: 1) })

        for center in layout.roadCenters {
            XCTAssertEqual(layout.clearDistance(from: SIMD2(center, -64), direction: SIMD2(0, 1), maximum: 128), 128)
            XCTAssertEqual(layout.clearDistance(from: SIMD2(-64, center), direction: SIMD2(1, 0), maximum: 128), 128)
        }
    }

    func testJoystickUsesCameraAxesAndClampsDiagonalSpeed() {
        var straight = GameState()
        var diagonal = straight

        advance(&straight, for: 1, movement: SIMD2(0, 1), yaw: .pi / 2)
        advance(&diagonal, for: 1, movement: SIMD2(1, 1), yaw: .pi / 2)

        XCTAssertEqual(straight.player.position.x, 5.3, accuracy: 0.001)
        XCTAssertEqual(straight.player.position.y, 20, accuracy: 0.001)
        XCTAssertEqual(length(diagonal.player.position - SIMD2(0, 20)), 5.3, accuracy: 0.001)
    }

    func testWalkingSlidesAlongBuildingAndStopsAtCityBoundary() {
        var state = GameState()
        let building = state.layout.buildings[10]
        let facade = building.position.x - building.size.x / 2
        state.player.position = SIMD2(facade - 1, building.position.y)

        advance(&state, for: 1, movement: SIMD2(1, 1))
        XCTAssertLessThanOrEqual(state.player.position.x, facade - 0.42)
        XCTAssertLessThan(state.player.position.y, building.position.y - 3)

        state.player.position = SIMD2(65, 0)
        advance(&state, for: 1, movement: SIMD2(1, 0))
        XCTAssertLessThanOrEqual(state.player.position.x, state.layout.halfExtent - 0.42)
        XCTAssertGreaterThan(state.player.position.x, 65)
    }

    func testWalkToCarEnterDriveSteerAndExit() {
        var state = GameState()

        XCTAssertFalse(state.canEnterCar)
        state.update(deltaTime: 0.01, movement: .zero, cameraYaw: 0, interact: true)
        XCTAssertFalse(state.isDriving)

        advance(&state, for: 0.6, movement: SIMD2(0.2, 1))
        XCTAssertEqual(state.nearbyVehicle, .cityCar)
        XCTAssertTrue(state.canEnterCar)
        state.update(deltaTime: 0.01, movement: .zero, cameraYaw: 0, interact: true)
        XCTAssertTrue(state.isDriving)
        XCTAssertEqual(state.player.position, state.car.position)

        let parkedPosition = state.car.position
        advance(&state, for: 0.7, movement: SIMD2(0.35, 1))
        XCTAssertLessThan(state.car.position.y, parkedPosition.y - 2)
        XCTAssertGreaterThan(state.car.position.x, parkedPosition.x)
        XCTAssertGreaterThan(state.car.yaw, 0)
        XCTAssertFalse(state.canExitCar)
        state.update(deltaTime: 0.01, movement: .zero, cameraYaw: 0, interact: true)
        XCTAssertTrue(state.isDriving)

        advance(&state, for: 0.6, movement: .zero)
        XCTAssertTrue(state.canExitCar)
        state.update(deltaTime: 0.01, movement: .zero, cameraYaw: 0, interact: true)
        XCTAssertFalse(state.isDriving)
        XCTAssertEqual(state.car.speed, 0)
        XCTAssertGreaterThan(length(state.player.position - state.car.position), 2)
        XCTAssertTrue(state.layout.isClear(at: state.player.position, radius: 0.42))
    }

    func testVehicleEntryDoesNotPassThroughBuildingCorner() {
        var state = GameState()
        let building = state.layout.buildings[10]
        let corner = building.position - building.size / 2
        let start = corner + [-0.44, 0.35]
        let parked = corner + [1.2, -1.87]
        state.player.position = start
        state.car.position = parked

        let separation = length(parked - start)
        XCTAssertTrue(state.layout.isClear(at: start, radius: GameState.playerRadius))
        XCTAssertTrue(state.layout.isClear(at: parked, radius: GameState.carRadius))
        XCTAssertEqual(state.layout.clearDistance(from: start, direction: parked - start,
                                                   maximum: separation), separation, accuracy: 0.001)
        XCTAssertNil(state.nearbyVehicle)
        XCTAssertFalse(state.canEnterCar)
        state.update(deltaTime: 0.01, movement: .zero, cameraYaw: 0, interact: true)
        XCTAssertFalse(state.isDriving)
        XCTAssertEqual(state.player.position, start)

        var openApproach = GameState()
        openApproach.car.position = parked
        openApproach.player.position = parked + [0, -2.65]
        XCTAssertTrue(openApproach.canEnterCar)
        openApproach.update(deltaTime: 0.01, movement: .zero, cameraYaw: 0, interact: true)
        XCTAssertEqual(openApproach.drivenVehicle, .cityCar)
    }

    func testVehicleEntryWaitsForCharacterToClearDoorApproach() {
        var state = GameState()
        let start = SIMD2<Float>(3.4, 29)
        state.player.position = start
        state.car.position = [0, 29]
        // Both endpoints are clear; the character stands in between.
        state.enemies = [EnemyState(id: 99, position: [1.9, 29])]
        XCTAssertNil(state.nearbyVehicle)
        XCTAssertFalse(state.canEnterCar)
        state.update(deltaTime: 0.01, movement: .zero, cameraYaw: 0, interact: true)
        XCTAssertFalse(state.isDriving)
        XCTAssertEqual(state.player.position, start)

        // A character beside the approach must not block entry.
        state.enemies[0].position = [1.9, 30.1]
        XCTAssertTrue(state.canEnterCar)
        state.update(deltaTime: 0.01, movement: .zero, cameraYaw: 0, interact: true)
        XCTAssertEqual(state.drivenVehicle, .cityCar)
    }

    func testExitFallsBackToOpenSide() {
        var state = GameState()
        state.car.position = SIMD2(-state.layout.halfExtent + 2, 0)
        state.player.position = state.car.position
        state.drivenVehicle = .cityCar

        XCTAssertTrue(state.canExitCar)
        state.update(deltaTime: 0.01, movement: .zero, cameraYaw: 0, interact: true)

        XCTAssertFalse(state.isDriving)
        XCTAssertGreaterThan(state.player.position.x, state.car.position.x)
        XCTAssertTrue(state.layout.isClear(at: state.player.position, radius: 0.42))
    }

    func testExitDoesNotPassThroughCharacterBetweenCabinAndClearLandingSpot() {
        var state = GameState()
        state.car.position = [0, 29]
        state.player.position = state.car.position
        state.drivenVehicle = .cityCar
        // Left door's destination is clear, but its route crosses this enemy.
        state.enemies = [EnemyState(id: 0, position: [-1.45, 29])]
        let sideOffset = GameState.carRadius + GameState.playerRadius + 0.3
        XCTAssertGreaterThan(sideOffset - 1.45, GameState.playerRadius + 0.54)

        XCTAssertTrue(state.canExitCar)
        state.update(deltaTime: 0.01, movement: .zero, cameraYaw: 0, interact: true)

        XCTAssertFalse(state.isDriving)
        XCTAssertEqual(state.player.position.x, sideOffset, accuracy: 0.001)
        XCTAssertEqual(state.player.position.y, 29, accuracy: 0.001)
    }

    func testExitWaitsUntilAnActualRouteClears() {
        var state = GameState()
        let parked = SIMD2<Float>(0, 29)
        state.car.position = parked
        state.player.position = parked
        state.drivenVehicle = .cityCar
        // These four blockers stand in the door and bumper paths, not on the exit points.
        state.enemies = [
            EnemyState(id: 0, position: parked + [-1.45, 0]),
            EnemyState(id: 1, position: parked + [1.45, 0]),
            EnemyState(id: 2, position: parked + [0, -1.45]),
            EnemyState(id: 3, position: parked + [0, 1.45])
        ]

        XCTAssertFalse(state.canExitCar)
        state.update(deltaTime: 0.01, movement: .zero, cameraYaw: 0, interact: true)
        XCTAssertEqual(state.drivenVehicle, .cityCar)
        XCTAssertEqual(state.player.position, parked)

        // Clearing just the right door must be sufficient, with the other paths blocked.
        state.enemies.removeAll { $0.id == 1 }
        XCTAssertTrue(state.canExitCar)
        state.update(deltaTime: 0.01, movement: .zero, cameraYaw: 0, interact: true)
        XCTAssertNil(state.drivenVehicle)
        XCTAssertEqual(state.player.position.x, GameState.carRadius + GameState.playerRadius + 0.3, accuracy: 0.001)
        XCTAssertEqual(state.player.position.y, parked.y, accuracy: 0.001)
    }

    func testReverseAndShootInputWhileDriving() {
        var state = GameState()
        state.player.position = state.car.position
        state.drivenVehicle = .cityCar

        let parkedPosition = state.car.position
        let events = advance(&state, for: 1, movement: SIMD2(0, -1), fire: true)

        XCTAssertLessThan(state.car.speed, 0)
        XCTAssertGreaterThan(state.car.position.y, parkedPosition.y + 3)
        XCTAssertFalse(events.contains { event in
            if case .shot = event { return true }
            return false
        })
    }

    func testSteeringBuildsGraduallyAndTurnsOppositeWaysInForwardAndReverse() {
        var forwardDrive = GameState()
        forwardDrive.player.position = forwardDrive.car.position
        forwardDrive.drivenVehicle = .cityCar

        forwardDrive.update(deltaTime: 1.0 / 60, movement: SIMD2(1, 0), cameraYaw: 0)
        XCTAssertGreaterThan(forwardDrive.car.steeringAngle, 0)
        XCTAssertLessThan(forwardDrive.car.steeringAngle, 0.06)
        XCTAssertEqual(forwardDrive.car.yaw, 0)

        var reverseDrive = forwardDrive
        advance(&forwardDrive, for: 0.5, movement: SIMD2(0.5, 1))
        advance(&reverseDrive, for: 0.5, movement: SIMD2(0.5, -1))

        XCTAssertGreaterThan(forwardDrive.car.yaw, 0)
        XCTAssertLessThan(reverseDrive.car.yaw, 0)
        XCTAssertLessThan(forwardDrive.car.position.y, 15)
        XCTAssertGreaterThan(reverseDrive.car.position.y, 15)

        advance(&forwardDrive, for: 0.4, movement: .zero)
        XCTAssertEqual(forwardDrive.car.steeringAngle, 0)
        XCTAssertEqual(forwardDrive.car.speed, 0)
    }

    func testCarStopsBeforeCollidingWithBuilding() {
        var state = GameState()
        let building = state.layout.buildings[10]
        let facade = building.position.x - building.size.x / 2
        state.car.position = SIMD2(facade - 2.57, building.position.y)
        state.car.yaw = .pi / 2
        state.car.speed = 12
        state.player.position = state.car.position
        state.drivenVehicle = .cityCar

        state.update(deltaTime: 0.02, movement: SIMD2(0, 1), cameraYaw: 0)

        XCTAssertEqual(state.car.speed, 0)
        XCTAssertLessThanOrEqual(state.car.position.x, facade - 2.39)
        XCTAssertEqual(state.car.yaw, .pi / 2)
    }

    func testPrimaryCarCollisionUsesItsLengthAlongTheHeading() {
        let layout = CityLayout.downtown
        let building = layout.buildings[10]
        let facade = building.position.x - building.size.x / 2
        let center = SIMD2(facade - 1.25, building.position.y)
        let parallel = CityCarFootprint(center: center, yaw: 0)
        let perpendicular = CityCarFootprint(center: center, yaw: .pi / 2)

        XCTAssertTrue(parallel.isClear(in: layout))
        XCTAssertFalse(perpendicular.isClear(in: layout))
        XCTAssertTrue(parallel.overlaps(circleAt: center + SIMD2(0, -2.65), radius: 0.3))
        XCTAssertFalse(perpendicular.overlaps(circleAt: center + SIMD2(0, -2.65), radius: 0.3))
    }

    func testShotCooldownAndDefeatedEnemyDropsCashOnce() throws {
        var state = GameState()
        state.enemies[0].position = SIMD2(0, 10)

        let first = state.update(deltaTime: 0.01, movement: .zero, cameraYaw: 0, fire: true)
        guard case .shot(_, _, true) = try XCTUnwrap(first.first) else {
            return XCTFail("Expected the shot to hit the robot")
        }
        XCTAssertEqual(state.enemies.first?.health, 1)

        let held = state.update(deltaTime: 0.1, movement: .zero, cameraYaw: 0, fire: true)
        XCTAssertTrue(held.isEmpty)
        XCTAssertEqual(state.enemies.first?.health, 1)

        advance(&state, for: 0.24, movement: .zero, fire: true)
        XCTAssertEqual(state.enemiesDefeated, 1)
        XCTAssertEqual(state.pickups.filter { $0.id == 100 }.map(\.amount), [50])

        let defeatedCash = try XCTUnwrap(state.pickups.first { $0.id == 100 })
        state.player.position = defeatedCash.position
        let collected = state.update(deltaTime: 0.01, movement: .zero, cameraYaw: 0)
        XCTAssertTrue(collected.contains(.collected(amount: 50)))
        XCTAssertEqual(state.money, 50)
        XCTAssertFalse(state.pickups.contains { $0.id == 100 })
        XCTAssertFalse(state.update(deltaTime: 0.01, movement: .zero, cameraYaw: 0).contains(.collected(amount: 50)))
    }

    func testBuildingAndParkedCarBlockShots() throws {
        var state = GameState()
        let building = state.layout.buildings[10]
        let left = building.position.x - building.size.x / 2
        let right = building.position.x + building.size.x / 2
        state.player.position = SIMD2(left - 1, building.position.y)
        state.enemies = [EnemyState(id: 0, position: SIMD2(right + 1, building.position.y))]

        let blockedByBuilding = state.update(deltaTime: 0.01, movement: .zero, cameraYaw: .pi / 2, fire: true)
        guard case let .shot(_, endAtWall, hitEnemy) = try XCTUnwrap(blockedByBuilding.first) else {
            return XCTFail("Expected a shot at the building")
        }
        XCTAssertFalse(hitEnemy)
        XCTAssertEqual(endAtWall.x, left, accuracy: 0.0001)

        state = GameState()
        state.player.position.x = state.car.position.x
        state.enemies = [EnemyState(id: 0, position: SIMD2(state.car.position.x, 8))]
        let blockedByCar = state.update(deltaTime: 0.01, movement: .zero, cameraYaw: 0, fire: true)
        guard case let .shot(_, endAtCar, hitEnemy) = try XCTUnwrap(blockedByCar.first) else {
            return XCTFail("Expected a shot at the car")
        }
        XCTAssertFalse(hitEnemy)
        XCTAssertEqual(endAtCar.y, state.car.position.y + 1.85, accuracy: 0.0001)
    }

    func testRobotChasesAndDealsRateLimitedDamageUntilDefeat() {
        var state = GameState()
        state.enemies = [EnemyState(id: 0, position: SIMD2(0, 17.5))]

        advance(&state, for: 0.3, movement: .zero)
        XCTAssertGreaterThan(state.enemies[0].position.y, 17.5)
        XCTAssertEqual(state.player.health, PlayerState.maximumHealth)
        advance(&state, for: 0.5, movement: .zero)
        XCTAssertEqual(state.player.health, PlayerState.maximumHealth - 16)
        advance(&state, for: 0.3, movement: .zero)
        XCTAssertEqual(state.player.health, PlayerState.maximumHealth - 16)

        advance(&state, for: 6, movement: .zero)
        XCTAssertTrue(state.isGameOver)
        XCTAssertEqual(state.player.health, 0)
        let playerPosition = state.player.position
        XCTAssertTrue(state.update(deltaTime: 0.1, movement: SIMD2(1, 0), cameraYaw: 0, fire: true).isEmpty)
        XCTAssertEqual(state.player.position, playerPosition)
    }

    func testRobotContactRespectsStandingFacadeCorner() {
        var blocked = GameState()
        let lot = blocked.layout.buildings[10]
        let corner = lot.position - lot.size / 2
        let carCenter = corner + SIMD2<Float>(-1.02, 0.90)
        let hidden = corner + SIMD2<Float>(0.70, -0.55)
        blocked.car.position = carCenter
        blocked.player.position = carCenter
        blocked.drivenVehicle = .cityCar
        blocked.enemies = [EnemyState(id: 0, position: hidden)]

        XCTAssertTrue(CityCarFootprint(center: carCenter, yaw: 0).isClear(in: blocked.layout))
        XCTAssertTrue(blocked.layout.isClear(at: hidden, radius: 0.54))
        let delta = carCenter - hidden
        let distance = length(delta)
        XCTAssertLessThan(distance, GameState.carRadius + 0.90)
        XCTAssertLessThan(blocked.layout.clearDistance(from: hidden, direction: delta, maximum: distance), distance - 0.01)
        let blockedEvents = blocked.update(deltaTime: 0.01, movement: .zero, cameraYaw: 0)
        XCTAssertEqual(blocked.player.health, PlayerState.maximumHealth)
        XCTAssertFalse(blockedEvents.contains(.damaged(amount: 9)))

        // The same contact range still works once the robot comes around the corner.
        let visible = corner + SIMD2<Float>(0.70, -1.15)
        let clearDelta = carCenter - visible
        let clearDistance = length(clearDelta)
        XCTAssertLessThan(clearDistance, GameState.carRadius + 0.90)
        XCTAssertEqual(blocked.layout.clearDistance(from: visible, direction: clearDelta, maximum: clearDistance), clearDistance)
        blocked.enemies = [EnemyState(id: 0, position: visible)]
        let clearEvents = blocked.update(deltaTime: 0.01, movement: .zero, cameraYaw: 0)
        XCTAssertEqual(blocked.player.health, PlayerState.maximumHealth - 9)
        XCTAssertEqual(clearEvents.filter { $0 == .damaged(amount: 9) }.count, 1)
    }

    func testVictoryRequiresClearingLastEnemyAndCollectingItsMoney() {
        var state = GameState()
        state.pickups = []
        state.enemies = [EnemyState(id: 0, position: SIMD2(0, 15), health: 1)]

        XCTAssertFalse(state.isVictory)
        state.update(deltaTime: 0.01, movement: .zero, cameraYaw: 0, fire: true)
        XCTAssertTrue(state.enemies.isEmpty)
        XCTAssertFalse(state.isVictory)

        advance(&state, for: 0.9, movement: SIMD2(0, 1))
        XCTAssertEqual(state.money, 50)
        XCTAssertTrue(state.isVictory)
        XCTAssertFalse(state.isGameOver)
    }

    func testDefaultMissionCanBeCompletedUsingOnlyGameInput() {
        var state = GameState()
        let roadRoute: [SIMD2<Float>] = [
            SIMD2(0, 42), SIMD2(0, 0), SIMD2(42, 0), SIMD2(42, 32), SIMD2(42, 0),
            SIMD2(-42, 0), SIMD2(-42, 18), SIMD2(-42, -42), SIMD2(0, -42), SIMD2(0, -7),
        ]

        for waypoint in roadRoute {
            for _ in 0..<1_300 {
                let position = state.player.position
                let nearbyCash = state.pickups.first { pickup in
                    let offset = pickup.position - position
                    let distance = length(offset)
                    return distance < 2.7 && distance > 0 &&
                        state.layout.clearDistance(from: position, direction: offset, maximum: distance, padding: 0.42) >= distance
                }
                let offset = (nearbyCash?.position ?? waypoint) - position
                let distance = length(offset)
                if distance < 0.2 || state.isVictory || state.isGameOver { break }

                let visibleEnemy = state.enemies
                    .filter { enemy in
                        let offset = enemy.position - position
                        let distance = length(offset)
                        return distance < 27 &&
                            state.layout.clearDistance(from: position, direction: offset, maximum: distance) >= distance
                    }
                    .min { length($0.position - position) < length($1.position - position) }
                let yaw = heading(visibleEnemy.map { $0.position - position } ?? offset)
                let facing = forward(yaw)
                let right = SIMD2(-facing.y, facing.x)
                let direction = offset / distance
                let movement = SIMD2(dot(direction, right), dot(direction, facing))
                state.update(deltaTime: 1.0 / 60, movement: movement, cameraYaw: yaw, fire: visibleEnemy != nil)
            }
        }

        XCTAssertEqual(state.enemiesDefeated, state.totalEnemies)
        XCTAssertEqual(state.money, 500, "Remaining pickups: \(state.pickups.map(\.id))")
        XCTAssertTrue(state.isVictory)
    }

    @discardableResult
    private func advance(
        _ state: inout GameState,
        for seconds: Float,
        movement: SIMD2<Float>,
        yaw: Float = 0,
        fire: Bool = false
    ) -> [GameEvent] {
        var events: [GameEvent] = []
        let frames = Int((seconds * 60).rounded())
        for _ in 0..<frames {
            events.append(contentsOf: state.update(deltaTime: 1.0 / 60, movement: movement, cameraYaw: yaw, fire: fire))
        }
        return events
    }
}
