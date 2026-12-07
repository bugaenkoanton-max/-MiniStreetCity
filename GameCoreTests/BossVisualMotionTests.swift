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

    func testBundledBossLegsKeepLoadedSoleMarkersPlantedDuringStraightTravel() throws {
        struct Rig: Decodable {
            let joints: [String]
            let restTranslations: [[Float]]
            let anchors: [String: [Float]]
        }
        let project = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: project.appendingPathComponent("MiniStreetCity/boss-reptile-rig.json"))
        let rig = try JSONDecoder().decode(Rig.self, from: data)
        var world = [String: SIMD2<Float>]()
        for (path, translation) in zip(rig.joints, rig.restTranslations) {
            let parent = path.split(separator: "/").dropLast().joined(separator: "/")
            world[path] = (world[parent] ?? .zero) + SIMD2(translation[1], translation[2])
        }
        let cycle = BossVisualMotion.gaitCycleMeters
        let samples = 256
        let travel = cycle / Float(samples)
        func rotate(_ v: SIMD2<Float>, _ angle: Float) -> SIMD2<Float> {
            [v.x * cos(angle) - v.y * sin(angle), v.x * sin(angle) + v.y * cos(angle)]
        }
        for side in ["left", "right"] {
            func joint(_ name: String) throws -> SIMD2<Float> {
                try XCTUnwrap(world.first { $0.key.hasSuffix("/boss_\(side)_\(name)") }?.value)
            }
            let hip = try joint("leg"), knee = try joint("knee"), ankle = try joint("foot")
            let marker = try XCTUnwrap(rig.anchors["boss_\(side)_sole"])
            let sole = SIMD2(marker[1], marker[2])
            let leg = try XCTUnwrap(BossVisualMotion.Leg(thigh: knee - hip, shin: ankle - knee))
            var gait = BossVisualMotion.Gait()
            gait.advance(travel: 0, walking: true, delta: 0.2)
            var plantedZ: Float?
            var loaded = 0
            var highest: Float = 0
            for sample in 0..<(2 * samples) {
                let right = side == "right"
                let offset = gait.footOffset(right: right)
                let pitch = leg.pitches(offset: offset)
                let lowerPitch = pitch.x + pitch.y
                let point = hip + rotate(knee - hip, pitch.x) + rotate(ankle - knee, lowerPitch)
                    + rotate(sole - ankle, lowerPitch + pitch.z)
                XCTAssertEqual(point.x - sole.x, offset.x, accuracy: 0.0001)
                XCTAssertEqual(point.y - sole.y, offset.y, accuracy: 0.0001)
                XCTAssertEqual(lowerPitch + pitch.z, 0, accuracy: 0.00001)
                XCTAssertGreaterThanOrEqual(point.x, -0.0001)
                highest = max(highest, point.x - sole.x)
                if offset.x == 0 {
                    let worldZ = point.y - Float(sample) * travel
                    if let plantedZ { XCTAssertEqual(worldZ, plantedZ, accuracy: 0.001) }
                    plantedZ = plantedZ ?? worldZ
                    loaded += 1
                } else {
                    XCTAssertEqual(gait.footOffset(right: !right).x, 0)
                    plantedZ = nil
                }
                gait.advance(travel: travel, walking: true, delta: 1.0 / 60)
            }
            XCTAssertEqual(highest, 0.72, accuracy: 0.001)
            XCTAssertEqual(Float(loaded) / Float(2 * samples), 0.60, accuracy: 0.01)
        }
    }

    func testHaltedGaitSettlesWithoutMovingItsTravelPhase() {
        var gait = BossVisualMotion.Gait()
        let cycle = BossVisualMotion.gaitCycleMeters
        gait.advance(travel: cycle * 0.8, walking: true, delta: 0.2)
        let raised = gait.footOffset(right: false)
        XCTAssertGreaterThan(raised.x, 0.7)
        gait.advance(travel: 0, walking: false, delta: 0.1)
        XCTAssertEqual(gait.footOffset(right: false).x, raised.x / 2, accuracy: 0.0001)
        gait.advance(travel: 0, walking: false, delta: 0.1)
        XCTAssertEqual(gait.footOffset(right: false), .zero)
        XCTAssertEqual(gait.footOffset(right: true), .zero)
        XCTAssertEqual(gait.distance, cycle * 0.8, accuracy: 0.0001)
        gait.advance(travel: cycle * 0.4, walking: true, delta: 0.2)
        XCTAssertEqual(gait.distance, cycle * 0.2, accuracy: 0.0001)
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
        XCTAssertEqual(pose.fallPitch, pose.lean)
        XCTAssertTrue(BossVisualMotion.tailJoint(time:.nan,index:4,attack:.nan).isFinite)
        XCTAssertNotEqual(BossVisualMotion.tailJoint(time:1,index:0,attack:0),BossVisualMotion.tailJoint(time:1,index:4,attack:0))
    }
}
