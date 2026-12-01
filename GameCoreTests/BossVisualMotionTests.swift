import XCTest
@testable import GameCore

final class BossVisualMotionTests: XCTestCase {
    func testAttackPosesAndWarning() {
        let fire = BossVisualMotion.pose(time: 1,moving:false,warning:false,attack:.fire,pulse:1,healthPercent:100)
        let rest = BossVisualMotion.pose(time: 1,moving:false,warning:false,attack:nil,pulse:0,healthPercent:100)
        let warning = BossVisualMotion.pose(time: 1,moving:false,warning:true,attack:nil,pulse:0,healthPercent:100)
        XCTAssertGreaterThan(fire.jaw,rest.jaw)
        XCTAssertGreaterThan(warning.jaw,rest.jaw)
        XCTAssertEqual(rest.stride,0)
        let tail = BossVisualMotion.pose(time: 1,moving:false,warning:false,attack:.tail,pulse:1,healthPercent:100)
        XCTAssertGreaterThan(tail.tail,rest.tail)
    }
    func testTravelControlsGaitAndJawOpensDownward() {
        let quarter = BossVisualMotion.gaitCycleMeters / 4
        func walk(_ distance: Float) -> BossVisualMotion.Pose {
            BossVisualMotion.pose(time: 5, moving: true, warning: false, attack: nil,
                                  pulse: 0, healthPercent: 100, distanceWalked: distance)
        }
        XCTAssertGreaterThan(walk(quarter).stride, 0)
        XCTAssertLessThan(walk(3 * quarter).stride, 0)
        XCTAssertEqual(walk(quarter).stride, walk(quarter * 5).stride, accuracy: 0.0001)
        let fire = BossVisualMotion.pose(time: 0, moving: false, warning: false, attack: .fire,
                                         pulse: 1, healthPercent: 100)
        // A bite tip at negative Z moves toward negative Y when the jaw opens.
        XCTAssertLessThan(sin(fire.jawPitch), 0)
    }

    func testFireChargeBands() {
        XCTAssertEqual(BossVisualMotion.chargeBand(impending:.fire,active:nil,pulse:0,defeated:false),1)
        XCTAssertEqual(BossVisualMotion.chargeBand(impending:nil,active:.fire,pulse:1,defeated:false),2)
        XCTAssertEqual(BossVisualMotion.chargeBand(impending:.tail,active:.fire,pulse:0,defeated:false),0)
        XCTAssertEqual(BossVisualMotion.chargeBand(impending:.fire,active:.fire,pulse:1,defeated:true),0)
    }

    func testImpendingAttackDoesNotChangeDamageCadence() {
        var mission=BossMission(buildings:[.init(position:SIMD2(0,-5))],position:.zero)
        var sawTail=false, sawFire=false
        for _ in 0..<40 {
            _=mission.advance(deltaTime:0.1)
            sawTail = sawTail || mission.impendingAttack == .tail
            sawFire = sawFire || mission.impendingAttack == .fire
        }
        XCTAssertTrue(sawTail)
        XCTAssertTrue(sawFire)
        XCTAssertEqual(mission.attackSerial,2)
        XCTAssertEqual(mission.buildings[0].health,80)
    }

    func testDefeatAndFiniteMotion() {
        let pose = BossVisualMotion.pose(time: 1,moving:true,warning:false,attack:nil,pulse:0,healthPercent:0,defeated:1)
        XCTAssertEqual(pose.stride,0)
        XCTAssertGreaterThan(pose.lean,1)
        XCTAssertTrue(BossVisualMotion.tailJoint(time:.nan,index:4,attack:.nan).isFinite)
        XCTAssertNotEqual(BossVisualMotion.tailJoint(time:1,index:0,attack:0),BossVisualMotion.tailJoint(time:1,index:4,attack:0))
    }
}
