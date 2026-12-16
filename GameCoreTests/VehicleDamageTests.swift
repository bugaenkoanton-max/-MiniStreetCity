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

    func testCollisionAngleKeepsGentleThresholdAndFallback() {
        let direct = VehicleDamage.collisionDamage(speed: 12)
        let scrape = VehicleDamage.collisionDamage(speed: 12, surfaceAlignment: 0)
        XCTAssertGreaterThan(scrape, 0)
        XCTAssertLessThan(scrape, direct)
        XCTAssertEqual(VehicleDamage.collisionDamage(speed: 2, surfaceAlignment: 0), 0)
        XCTAssertEqual(VehicleDamage.collisionDamage(speed: 12, surfaceAlignment: 1), direct)
        XCTAssertEqual(VehicleDamage.collisionDamage(speed: 12, surfaceAlignment: .nan), direct)
        XCTAssertEqual(VehicleDamage.collisionDamage(speed: -12, surfaceAlignment: 0), scrape)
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
        XCTAssertEqual(game.car.damagePanels.condition(for: .front), game.car.condition)
        XCTAssertEqual(game.car.damagePanels.condition(for: .rear), 100)
        XCTAssertEqual(game.car.speed, 0)
        XCTAssertLessThanOrEqual(game.car.position.x, facade - 2.39)
        let condition = game.car.condition
        for _ in 0..<10 { game.update(deltaTime: 0.02, movement: SIMD2(0,1), cameraYaw: 0) }
        XCTAssertEqual(game.car.condition, condition)
        XCTAssertEqual(GameState(bossMissionEnabled: true).car.condition, 100)
    }
    func testReverseCollisionDamagesRearOnly() {
        var game = GameState(bossMissionEnabled: true)
        let lot = game.layout.buildings[10]
        let facade = lot.position.x - lot.size.x / 2
        game.car.position = SIMD2(facade - 2.57, lot.position.y)
        game.car.yaw = -.pi / 2
        game.car.speed = -12
        game.player.position = game.car.position
        game.drivenVehicle = .cityCar
        game.update(deltaTime: 0.02, movement: SIMD2(0,-1), cameraYaw: 0)
        XCTAssertLessThan(game.car.condition, 100)
        XCTAssertEqual(game.car.damagePanels.condition(for: .rear), game.car.condition)
        XCTAssertEqual(game.car.damagePanels.condition(for: .front), 100)
        XCTAssertLessThanOrEqual(game.car.position.x, facade - 2.39)
    }

    func testPanelDamageIsLocalAndClampedAcrossHits() {
        var panels = VehicleDamage.Panels()
        panels.record(50, toward: [0,-1], yaw: 0)
        panels.record(16, toward: [0,1], yaw: 0)
        panels.record(20, toward: [1,0], yaw: 0)
        panels.record(99, toward: [1,0], yaw: 0)
        panels.record(99, toward: .zero, yaw: 0)
        XCTAssertEqual(panels.condition(for: .front), 50)
        XCTAssertEqual(panels.condition(for: .rear), 84)
        XCTAssertEqual(panels.condition(for: .right), 0)
        XCTAssertEqual(panels.condition(for: .left), 100)
    }

    func testPanelFollowsVehicleYawAndRejectsNonFiniteInput() {
        XCTAssertEqual(VehicleDamage.panel(toward: [1,0], yaw: .pi / 2), .front)
        XCTAssertEqual(VehicleDamage.panel(toward: [-1,0], yaw: .pi / 2), .rear)
        XCTAssertEqual(VehicleDamage.panel(toward: [0,1], yaw: .pi / 2), .right)
        XCTAssertEqual(VehicleDamage.panel(toward: [0,-1], yaw: .pi / 2), .left)
        XCTAssertNil(VehicleDamage.panel(toward: [.nan,0], yaw: 0))
        XCTAssertNil(VehicleDamage.panel(toward: [0,1], yaw: .infinity))
    }

    func testSideScuffsFollowIndividualPanelsNotTotalDamage() {
        var panels = VehicleDamage.Panels()
        panels.record(70, toward: [0,-1], yaw: 0)
        XCTAssertEqual(VehicleDamage.sideScuffs(condition: 30, panels: panels), .init(left: false, right: false))
        panels.record(14, toward: [-1,0], yaw: 0)
        XCTAssertFalse(VehicleDamage.sideScuffs(condition: 16, panels: panels).left)
        panels.record(1, toward: [-1,0], yaw: 0)
        XCTAssertEqual(VehicleDamage.sideScuffs(condition: 15, panels: panels), .init(left: true, right: false))
        var rightOnly = VehicleDamage.Panels()
        rightOnly.record(15, toward: [1,0], yaw: 0)
        XCTAssertEqual(VehicleDamage.sideScuffs(condition: 15, panels: rightOnly), .init(left: false, right: true))
        panels.record(15, toward: [1,0], yaw: 0)
        XCTAssertEqual(VehicleDamage.sideScuffs(condition: 0, panels: panels), .init(left: true, right: true))
        XCTAssertEqual(VehicleDamage.sideScuffs(condition: 100, panels: .init()), .init(left: false, right: false))
    }

    func testSideScuffsKeepConditionOnlyPreview() {
        XCTAssertEqual(VehicleDamage.sideScuffs(condition: 86), .init(left: false, right: false))
        XCTAssertEqual(VehicleDamage.sideScuffs(condition: 85), .init(left: true, right: true))
    }

    func testGlancingParkedVehicleContactRecordsActualSide() {
        for (offset, struck, untouched): (Float, VehicleDamage.Panel, VehicleDamage.Panel) in [
            (2.78, .left, .right), (-2.78, .right, .left)
        ] {
            var game = GameState(bossMissionEnabled: true)
            let parked = game.vehicle(.monsterJeep).position
            let start = parked + [offset, 2.90]
            XCTAssertFalse(CityCarFootprint(center: start, yaw: 0)
                .overlaps(circleAt: parked, radius: GameState.carRadius))
            game.car.position = start
            game.car.yaw = 0
            game.car.speed = 12
            game.player.position = start
            game.drivenVehicle = .cityCar

            game.update(deltaTime: 0.02, movement: [0,1], cameraYaw: 0)

            XCTAssertEqual(game.car.position.x, start.x)
            XCTAssertFalse(CityCarFootprint(center: game.car.position, yaw: game.car.yaw)
                .overlaps(circleAt: parked, radius: GameState.carRadius))
            XCTAssertEqual(game.car.speed, 0)
            XCTAssertLessThan(game.car.condition, 100)
            XCTAssertEqual(game.car.damagePanels.condition(for: struck), game.car.condition)
            XCTAssertGreaterThan(game.car.condition, 100 - VehicleDamage.collisionDamage(speed: 12))
            XCTAssertEqual(game.car.damagePanels.condition(for: untouched), 100)
            XCTAssertEqual(game.car.damagePanels.condition(for: .front), 100)
            XCTAssertEqual(game.car.damagePanels.condition(for: .rear), 100)
            XCTAssertEqual(game.vehicle(.monsterJeep).condition, 100)
        }
    }

    func testGlancingCityBoundaryStopsAndDamagesOnlyTheContactSide() {
        let ferrari = readyToDriveFerrari()
        for (id, axis, yaw): (VehicleID, Int, Float) in [
            (.cityCar, 0, 0.35), (.ferrari, 1, .pi / 2 + 0.35)
        ] {
            for (sign, panel): (Float, VehicleDamage.Panel) in [(1, .right), (-1, .left)] {
                var game = id == .cityCar ? GameState(bossMissionEnabled: true) : ferrari
                let extent = id == .cityCar
                    ? CityCarFootprint.halfLength * sin(0.35) + CityCarFootprint.halfWidth * cos(0.35)
                    : GameState.carRadius
                var start = SIMD2<Float>.zero
                start[axis] = sign * (game.layout.halfExtent - extent - 0.01)
                let car = CarState(position: start, yaw: yaw, speed: sign * 6)
                if id == .cityCar { game.car = car } else { game.ferrari = car }
                game.drivenVehicle = id
                game.player.position = start

                game.update(deltaTime: 1.0 / 60, movement: [0, sign], cameraYaw: yaw)

                let stopped = game.vehicle(id)
                XCTAssertEqual(stopped.position, start)
                XCTAssertEqual(stopped.speed, 0)
                XCTAssertLessThan(stopped.condition, 100)
                XCTAssertGreaterThan(stopped.condition, 100 - VehicleDamage.collisionDamage(speed: 6))
                XCTAssertEqual(stopped.damagePanels.condition(for: panel), stopped.condition)
                XCTAssertEqual(stopped.damagePanels.condition(for: .front), 100)
                XCTAssertEqual(stopped.damagePanels.condition(for: .rear), 100)
            }
        }
    }

    func testGlancingBuildingContactDoesNotDentTheFrontBumper() {
        for (faceSign, struck): (Float, VehicleDamage.Panel) in [(1, .left), (-1, .right)] {
            var game = GameState(bossMissionEnabled: true)
            let building = game.layout.buildings[10]
            let yaw = -faceSign * 0.16
            let facade = building.position.x + faceSign * building.size.x / 2
            let start = SIMD2(facade + faceSign * 1.355, building.position.y)
            XCTAssertTrue(CityCarFootprint(center: start, yaw: yaw).isClear(in: game.layout))
            game.car.position = start
            game.car.yaw = yaw
            game.car.speed = 12
            game.player.position = start
            game.drivenVehicle = .cityCar

            game.update(deltaTime: 0.02, movement: [0,1], cameraYaw: 0)

            XCTAssertTrue(CityCarFootprint(center: game.car.position, yaw: game.car.yaw).isClear(in: game.layout))
            XCTAssertEqual(game.car.speed, 0)
            XCTAssertLessThan(game.car.condition, 100)
            XCTAssertEqual(game.car.damagePanels.condition(for: struck), game.car.condition)
            XCTAssertGreaterThan(game.car.condition, 100 - VehicleDamage.collisionDamage(speed: 12))
            XCTAssertEqual(game.car.damagePanels.condition(for: .front), 100)
            XCTAssertEqual(game.car.damagePanels.condition(for: .rear), 100)
        }
    }

    func testCircularWallNormalUsesTheActualCornerAndIgnoresClearPositions() throws {
        let building = BuildingLot(position: [0,0], size: [10,10], height: 8, style: 0)
        let layout = CityLayout(halfExtent: 30, roadCenters: [0], roadWidth: 10, buildings: [building])
        XCTAssertNil(layout.circularBuildingImpact(at: [6.8,6.8], radius: 2))
        XCTAssertNil(layout.circularBuildingImpact(at: [29,0], radius: 2))
        let normal = try XCTUnwrap(layout.circularBuildingImpact(at: [6,6], radius: 2))
        XCTAssertEqual(normal.x, -0.707107, accuracy: 0.00001)
        XCTAssertEqual(normal.y, -0.707107, accuracy: 0.00001)
    }

    func testStreetCarWallScrapeMarksTheSideAndIsLighterThanAHeadOnHit() {
        let ready = readyToDriveFerrari()
        let wall = ready.layout.buildings[10]

        func contact(side: Float, yaw: Float) -> CarState {
            var game = ready
            let facade = wall.position.x + side * wall.size.x / 2
            let start = SIMD2(facade + side * (GameState.carRadius + 0.02), wall.position.y)
            game.ferrari.position = start
            game.ferrari.speed = 12
            game.ferrari.yaw = yaw
            game.player.position = start
            XCTAssertTrue(game.layout.isClear(at: start, radius: GameState.carRadius))
            game.update(deltaTime: 1.0 / 60, movement: [0, 1], cameraYaw: yaw)
            XCTAssertTrue(game.layout.isClear(at: game.ferrari.position, radius: GameState.carRadius))
            XCTAssertEqual(game.ferrari.speed, 0)
            return game.ferrari
        }

        for (side, struck): (Float, VehicleDamage.Panel) in [(1,.left),(-1,.right)] {
            let direct = contact(side: side, yaw: -side * .pi / 2)
            let scrape = contact(side: side, yaw: -side * 0.16)
            XCTAssertLessThan(direct.condition, scrape.condition)
            XCTAssertLessThan(scrape.condition, 100)
            XCTAssertEqual(direct.damagePanels.condition(for: .front), direct.condition)
            XCTAssertEqual(scrape.damagePanels.condition(for: .front), 100)
            XCTAssertEqual(scrape.damagePanels.condition(for: struck), scrape.condition)
        }
    }

    func testFerrariGlancingHitsMarkTheTouchedSideAgainstEitherCarFootprint() {
        let ready = readyToDriveFerrari()

        func contact(obstacle: VehicleID, offset: SIMD2<Float>) -> CarState {
            var game = ready
            game.car.position = [84, 10]
            game.car.yaw = 0
            let parked = game.vehicle(obstacle)
            let start = parked.position + offset
            game.ferrari.position = start
            game.ferrari.speed = 12
            game.ferrari.yaw = 0
            game.player.position = start
            XCTAssertTrue(game.layout.isClear(at: start, radius: GameState.carRadius))
            game.update(deltaTime: 1.0 / 60, movement: [0,1], cameraYaw: 0)
            XCTAssertEqual(game.ferrari.position, start)
            XCTAssertEqual(game.ferrari.speed, 0)
            XCTAssertEqual(game.vehicle(obstacle).condition, 100)
            XCTAssertEqual(game.vehicle(obstacle).position, parked.position)
            return game.ferrari
        }

        for (obstacle, lateralGap, cornerZ, directZ): (VehicleID, Float, Float, Float) in [
            (.monsterJeep, 3.68, 0.50, 3.72),
            (.cityCar, 2.78, 2.90, 4.26)
        ] {
            let direct = contact(obstacle: obstacle, offset: [0, directZ])
            XCTAssertEqual(direct.damagePanels.condition(for: .front), direct.condition)
            for (sign, side, opposite): (Float, VehicleDamage.Panel, VehicleDamage.Panel) in [
                (1, .left, .right), (-1, .right, .left)
            ] {
                let scrape = contact(obstacle: obstacle, offset: [sign * lateralGap, cornerZ])
                XCTAssertLessThan(direct.condition, scrape.condition)
                XCTAssertLessThan(scrape.condition, 100)
                XCTAssertEqual(scrape.damagePanels.condition(for: side), scrape.condition)
                XCTAssertEqual(scrape.damagePanels.condition(for: opposite), 100)
                XCTAssertEqual(scrape.damagePanels.condition(for: .front), 100)
                XCTAssertEqual(scrape.damagePanels.condition(for: .rear), 100)
            }
        }
    }

    private func readyToDriveFerrari() -> GameState {
        var ready = GameState(bossMissionEnabled: true, bossStart: [78, 80])
        for _ in 0..<180 where ready.ferrari.position.y < 19 {
            ready.update(deltaTime: 1.0 / 60, movement: .zero, cameraYaw: 0)
        }
        XCTAssertEqual(ready.nearbyVehicle, .ferrari)
        ready.update(deltaTime: 1.0 / 60, movement: .zero, cameraYaw: 0, interact: true)
        for _ in 0..<90 {
            ready.update(deltaTime: 1.0 / 60, movement: .zero, cameraYaw: 0)
        }
        XCTAssertFalse(ready.isVehicleCruising(.ferrari))
        ready.update(deltaTime: 1.0 / 60, movement: .zero, cameraYaw: 0, interact: true)
        XCTAssertEqual(ready.drivenVehicle, .ferrari)
        return ready
    }

    func testImpactEffectTracksNewDamageRatherThanTheMostDamagedPanel() {
        var before = VehicleDamage.Panels()
        before.record(75, toward: [0,-1], yaw: 0)
        var after = before
        after.record(12, toward: [-1,0], yaw: 0)
        after.record(5, toward: [0,1], yaw: 0)
        XCTAssertEqual(after.impactEffectPanel(since: before), .left)
        XCTAssertNil(after.impactEffectPanel(since: after))
        XCTAssertNil(VehicleDamage.Panels().impactEffectPanel(since: after))
    }

    func testImpactEffectOffsetsAreOnTheRecordedSide() {
        XCTAssertEqual(VehicleDamage.impactEffectOffset(.left, halfWidth: 1, halfLength: 2), [-1,0.62,0])
        XCTAssertEqual(VehicleDamage.impactEffectOffset(.right, halfWidth: 1, halfLength: 2), [1,0.62,0])
        XCTAssertEqual(VehicleDamage.impactEffectOffset(.rear, halfWidth: 1, halfLength: 2), [0,0.62,2])
        XCTAssertEqual(VehicleDamage.impactEffectOffset(nil, halfWidth: 1, halfLength: 2), [0,0.62,-2])
    }

}
