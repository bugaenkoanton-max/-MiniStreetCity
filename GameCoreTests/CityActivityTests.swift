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
        let position = try XCTUnwrap(state.activeCar).position
        advance(&state, for: 0.6, movement: SIMD2(0, 1))
        XCTAssertGreaterThan(length(state.ferrari.position - position), 2)
        XCTAssertEqual(state.car.position, parkedCityCar)

        advance(&state, for: 1)
        state.update(deltaTime: 1.0 / 60, movement: .zero, cameraYaw: 0, interact: true)
        XCTAssertNil(state.activeCar)
        XCTAssertGreaterThan(length(state.player.position - state.ferrari.position), 2)
    }

    func testNamedCompanionsFollowOnFootAndCatchUpAfterDriving() {
        var state = GameState()
        let startingFriends = state.companions
        XCTAssertEqual(startingFriends.map(\.id.rawValue), ["Толик", "Рома"])

        advance(&state, for: 0.6, movement: SIMD2(0, 1))
        for (before, after) in zip(startingFriends, state.companions) {
            XCTAssertLessThan(after.position.y, before.position.y - 2)
            XCTAssertTrue(after.isMoving)
        }

        state.car.position = SIMD2(0, 17)
        state.car.yaw = 0
        state.player.position = state.car.position
        state.drivenVehicle = .cityCar
        advance(&state, for: 2.2, movement: SIMD2(0, 1))
        advance(&state, for: 2)
        for bot in state.companions {
            XCTAssertLessThan(length(bot.position - state.player.position), 7)
            XCTAssertTrue(state.layout.isClear(at: bot.position, radius: CompanionRoute.radius))
            XCTAssertTrue(VehicleID.allCases.allSatisfy { id in
                length(state.vehicle(id).position - bot.position) >= CompanionRoute.carGap - 0.01
            })
        }
        XCTAssertGreaterThan(length(state.companions[0].position - state.companions[1].position), 0.9)
        XCTAssertEqual(state.enemiesDefeated, 0)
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
