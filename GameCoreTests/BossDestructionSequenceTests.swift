import XCTest
@testable import GameCore

final class BossDestructionSequenceTests: XCTestCase {
    func testWarningsAndHitsMatchAcrossAnEntireBuildingCollapse() throws {
        let lot = BuildingLot(position: .zero, size: [16,18], height: 14, style: 2)
        var mission = BossMission(buildings: [.init(lot: lot)], position: [0,-23])
        var cue: BossMission.StrikeCue?
        var hits = 0
        var attacks = Set<Int>()
        for _ in 0..<1400 {
            let priorHealth = mission.buildings[0].health
            let impacts = mission.advance(deltaTime: 1.0/60)
            if let windup = mission.buildingWindup {
                XCTAssertEqual(windup.target, 0)
                XCTAssertEqual(priorHealth, mission.buildings[0].health)
                XCTAssertTrue((0...1).contains(windup.progress))
                if let cue { XCTAssertGreaterThan(windup.progress, cue.progress) }
                cue = windup
            }
            for impact in impacts {
                let lastCue = try XCTUnwrap(cue)
                XCTAssertEqual(impact.attack, lastCue.attack)
                XCTAssertEqual(impact.buildingIndex, lastCue.target)
                XCTAssertGreaterThan(lastCue.progress, 0.93)
                XCTAssertEqual(mission.buildings[0].lastStrike, impact.attack)
                XCTAssertEqual(mission.buildings[0].health, priorHealth - 10)
                hits += 1
                attacks.insert(impact.attack.rawValue)
                XCTAssertEqual(impact.destroyed, hits == 10)
                cue = nil
            }
            if mission.outcome != .playing { break }
        }
        XCTAssertEqual(hits, 10)
        XCTAssertEqual(attacks.count, 3)
        XCTAssertNil(mission.buildingWindup)
        XCTAssertEqual(mission.outcome, .lostCity)
    }

    func testWindupPosesAreDistinctAndPursuitCancelsBuildingCue() throws {
        var mission = BossMission(buildings: [.init(position: [0,-8])], position: .zero)
        var seen = Set<Int>()
        for _ in 0..<400 {
            _ = mission.advance(deltaTime: 1.0/60)
            guard let cue = mission.buildingWindup, (0.57...0.64).contains(cue.progress) else { continue }
            func pose(_ windup: BossMission.StrikeCue?) -> BossVisualMotion.Pose {
                BossVisualMotion.pose(time: 0, moving: false, warning: false, attack: nil,
                                      pulse: 0, healthPercent: 100, windup: windup)
            }
            let rest = pose(nil), ready = pose(cue)
            switch cue.attack {
            case .tail: XCTAssertLessThan(ready.tail, rest.tail - 0.30)
            case .fire: XCTAssertGreaterThan(ready.jaw, rest.jaw + 0.23)
            case .shove: XCTAssertGreaterThan(ready.armSwing, rest.armSwing + 0.4)
            }
            seen.insert(cue.attack.rawValue)
            if seen.count == 3 { break }
        }
        XCTAssertEqual(seen.count, 3)
        let health = mission.buildings[0].health
        _ = mission.advance(deltaTime: 0.01, playerPosition: [0,4], playerVisible: true)
        XCTAssertNil(mission.buildingWindup)
        XCTAssertNotNil(mission.warningPosition)
        XCTAssertEqual(mission.buildings[0].health, health)
    }

    func testSectionsFollowTheSameCollapseDeadlineAndKeepTextureSliceHeightsContinuous() {
        let cuts: [Float] = [-1, 4, 8, 14]
        let slices = (0..<3).compactMap { i in
            DestructionVisualPolicy.clippedHeight(center: 6.5, height: 11, to: cuts[i]...cuts[i+1])
        }
        XCTAssertEqual(slices, [1...4,4...8,8...12])
        XCTAssertNil(DestructionVisualPolicy.clippedHeight(center: 12.5, height: 1, to: 4...8))
        for tick in 0...120 {
            let age = Float(tick) / 100
            let states = (0..<3).map { DestructionVisualPolicy.sectionFall(age: age, level: $0) }
            XCTAssertGreaterThanOrEqual(states[0] + 0.00001, states[1])
            XCTAssertGreaterThanOrEqual(states[1] + 0.00001, states[2])
            XCTAssertTrue(states.allSatisfy { (0...1).contains($0) })
            if tick == 120 { for state in states { XCTAssertEqual(state, 1, accuracy: 0.00001) } }
        }
    }

    func testImpactAndDecalsStayOnAttackedSideOfOrdinaryBuildingsAndLandmarks() {
        for lot in CityLayout.downtown.buildings {
            for dir: SIMD2<Float> in [[1,0], [-1,0], [0,1], [0,-1], [1,1]] {
                let site = DestructionVisualPolicy.StrikeSurface(lot: lot, attacker: lot.position + dir*40)
                XCTAssertGreaterThan(site.normal.x * dir.x + site.normal.z * dir.y, 0)
                let size = site.markSize(severe: true)
                let p = site.markCenter(size: size)
                XCTAssertGreaterThanOrEqual(p.y - size / 2, -0.001)
                XCTAssertLessThanOrEqual(p.y + size / 2, site.height + 0.001)
                let side = site.normal.x != 0
                let wallDistance = side ? abs(site.point.x-lot.position.x) : abs(site.point.z-lot.position.y)
                XCTAssertEqual(wallDistance, (side ? lot.size.x : lot.size.y)/2, accuracy: 0.001)
                let lateral = side ? abs(p.z-lot.position.y) : abs(p.x-lot.position.x)
                XCTAssertLessThanOrEqual(lateral + size/2, site.width/2 + 0.001)
            }
        }
    }
}
