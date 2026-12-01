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
    func testBossMovesAndCyclesAttacks() {
        var m = BossMission(buildings: [.init(position: .zero)], position: SIMD2(0,-25))
        let impacts = m.advance(deltaTime: 8)
        XCTAssertGreaterThan(m.position.y, -25)
        XCTAssertEqual(Array(impacts.prefix(3).map(\.attack)), [.tail, .fire, .shove])
        XCTAssertGreaterThan(m.remainingTime, 590)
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
