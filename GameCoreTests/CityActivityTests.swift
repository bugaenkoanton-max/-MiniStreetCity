import XCTest
@testable import GameCore

final class CityActivityTests: XCTestCase {
    func testNewTrafficCarsTravelAlongClearRoads() {
        var state = GameState()
        let initially = state
        let cruising = VehicleID.allCases.filter { state.isVehicleCruising($0) }
        XCTAssertEqual(cruising.count, 5)
        XCTAssertFalse(state.isVehicleCruising(.cityCar))

        for _ in 0..<300 {
            state.update(deltaTime: 1.0 / 60, movement: .zero, cameraYaw: 0)
            for id in VehicleID.allCases {
                let pose = state.vehicle(id)
                let layout = state.layout
                XCTAssertTrue(layout.isClear(at: pose.position, radius: GameState.carRadius))
                XCTAssertTrue(layout.roadCenters.contains { center in
                    abs(center - pose.position.x) <= layout.roadWidth / 2 ||
                    abs(center - pose.position.y) <= layout.roadWidth / 2
                })
            }
        }
        for id in cruising {
            XCTAssertGreaterThan(length(state.vehicle(id).position - initially.vehicle(id).position), 3)
        }
    }

    func testApproachingFerrariCanPullOverAndBeDriven() throws {
        var state = GameState()
        let parkedCityCar = state.car.position
        XCTAssertFalse(state.canStopNearbyVehicle)

        for _ in 0..<180 where state.ferrari.position.y < 19 {
            state.update(deltaTime: 1.0 / 60, movement: .zero, cameraYaw: 0)
        }
        XCTAssertEqual(state.nearbyVehicle, .ferrari)
        XCTAssertTrue(state.canStopNearbyVehicle)
        XCTAssertFalse(state.canEnterCar)

        let originalLane = state.ferrari.position.x
        state.update(deltaTime: 1.0 / 60, movement: .zero, cameraYaw: 0, interact: true)
        XCTAssertNil(state.drivenVehicle)
        advance(&state, for: 1.2)
        XCTAssertLessThan(state.ferrari.position.x, originalLane - 0.5)
        XCTAssertEqual(state.ferrari.speed, 0)
        XCTAssertFalse(state.isVehicleCruising(.ferrari))
        XCTAssertTrue(state.canEnterCar)

        state.update(deltaTime: 1.0 / 60, movement: .zero, cameraYaw: 0, interact: true)
        XCTAssertEqual(state.drivenVehicle, .ferrari)
        XCTAssertTrue(state.occupiedSeats.isEmpty)
        XCTAssertTrue(state.companions.allSatisfy { $0.seat == nil })
        let position = try XCTUnwrap(state.activeCar).position
        advance(&state, for: 0.6, movement: SIMD2(0, 1))
        XCTAssertGreaterThan(length(state.ferrari.position - position), 2)
        XCTAssertEqual(state.car.position, parkedCityCar)

        advance(&state, for: 1)
        state.update(deltaTime: 1.0 / 60, movement: .zero, cameraYaw: 0, interact: true)
        XCTAssertNil(state.activeCar)
        XCTAssertGreaterThan(length(state.player.position - state.ferrari.position), 2)
    }

    func testCompanionsAndPedestriansKeepClearWhileWalkingAndAfterStopping() {
        for (steer, walkingFrames): (Float, Int) in [(0.17, 480), (0.18, 360)] {
            var game = GameState(bossMissionEnabled: true)
            var closest = Float.infinity
            for frame in 0..<480 {
                let movement: SIMD2<Float> = frame < walkingFrames ? [steer, 1] : .zero
                game.update(deltaTime: 1.0 / 60, movement: movement, cameraYaw: 0)
                for friend in game.companions {
                    for walker in game.pedestrians {
                        closest = min(closest, length(friend.position - walker.position))
                    }
                }
            }
            XCTAssertGreaterThanOrEqual(closest, CompanionRoute.radius + PedestrianCrowd.radius,
                                        "Walking for \(walkingFrames) frames")
            for friend in game.companions {
                XCTAssertLessThan(length(friend.position - game.player.position), 5)
            }
        }
    }

    func testCompanionsTurnWithSlowWalkingAtDifferentFrameRates() {
        for hz in [60, 120] {
            var state = GameState(bossMissionEnabled: true)
            for _ in 0..<(3 * hz) {
                state.update(deltaTime: 1 / Float(hz), movement: [0.05, 0], cameraYaw: 0)
            }
            XCTAssertGreaterThan(state.player.position.x, 0.7)
            for friend in state.companions {
                XCTAssertLessThan(friend.position.x, state.player.position.x, "\(friend.id), \(hz) Hz")
            }
        }
    }

    func testNamedCompanionsFollowOnFootAndKeepAssignedSeatsWhileDriving() {
        var state = GameState()
        let startingFriends = state.companions
        XCTAssertEqual(startingFriends.map(\.id.rawValue), ["Толик", "Рома"])
        XCTAssertTrue(state.occupiedSeats.isEmpty)

        advance(&state, for: 0.6, movement: SIMD2(0, 1))
        for (before, after) in zip(startingFriends, state.companions) {
            XCTAssertLessThan(after.position.y, before.position.y - 2)
            XCTAssertTrue(after.isMoving)
            XCTAssertGreaterThan(after.movementSpeed, 0)
        }

        state.car.position = SIMD2(0, 17)
        state.car.yaw = 0
        state.player.position = state.car.position
        state.update(deltaTime: 1.0 / 60, movement: .zero, cameraYaw: 0, interact: true)
        XCTAssertEqual(state.drivenVehicle, .cityCar)
        let seats: [VehicleSeat: VehicleOccupant] = [
            .driver: .danya, .frontPassenger: .companion(.tolik), .rearPassenger: .companion(.roma),
        ]
        XCTAssertEqual(state.occupiedSeats, seats)

        advance(&state, for: 2.2, movement: SIMD2(0, 1))
        advance(&state, for: 2)
        XCTAssertEqual(state.occupiedSeats, seats)
        XCTAssertEqual(state.companions.map(\.seat), [.frontPassenger, .rearPassenger])
        for passenger in state.companions {
            XCTAssertEqual(passenger.position, state.car.position)
            XCTAssertEqual(passenger.yaw, state.car.yaw)
            XCTAssertFalse(passenger.isMoving)
        }
        XCTAssertEqual(state.enemiesDefeated, 0)
    }

    func testCityCarOccupantsExitOnClearSidesAndResumeFollowing() {
        var state = GameState()
        state.car.position = SIMD2(0, 22)
        state.car.yaw = .pi / 2
        state.player.position = state.car.position
        state.enemies.removeAll()

        state.update(deltaTime: 1.0 / 60, movement: .zero, cameraYaw: 0, interact: true)
        XCTAssertEqual(state.drivenVehicle, .cityCar)
        state.update(deltaTime: 1.0 / 60, movement: .zero, cameraYaw: 0, interact: true)

        XCTAssertNil(state.drivenVehicle)
        XCTAssertTrue(state.occupiedSeats.isEmpty)
        XCTAssertTrue(state.companions.allSatisfy { $0.seat == nil })
        XCTAssertLessThan(state.player.position.y, state.car.position.y)
        XCTAssertGreaterThan(state.companions[0].position.y, state.car.position.y)
        XCTAssertLessThan(state.companions[1].position.x, state.car.position.x)
        XCTAssertGreaterThan(length(state.companions[0].position - state.companions[1].position), 1)
        for companion in state.companions {
            XCTAssertTrue(state.layout.isClear(at: companion.position, radius: CompanionRoute.radius))
            XCTAssertGreaterThanOrEqual(length(companion.position - state.car.position), CompanionRoute.carGap)
            XCTAssertGreaterThanOrEqual(length(companion.position - state.player.position), 1)
        }

        let exits = state.companions.map(\.position)
        advance(&state, for: 0.6, movement: SIMD2(0, 1))
        for (start, companion) in zip(exits, state.companions) {
            XCTAssertGreaterThan(length(companion.position - start), 0.5)
        }
    }

    func testCityCarCanExitPastFrontBumperWhenBothSidesAreBlocked() {
        var state = GameState()
        state.car.position = SIMD2(41, -19)
        state.car.steeringAngle = 0.2
        state.ferrari.position = SIMD2(37.3, -19)
        // The G-Wagen starts on the right at (44.65, -19).
        state.player.position = state.car.position
        state.drivenVehicle = .cityCar

        XCTAssertTrue(state.canExitCar)
        state.update(deltaTime: 1.0 / 60, movement: .zero, cameraYaw: 0, interact: true)

        XCTAssertFalse(state.isDriving)
        XCTAssertEqual(state.car.steeringAngle, 0)
        let exitOffset = state.player.position - state.car.position
        XCTAssertEqual(exitOffset.x, 0, accuracy: 0.001)
        XCTAssertLessThan(exitOffset.y, -(CityCarFootprint.halfLength + GameState.playerRadius))
    }

    func testCompanionsDoNotBlockShotsOrBecomeTargets() throws {
        var state = GameState()
        let origin = state.player.position
        let direction = state.companions[0].position - origin
        state.enemies = [EnemyState(id: 0, position: origin + direction * 2)]

        let events = state.update(deltaTime: 1.0 / 60, movement: .zero, cameraYaw: heading(direction), fire: true)
        guard case .shot(_, _, true) = try XCTUnwrap(events.first) else {
            return XCTFail("Expected the shot to pass through the companion and hit the hostile")
        }
        XCTAssertEqual(state.enemies.first?.health, 1)
        XCTAssertEqual(state.companions.count, 2)
    }

    func testLiptonPurchaseRequiresShopAndEnoughCash() {
        var state = GameState()
        XCTAssertFalse(state.isNearLiptonShop)
        state.money = GameState.liptonPrice
        XCTAssertFalse(state.buyLipton())

        state.player.position = GameState.liptonShopPosition
        state.money -= 1
        XCTAssertTrue(state.isNearLiptonShop)
        XCTAssertFalse(state.canBuyLipton)
        XCTAssertFalse(state.buyLipton())

        state.money += 1
        let pickups = state.pickups.count
        XCTAssertTrue(state.canBuyLipton)
        XCTAssertTrue(state.buyLipton())
        XCTAssertEqual(state.liptonCount, 1)
        XCTAssertEqual(state.money, 0)
        XCTAssertEqual(state.pickups.count, pickups)
        XCTAssertFalse(state.buyLipton())

        state.money = GameState.liptonPrice
        state.drivenVehicle = .cityCar
        XCTAssertFalse(state.isNearLiptonShop)
        XCTAssertFalse(state.buyLipton())
        XCTAssertEqual(state.money, GameState.liptonPrice)
        XCTAssertEqual(GameState().liptonCount, 0)
    }

    private func advance(_ state: inout GameState, for seconds: Float, movement: SIMD2<Float> = .zero) {
        for _ in 0..<Int((seconds * 60).rounded()) {
            state.update(deltaTime: 1.0 / 60, movement: movement, cameraYaw: 0)
        }
    }
}
