import XCTest
@testable import GameCore
final class BossMissionTests: XCTestCase {
    func testBuildingNeedsTenHitsAndLossWhenLastFalls() {
        var m = BossMission(buildings: [.init(position: .zero)])
        for i in 0..<9 { XCTAssertEqual(m.damageBuilding(0, attack: .tail)?.destroyed, false); XCTAssertEqual(m.buildings[0].health, 90 - i * 10) }
        XCTAssertEqual(m.outcome, .playing)
        XCTAssertEqual(m.damageBuilding(0, attack: .fire)?.destroyed, true)
        XCTAssertEqual(m.outcome, .lostCity)
        XCTAssertEqual(m.cityPercent, 0)
        XCTAssertFalse(m.damageBoss(100))
    }
    func testVictoryRewardAndTerminalState() {
        var m = BossMission(buildings: [.init(position: .zero), .init(position: SIMD2(20,0))])
        for _ in 0..<10 { m.damageBuilding(0, attack: .shove) }
        XCTAssertEqual(m.cityPercent, 50)
        XCTAssertTrue(m.damageBoss(100))
        XCTAssertEqual(m.outcome, .won)
        XCTAssertEqual(m.reward, 525)
        XCTAssertNil(m.damageBuilding(1, attack: .fire))
        XCTAssertEqual(m.advance(deltaTime: 600), [])
    }
    func testCountdownAndOptionalTimeout() {
        var m = BossMission(buildings: [.init(position: .zero)], duration: 1)
        _ = m.advance(deltaTime: 2)
        XCTAssertEqual(m.outcome, .lostTime)
        XCTAssertEqual(m.remainingTime, 0)
        var untimed = BossMission(buildings: [.init(position: .zero)], duration: 1, loseAtTimeout: false)
        _ = untimed.advance(deltaTime: 2)
        XCTAssertEqual(untimed.outcome, .playing)
    }
    func testTenMinuteDeadlineAtDifferentFrameRates() {
        for hz in [60, 120] {
            // Keep the city alive so only the countdown can end the mission.
            var mission = BossMission(buildings: [.init(position: [0, -40], health: 10_000)])
            let step = 1 / Float(hz)
            for _ in 1..<(600 * hz) { _ = mission.advance(deltaTime: step) }
            XCTAssertEqual(mission.outcome, .playing, "\(hz) Hz, one frame left")
            XCTAssertEqual(mission.remainingTime, step, accuracy: 0.0001, "\(hz) Hz")
            _ = mission.advance(deltaTime: step)
            XCTAssertEqual(mission.outcome, .lostTime, "\(hz) Hz, deadline")
            XCTAssertEqual(mission.remainingTime, 0, "\(hz) Hz")
        }
    }
    func testCountdownConsumesFullIntervalAcrossSubsteps() {
        var mission = BossMission(buildings: [.init(position: [0, -40])], duration: 1)
        _ = mission.advance(deltaTime: 1)
        XCTAssertEqual(mission.remainingTime, 0)
        XCTAssertEqual(mission.outcome, .lostTime)
    }
    func testTimeoutPrecedesFinalBuildingStrikeOnTie() {
        let strike = BossMission.Phase.initial.buildingInterval
        for delta in [strike, 2 * strike, 600] {
            for deadline in [strike.nextDown, strike, strike.nextUp] {
                var mission = BossMission(buildings: [.init(position: [0, -40], health: 10)],
                                          duration: deadline)
                let hits = mission.advance(deltaTime: delta)
                let timedOut = deadline <= strike
                let context = "deadline=\(deadline), delta=\(delta)"
                XCTAssertEqual(mission.outcome, timedOut ? .lostTime : .lostCity, context)
                XCTAssertEqual(hits.count, timedOut ? 0 : 1, context)
                XCTAssertEqual(mission.standingCount, timedOut ? 1 : 0, context)
            }
        }
    }
    func testBuildingStrikesLandOnTheirPhaseDeadlineAcrossRefreshRates() {
        for damage in [0, 35, 70] {
            for hz in [60, 120] {
                var mission = BossMission(buildings: [.init(position: [0, -40])])
                mission.damageBoss(damage)
                let interval = mission.phase.buildingInterval
                let frames = Int((interval * Float(hz)).rounded())
                let step = 1 / Float(hz)
                let context = "\(mission.phase), \(hz) Hz"
                for _ in 1..<frames { _ = mission.advance(deltaTime: step) }
                XCTAssertEqual(mission.attackSerial, 0, context)
                XCTAssertEqual(mission.impendingAttack, .tail, context)
                _ = mission.advance(deltaTime: step)
                XCTAssertEqual(mission.attackSerial, 1, context)
                for _ in 0..<(9 * frames) { _ = mission.advance(deltaTime: step) }
                XCTAssertEqual(mission.attackSerial, 10, context)
                XCTAssertEqual(mission.outcome, .lostCity, context)
            }
        }
    }

    func testBossMovesAndCyclesAttacks() {
        var m = BossMission(buildings: [.init(position: .zero)], position: SIMD2(0,-25))
        let impacts = m.advance(deltaTime: 8)
        XCTAssertGreaterThan(m.position.y, -25)
        XCTAssertEqual(Array(impacts.prefix(3).map(\.attack)), [.tail, .fire, .shove])
        XCTAssertGreaterThan(m.remainingTime, 590)
    }
    func testPursuitWarnsAndStrikesThenReturnsToBuildings() {
        var m = BossMission(buildings: [.init(position: SIMD2(20, 0))], position: .zero)
        let player = SIMD2<Float>(0, 5)
        _ = m.advance(deltaTime: 0.1, playerPosition: player)
        XCTAssertTrue(m.isPursuing)
        XCTAssertEqual(m.warningPosition, player)
        _ = m.advance(deltaTime: 1.1, playerPosition: player)
        XCTAssertEqual(m.playerAttackSerial, 1)
        XCTAssertTrue(m.playerAttackHit)
        XCTAssertFalse(m.isPursuing)
        _ = m.advance(deltaTime: 1, playerPosition: player)
        XCTAssertFalse(m.isPursuing)
        XCTAssertNotNil(m.targetIndex)
    }
    func testPlayerCanDodgeLockedStrike() {
        var m = BossMission(buildings: [.init(position: SIMD2(20, 0))], position: .zero)
        _ = m.advance(deltaTime: 0.1, playerPosition: SIMD2(0, 5))
        _ = m.advance(deltaTime: 1.1, playerPosition: SIMD2(0, 12))
        XCTAssertEqual(m.playerAttackSerial, 1)
        XCTAssertFalse(m.playerAttackHit)
    }
    func testPursuitIsBoundedAndDoesNotStopCountdown() {
        var m = BossMission(buildings: [.init(position: SIMD2(0, -20))], position: .zero)
        _ = m.advance(deltaTime: 0.1, playerPosition: SIMD2(24, 0))
        XCTAssertTrue(m.isPursuing)
        for _ in 0..<60 {
            let fleeing = m.position + SIMD2<Float>(24, 0)
            _ = m.advance(deltaTime: 0.1, playerPosition: fleeing)
        }
        XCTAssertFalse(m.isPursuing)
        XCTAssertEqual(m.playerAttackSerial, 0)
        XCTAssertLessThan(m.remainingTime, 594)
        XCTAssertNotNil(m.targetIndex)
    }

    func testThreePhasesPreserveTenHitBuildings() {
        var mission = BossMission(buildings:[.init(position:[0,-5])],position:.zero)
        XCTAssertEqual(mission.phase,.initial)
        XCTAssertTrue(mission.damageBoss(35))
        XCTAssertEqual(mission.phase,.aggressive)
        XCTAssertTrue(mission.damageBoss(35))
        XCTAssertEqual(mission.phase,.desperate)
        XCTAssertGreaterThan(BossMission.Phase.initial.buildingInterval,BossMission.Phase.aggressive.buildingInterval)
        XCTAssertGreaterThan(BossMission.Phase.aggressive.buildingInterval,BossMission.Phase.desperate.buildingInterval)
        for _ in 0..<9 { XCTAssertEqual(mission.damageBuilding(0,attack:.tail)?.destroyed,false) }
        XCTAssertEqual(mission.damageBuilding(0,attack:.fire)?.destroyed,true)
    }

    func testCoverPreventsPursuitAndProtectsDuringLockedWarning() {
        var mission = BossMission(buildings:[.init(position:[20,0])],position:.zero)
        let player = SIMD2<Float>(0,5)
        _ = mission.advance(deltaTime:0.1,playerPosition:player,playerVisible:false)
        XCTAssertFalse(mission.isPursuing)
        _ = mission.advance(deltaTime:0.1,playerPosition:player)
        XCTAssertTrue(mission.isPursuing)
        XCTAssertNotNil(mission.warningPosition)
        _ = mission.advance(deltaTime:1.1,playerPosition:player,playerVisible:false)
        XCTAssertEqual(mission.playerAttackSerial,1)
        XCTAssertFalse(mission.playerAttackHit)
    }

    func testRewardBreakdownIsOnlyAvailableOnVictory() {
        var mission = BossMission(buildings:[.init(position:.zero),.init(position:[20,0])])
        XCTAssertEqual(mission.baseReward,0)
        XCTAssertEqual(mission.savedBuildingBonus,0)
        for _ in 0..<10 { _ = mission.damageBuilding(0,attack:.tail) }
        XCTAssertTrue(mission.damageBoss(100))
        XCTAssertEqual(mission.baseReward,500)
        XCTAssertEqual(mission.savedBuildingBonus,25)
        XCTAssertEqual(mission.reward,525)
        XCTAssertFalse(mission.damageBoss(1))
        XCTAssertEqual(mission.reward,525)
    }

    func testFullDowntownMissionPreservesDamageAndTimeInvariants() {
        let buildings = CityLayout.downtown.buildings.map { BossMission.Building(lot: $0) }
        var mission = BossMission(buildings: buildings)
        var observedHits = 0
        var destroyed = Set<Int>()
        for _ in 0..<610 {
            guard mission.outcome == .playing else { break }
            let before = mission.remainingTime
            let impacts = mission.advance(deltaTime: 1)
            observedHits += impacts.count
            for impact in impacts where impact.destroyed {
                XCTAssertTrue(destroyed.insert(impact.buildingIndex).inserted)
            }
            XCTAssertLessThanOrEqual(mission.remainingTime, before)
            XCTAssertGreaterThanOrEqual(mission.remainingTime, 0)
            XCTAssertEqual(mission.attackSerial, observedHits)
            XCTAssertEqual(mission.standingCount, buildings.count - destroyed.count)
            XCTAssertEqual(mission.buildings.reduce(0) { $0 + (100 - $1.health) }, observedHits * 10)
            XCTAssertTrue(mission.position.x.isFinite && mission.position.y.isFinite)
        }
        XCTAssertTrue(mission.outcome == .lostCity || mission.outcome == .lostTime)
        XCTAssertFalse(destroyed.isEmpty)
        let remaining = mission.remainingTime
        let hits = mission.attackSerial
        XCTAssertTrue(mission.advance(deltaTime: 60).isEmpty)
        XCTAssertEqual(mission.remainingTime, remaining)
        XCTAssertEqual(mission.attackSerial, hits)
        XCTAssertEqual(mission.reward, 0)
    }

    func testDowntownBossKeepsTurningClearanceUntilEveryFacadeFalls() {
        let game = GameState(bossMissionEnabled: true, bossLoseAtTimeout: false)
        guard var mission = game.bossMission else { return XCTFail("Missing downtown mission") }
        let lots = CityLayout.downtown.buildings
        var falling = [Int: Int]()
        var closest = Float.infinity
        var hitCount = 0
        for tick in 0..<9600 {
            let impacts = mission.advance(deltaTime: 0.1)
            for hit in impacts {
                hitCount += 1
                if hit.destroyed { falling[hit.buildingIndex] = tick }
            }
            for (i, lot) in lots.enumerated() where mission.buildings[i].health > 0 ||
                tick - (falling[i] ?? -100) < 12 {
                var lower = lot.position - lot.size / 2 - SIMD2(repeating: 0.5)
                var upper = lot.position + lot.size / 2 + SIMD2(repeating: 0.5)
                if lot.landmark == .shop { lower.x = lot.position.x - lot.size.x / 2 - 1.6 }
                if lot.landmark == .station { upper.x = lot.position.x + lot.size.x / 2 + 5.6 }
                let x = max(0, lower.x - mission.position.x, mission.position.x - upper.x)
                let z = max(0, lower.y - mission.position.y, mission.position.y - upper.y)
                closest = min(closest, hypot(x, z))
            }
            if mission.outcome != .playing { break }
        }
        XCTAssertGreaterThanOrEqual(closest, 13)
        XCTAssertEqual(mission.outcome, .lostCity)
        XCTAssertEqual(hitCount, 10 * lots.count)
    }

    func testPursuitAlongFacadeCannotLeadBossThroughWall() {
        let lot = BuildingLot(position: .zero, size: [20, 20], height: 15, style: 0)
        var mission = BossMission(buildings: [.init(lot: lot)], position: [-25, -16])
        let player = SIMD2<Float>(-16, -5)
        // The player's sightline passes beside the west wall. The wide body cannot follow.
        var chased = false
        var hit = false
        for _ in 0..<60 {
            hit = !mission.advance(deltaTime: 0.1, playerPosition: player).isEmpty || hit
            chased = mission.isPursuing || chased
            let dx = max(abs(mission.position.x) - 10.5, 0)
            let dz = max(abs(mission.position.y) - 10.5, 0)
            XCTAssertGreaterThanOrEqual(hypot(dx, dz), 13)
        }
        XCTAssertTrue(chased)
        XCTAssertTrue(hit)
        XCTAssertEqual(mission.playerAttackSerial, 0)
    }

    func testUnsafeSpawnAndSweptCornerBetweenClearEndpoints() throws {
        let game = GameState(bossMissionEnabled: true, bossStart: [-22, 20])
        let mission = try XCTUnwrap(game.bossMission)
        XCTAssertNotEqual(mission.position, [-22, 20])
        for wall in mission.buildings {
            let shape = try XCTUnwrap(wall.footprint)
            XCTAssertFalse(shape.blocks(from: mission.position, to: mission.position))
        }
        let shape = BossBuildingFootprint(lot: .init(position: .zero, size: [10, 10], height: 9, style: 0))
        let a = shape.upper + SIMD2<Float>(11.4, 6.5)
        let b = shape.upper + SIMD2<Float>(6.5, 11.4)
        XCTAssertFalse(shape.blocks(from: a, to: a))
        XCTAssertFalse(shape.blocks(from: b, to: b))
        XCTAssertTrue(shape.blocks(from: a, to: b))
    }

    func testFullDowntownVictoryFreezesAndRewardsSurvivingCity() {
        let buildings = CityLayout.downtown.buildings.map { BossMission.Building(lot: $0) }
        var mission = BossMission(buildings: buildings)
        for _ in 0..<60 { _ = mission.advance(deltaTime: 1) }
        XCTAssertGreaterThan(mission.standingCount, 0)
        XCTAssertTrue(mission.damageBoss(mission.health))
        XCTAssertEqual(mission.outcome, .won)
        let reward = mission.reward
        XCTAssertEqual(reward, 500 + mission.standingCount * 25)
        let hits = mission.attackSerial
        XCTAssertTrue(mission.advance(deltaTime: 600).isEmpty)
        XCTAssertFalse(mission.damageBoss(1))
        XCTAssertEqual(mission.attackSerial, hits)
        XCTAssertEqual(mission.reward, reward)
    }

    func testFreshMissionRestartsAndRejectsInvalidInput() {
        var m = BossMission(buildings: [.init(position: .zero)])
        XCTAssertEqual(m.advance(deltaTime: .nan), [])
        XCTAssertNil(m.damageBuilding(2, attack: .tail))
        XCTAssertFalse(m.damageBoss(-1))
        _ = m.damageBoss(100)
        m = BossMission(buildings: [.init(position: .zero)])
        XCTAssertEqual(m.outcome, .playing); XCTAssertEqual(m.health, 100); XCTAssertEqual(m.remainingTime, 600)
    }
}

final class BossMissionIntegrationTests: XCTestCase {

    // Controlled full-health encounters with perfect automatic aim, not a human
    // playtest or a traversal from the normal spawn. Report balance evidence
    // without forcing every stationary strategy to win.
    func testBossBlasterSustainedDamageIsBalanced() {
        let starter = Float(BossBlaster.pulse.damage) / BossBlaster.pulse.cooldown
        for weapon in [BossBlaster.rapid,.charged] {
            let rate = Float(weapon.damage)/weapon.cooldown
            XCTAssertGreaterThan(rate,starter)
            XCTAssertLessThanOrEqual(rate,starter*1.6)
            let shots = Int(ceil(100.0/Double(weapon.damage)))
            XCTAssertGreaterThanOrEqual(Float(shots-1)*weapon.cooldown,14)
        }
        XCTAssertLessThan(BossBlaster.rapid.cooldown,BossBlaster.pulse.cooldown)
        XCTAssertGreaterThan(BossBlaster.charged.damage,BossBlaster.rapid.damage)
    }

    func testFullHealthCombatReportsBalanceAndConservesDamage() {
        for weapon in BossBlaster.allCases {
            var game = GameState(bossMissionEnabled:true)
            game.money = weapon.price
            game.player.position = GameState.weaponShopPosition
            XCTAssertTrue(game.selectBlaster(weapon))
            game.player.position = SIMD2(0,-25)
            game.pickups = []
            var shots = 0
            var hits = 0
            var elapsed: Float = 0
            for _ in 0..<3600 {
                guard !game.isVictory, !game.isGameOver, let boss = game.bossMission else { break }
                let aim = heading(boss.position-game.player.position)
                let events = game.update(deltaTime:1.0/60,movement:.zero,cameraYaw:aim,fire:true)
                elapsed += 1.0/60
                for event in events {
                    if case let .shot(_,_,hit) = event {
                        shots += 1
                        if hit { hits += 1 }
                    }
                }
            }
            guard let boss = game.bossMission else { return XCTFail("No mission") }
            XCTAssertGreaterThan(hits,0)
            XCTAssertGreaterThanOrEqual(shots,hits)
            XCTAssertEqual(boss.health,max(0,100-hits*weapon.damage))
            XCTAssertEqual(game.money,game.isVictory ? boss.reward : 0)
            // Keep the proven starter encounter winnable. Upgrades must not
            // restore the previous five-second full-health victory.
            if weapon == .pulse { XCTAssertTrue(game.isVictory) }
            if game.isVictory && weapon != .pulse {
                XCTAssertGreaterThanOrEqual(elapsed,14)
            }
            let outcome = game.isVictory ? "win" : (game.isGameOver ? "loss" : "unfinished")
            print("BALANCE weapon=\(weapon.rawValue) outcome=\(outcome) elapsed=\(elapsed) shots=\(shots) hits=\(hits) bossHP=\(boss.health) playerHP=\(game.player.health) buildings=\(boss.standingCount)/\(boss.buildings.count) reward=\(game.money)")
        }
    }

    func testAllBlastersWinThroughRealFireInputAndRewardOnlyOnce() {
        for weapon in BossBlaster.allCases {
            var game = GameState(bossMissionEnabled:true,bossHealth:weapon.damage*3)
            // Fixed test starting positions, no synthetic boss damage or reward mutations.
            game.money = weapon.price
            game.player.position = GameState.weaponShopPosition
            XCTAssertTrue(game.selectBlaster(weapon))
            game.player.position = SIMD2(0,-25)
            game.pickups = []
            var hits = 0
            var shots = 0
            var elapsed: Float = 0
            for _ in 0..<180 {
                guard !game.isVictory, let boss = game.bossMission else { break }
                let aim = heading(boss.position-game.player.position)
                let events = game.update(deltaTime:1.0/60,movement:.zero,cameraYaw:aim,fire:true)
                elapsed += 1.0/60
                for event in events {
                    if case let .shot(_,_,hit) = event {
                        shots += 1
                        if hit { hits += 1 }
                    }
                }
            }
            XCTAssertTrue(game.isVictory,"Weapon: \(weapon)")
            XCTAssertEqual(hits,3,"Weapon: \(weapon)")
            XCTAssertGreaterThanOrEqual(shots,hits)
            XCTAssertGreaterThanOrEqual(elapsed,weapon.cooldown*2-0.02)
            guard let boss = game.bossMission else { return XCTFail("No boss") }
            XCTAssertEqual(game.money,boss.reward)
            XCTAssertEqual(boss.health,0)
            let paid = game.money
            for _ in 0..<30 {
                XCTAssertTrue(game.update(deltaTime:0.1,movement:.zero,cameraYaw:0,fire:true).isEmpty)
            }
            XCTAssertEqual(game.money,paid)
        }
    }

    func testTankAndHelicopterWinThroughEnterAndFire() {
        for id in [VehicleID.tank,.helicopter] {
            let spawn = Traffic.initialFleet[id]!.position
            // Both fixtures place the boss down the same unobstructed road.
            let bossPosition = spawn + SIMD2<Float>(0,id == .tank ? -18 : 18)
            var game = GameState(bossMissionEnabled:true,bossHealth:16,bossStart:bossPosition)
            game.pickups = []
            game.player.position = spawn+SIMD2<Float>(2.8,0)
            XCTAssertEqual(game.nearbyVehicle,id)
            _ = game.update(deltaTime:1.0/60,movement:.zero,cameraYaw:0,interact:true)
            XCTAssertEqual(game.drivenVehicle,id)
            var hits = 0
            for _ in 0..<120 {
                guard !game.isVictory, let boss = game.bossMission else { break }
                let aim = heading(boss.position-game.player.position)
                let events = game.update(deltaTime:1.0/60,movement:.zero,cameraYaw:aim,fire:true)
                for event in events {
                    if case .shot(_,_,true) = event { hits += 1 }
                }
            }
            XCTAssertTrue(game.isVictory,"Vehicle: \(id)")
            XCTAssertEqual(hits,2,"Vehicle: \(id)")
            XCTAssertEqual(game.money,game.bossMission?.reward)
        }
    }

    func testMissionEndCancelsPursuitAndPendingWarning() throws {
        let frame: Float = 1.0 / 60
        for distance: Float in [5.5, 10] {
            for finalHit in [true, false] {
                var game = GameState(bossMissionEnabled: true, bossHealth: 1, bossDuration: 0.02)
                game.pickups = []
                game.player.position = try XCTUnwrap(game.bossMission).position + [0, distance]
                game.update(deltaTime: frame, movement: .zero, cameraYaw: 0)
                let active = try XCTUnwrap(game.bossMission)
                XCTAssertTrue(active.isPursuing)
                XCTAssertEqual(active.isMoving, distance == 10)
                XCTAssertEqual(active.warningPosition != nil, distance == 5.5)

                game.update(deltaTime: frame, movement: .zero, cameraYaw: 0, fire: finalHit)
                let ended = try XCTUnwrap(game.bossMission)
                XCTAssertEqual(ended.outcome, finalHit ? .won : .lostTime)
                XCTAssertFalse(ended.isPursuing)
                XCTAssertFalse(ended.isMoving)
                XCTAssertNil(ended.warningPosition)
                XCTAssertEqual(ended.playerAttackSerial, 0)
                XCTAssertEqual(game.money, finalHit ? 500 + 25 * ended.standingCount : 0)
                XCTAssertTrue(game.update(deltaTime: 0.1, movement: .zero, cameraYaw: 0, fire: true).isEmpty)
                XCTAssertEqual(game.money, ended.reward)
            }
        }
    }

    func testConfigurableTimeoutAndNewGameRestoreDefaults() {
        var game = GameState(bossMissionEnabled:true,bossHealth:250,bossDuration:0.2)
        for _ in 0..<5 { _ = game.update(deltaTime:0.1,movement:.zero,cameraYaw:0) }
        XCTAssertTrue(game.isGameOver)
        XCTAssertEqual(game.bossMission?.outcome,.lostTime)
        XCTAssertFalse(game.isVictory)
        XCTAssertEqual(game.money,0)
        var untimed = GameState(bossMissionEnabled:true,bossDuration:0.2,bossLoseAtTimeout:false)
        for _ in 0..<5 { _ = untimed.update(deltaTime:0.1,movement:.zero,cameraYaw:0) }
        XCTAssertFalse(untimed.isGameOver)
        XCTAssertEqual(untimed.bossMission?.remainingTime,0)
        let fresh = GameState(bossMissionEnabled:true)
        XCTAssertEqual(fresh.bossMission?.health,100)
        XCTAssertEqual(fresh.bossMission?.remainingTime,600)
        XCTAssertEqual(fresh.ownedBlasters,[.pulse])
        XCTAssertEqual(fresh.money,0)
    }

    func testDestroyedBuildingIsRemovedFromCollisionLayout() {
        var game = GameState(bossMissionEnabled: true)
        let original = game.layout.buildings
        for _ in 0..<400 {
            game.update(deltaTime: 0.1, movement: .zero, cameraYaw: 0)
            if game.layout.buildings.count < original.count { break }
        }
        guard let mission = game.bossMission,
              let destroyed = mission.buildings.first(where: { $0.health == 0 }) else {
            return XCTFail("Boss should destroy a building within the initial simulation")
        }
        XCTAssertEqual(game.layout.buildings.count, mission.standingCount)
        XCTAssertFalse(game.layout.buildings.contains { $0.position == destroyed.position })
        XCTAssertEqual(GameState(bossMissionEnabled: true).layout.buildings.count, original.count)
    }
    func testOptInStartsBossInsteadOfLegacyEnemies() {
        var game = GameState(bossMissionEnabled: true)
        XCTAssertTrue(game.enemies.isEmpty)
        XCTAssertEqual(game.bossMission?.buildings.count, game.layout.buildings.count)
        XCTAssertFalse(game.isVictory)
        XCTAssertFalse(game.isGameOver)
        game.update(deltaTime: 0.1, movement: .zero, cameraYaw: 0)
        XCTAssertLessThan(game.bossMission?.remainingTime ?? 600, 600)
        XCTAssertNil(GameState().bossMission)
    }

    func testTankUsesCameraAimInBossMission() {
        var game = GameState(bossMissionEnabled: true)
        game.drivenVehicle = .tank
        game.player.position = game.vehicle(.tank).position
        let yaw = game.vehicle(.tank).yaw + .pi / 2
        let events = game.update(deltaTime: 1.0 / 60, movement: .zero, cameraYaw: yaw, fire: true)
        guard case let .shot(origin, end, _) = events.first else { return XCTFail("Expected vehicle shot") }
        let offset = end - origin
        if length(offset) > 0.01 {
            XCTAssertGreaterThan(dot(offset / length(offset), forward(yaw)), 0.93)
        }
    }

    func testBlasterPurchaseAndReselection() {
        var game = GameState(bossMissionEnabled: true)
        game.money = 100
        XCTAssertFalse(game.selectBlaster(.rapid))
        game.player.position = GameState.weaponShopPosition
        XCTAssertTrue(game.selectBlaster(.rapid))
        XCTAssertEqual(game.money, 0)
        XCTAssertEqual(game.selectedBlaster, .rapid)
        XCTAssertFalse(game.selectBlaster(.charged))
        XCTAssertTrue(game.selectBlaster(.pulse))
        XCTAssertTrue(game.selectBlaster(.rapid))
        XCTAssertEqual(game.money, 0)
        XCTAssertEqual(GameState(bossMissionEnabled: true).ownedBlasters, [.pulse])
    }

    func testChargedBlasterUsesBossDamagePipeline() {
        var game = GameState(bossMissionEnabled: true)
        game.money = 75
        game.player.position = GameState.weaponShopPosition
        XCTAssertTrue(game.selectBlaster(.charged))
        game.player.position = SIMD2(0, -25)
        let events = game.update(deltaTime: 1.0 / 60, movement: .zero, cameraYaw: 0, fire: true)
        XCTAssertEqual(game.bossMission?.health, 94)
        guard case .shot(_, _, true) = events.first else { return XCTFail("Expected boss hit") }
        _ = game.update(deltaTime: 0.1, movement: .zero, cameraYaw: 0, fire: true)
        XCTAssertEqual(game.bossMission?.health, 94)
    }

    func testExistingFireInputDamagesBoss() {
        var game = GameState(bossMissionEnabled: true)
        game.player.position = SIMD2(0, -25)
        let events = game.update(deltaTime: 1.0 / 60, movement: .zero, cameraYaw: 0, fire: true)
        XCTAssertEqual(game.bossMission?.health, 99)
        guard case .shot(_, _, true) = events.first else {
            return XCTFail("Expected boss hit using existing fire input")
        }
    }
}
