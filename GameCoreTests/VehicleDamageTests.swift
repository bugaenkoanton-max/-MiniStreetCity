import XCTest
@testable import GameCore

final class VehicleDamageTests: XCTestCase {
    func testImpactThresholdAndConditionBounds() {
        XCTAssertEqual(VehicleDamage.collisionDamage(speed: 1), 0)
        XCTAssertEqual(VehicleDamage.collisionDamage(speed: .nan), 0)
        XCTAssertGreaterThan(VehicleDamage.collisionDamage(speed: 15), VehicleDamage.collisionDamage(speed: 5))
        XCTAssertEqual(VehicleDamage.collisionDamage(speed: -12), VehicleDamage.collisionDamage(speed: 12))
        XCTAssertLessThan(VehicleDamage.collisionDamage(speed: 12, armored: true), VehicleDamage.collisionDamage(speed: 12))
        XCTAssertEqual(VehicleDamage.afterImpact(condition: 10, damage: 99), 0)
        XCTAssertEqual(VehicleDamage.afterImpact(condition: 90, damage: -10), 90)
    }

    func testProgressiveDriveAndSmoke() {
        XCTAssertEqual(VehicleDamage.powerFactor(condition: 100), 1)
        XCTAssertLessThan(VehicleDamage.powerFactor(condition: 20), VehicleDamage.powerFactor(condition: 50))
        XCTAssertGreaterThan(VehicleDamage.powerFactor(condition: 0), 0)
        XCTAssertLessThan(VehicleDamage.steeringFactor(condition: 20), 1)
        XCTAssertNil(VehicleDamage.smokeInterval(condition: 100))
        XCTAssertEqual(VehicleDamage.smokeInterval(condition: 40), 0.65)
        XCTAssertEqual(VehicleDamage.smokeInterval(condition: 10), 0.25)
    }

    func testImportedBatchNamesWithSuffixes() {
        XCTAssertEqual(VehicleDamage.importedPart(named:"Body_carroserie_001"), .paint)
        XCTAssertEqual(VehicleDamage.importedPart(named:"door_left_glass.Mesh"), .glass)
        XCTAssertEqual(VehicleDamage.importedPart(named:"Body_phare_glass_0"), .light)
        XCTAssertEqual(VehicleDamage.importedPart(named:"Body_white_light"), .light)
        XCTAssertNil(VehicleDamage.importedPart(named:"wheel_front_left"))
        XCTAssertNil(VehicleDamage.importedPart(named:"glasslike"))
    }

    func testAppearanceThresholdsAndRestoration() {
        XCTAssertEqual(VehicleDamage.appearance(condition: 100), .pristine)
        XCTAssertEqual(VehicleDamage.appearance(condition: 86), .pristine)
        XCTAssertEqual(VehicleDamage.appearance(condition: 85), .scuffed)
        XCTAssertEqual(VehicleDamage.appearance(condition: 56), .scuffed)
        XCTAssertEqual(VehicleDamage.appearance(condition: 55), .damaged)
        XCTAssertEqual(VehicleDamage.appearance(condition: 26), .damaged)
        XCTAssertEqual(VehicleDamage.appearance(condition: 25), .severe)
        XCTAssertEqual(VehicleDamage.appearance(condition: 0), .severe)
    }

    func testBossModeCollisionDamagesOnceWithoutWallPenetration() {
        var game = GameState(bossMissionEnabled: true)
        let lot = game.layout.buildings[10]
        let facade = lot.position.x - lot.size.x / 2
        game.car.position = SIMD2(facade - 2.57, lot.position.y)
        game.car.yaw = .pi / 2
        game.car.speed = 12
        game.player.position = game.car.position
        game.drivenVehicle = .cityCar
        game.update(deltaTime: 0.02, movement: SIMD2(0,1), cameraYaw: 0)
        XCTAssertLessThan(game.car.condition, 100)
        XCTAssertEqual(game.car.speed, 0)
        XCTAssertLessThanOrEqual(game.car.position.x, facade - 2.39)
        let condition = game.car.condition
        for _ in 0..<10 { game.update(deltaTime: 0.02, movement: SIMD2(0,1), cameraYaw: 0) }
        XCTAssertEqual(game.car.condition, condition)
        XCTAssertEqual(GameState(bossMissionEnabled: true).car.condition, 100)
    }
}
