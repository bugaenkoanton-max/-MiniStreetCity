import XCTest
@testable import GameCore

final class PedestrianCrowdTests: XCTestCase {
    private let layout = CityLayout.downtown
    private let lot = BuildingLot(position: .zero, size: [16, 18], height: 14, style: 2)

    func testEvacuationFollowsWindupAndCancelsOnPursuit() {
        var mission = BossMission(buildings: [.init(lot: lot)], position: [0, -22.55])
        XCTAssertNil(mission.pedestrianDanger)
        _ = mission.advance(deltaTime: 1.1)
        XCTAssertNotNil(mission.pedestrianDanger)
        XCTAssertEqual(mission.buildings[0].health, 100)
        _ = mission.advance(deltaTime: 0.05, playerPosition: [0, -26])
        XCTAssertTrue(mission.isPursuing)
        XCTAssertNil(mission.pedestrianDanger)
    }

    func testCollapseKeepsOriginalFootprintAfterLotRemoval() throws {
        var mission = BossMission(buildings: [.init(lot: lot), .init(position: [80, 80])],
                                  position: [0, -22.55])
        mission.damageBuilding(0, attack: .tail)
        XCTAssertNotNil(mission.pedestrianDanger)
        _ = mission.advance(deltaTime: 0.4)
        XCTAssertNil(mission.pedestrianDanger)
        for _ in 0..<9 { mission.damageBuilding(0, attack: .shove) }
        let empty = CityLayout(halfExtent: 100, roadCenters: [0], roadWidth: 10, buildings: [])
        var crowd = PedestrianCrowd(layout: empty, fleet: [:], enabled: false)
        crowd.members = [PedestrianState(id: 0, position: [0, -9.35])]
        for _ in 0..<24 {
            let danger = try XCTUnwrap(mission.collapsingFootprint)
            XCTAssertEqual(danger.lower, BossBuildingFootprint(lot: lot).lower)
            crowd.update(delta: 0.05, layout: empty, fleet: [:], player: nil,
                         boss: mission.position, collapse: danger)
            XCTAssertLessThan(crowd.members[0].position.y, -9.35)
            _ = mission.advance(deltaTime: 0.05)
        }
        XCTAssertGreaterThan(abs(crowd.members[0].position.x), 2)
        _ = mission.advance(deltaTime: 0.01)
        XCTAssertNil(mission.collapsingFootprint)
    }

    func testNewStrikeDoesNotEndEvacuationOfPreviousBuilding() {
        let next = BuildingLot(position: [42, 0], size: [16, 18], height: 14, style: 2)
        var mission = BossMission(buildings: [.init(lot: lot, health: 10), .init(lot: next)])
        mission.damageBuilding(0, attack: .tail)
        mission.damageBuilding(1, attack: .shove)
        let street = CityLayout(halfExtent: 100, roadCenters: [0], roadWidth: 10, buildings: [next])
        var crowd = PedestrianCrowd(layout: street, fleet: [:], enabled: false)
        crowd.members = [PedestrianState(id: 0, position: [0, -10]),
                         PedestrianState(id: 1, position: [42, 10])]
        crowd.update(delta: 0.05, layout: street, fleet: [:], player: nil, boss: nil,
                     danger: mission.pedestrianDanger, collapse: mission.collapsingFootprint)
        XCTAssertLessThan(crowd.members[0].position.y, -10)
        XCTAssertGreaterThan(crowd.members[1].position.y, 10)
        XCTAssertTrue(crowd.members.allSatisfy { $0.shielding > 0 })
    }

    func testPeopleBetweenWallAndBossSeparateAndKeepClearOfParkedCar() {
        let street = CityLayout(halfExtent: 100, roadCenters: [0], roadWidth: 10, buildings: [lot])
        var crowd = PedestrianCrowd(layout: street, fleet: [:], enabled: false)
        crowd.members = [PedestrianState(id: 0, position: [0.4, -10]),
                         PedestrianState(id: 1, position: [-0.4, -10])]
        let car = CarState(position: [3, -11])
        for _ in 0..<22 {
            crowd.update(delta: 0.05, layout: street, fleet: [.lada: car], player: nil,
                         boss: [0, -22.55], danger: BossBuildingFootprint(lot: lot))
            let left = crowd.members[1].position, right = crowd.members[0].position
            XCTAssertGreaterThanOrEqual(length(left - right), 2 * PedestrianCrowd.radius)
            for point in [left, right] {
                XCTAssertLessThanOrEqual(point.y, -10)
                XCTAssertGreaterThanOrEqual(length(point - car.position), GameState.carRadius + PedestrianCrowd.radius)
                XCTAssertTrue(street.isClear(at: point, radius: PedestrianCrowd.radius))
            }
        }
        XCTAssertLessThan(crowd.members[1].position.x, -2)
        XCTAssertGreaterThan(crowd.members[0].position.x, 0.4)
    }

    func testShieldingIsLocalAndFadesBackToWalking() {
        let street = CityLayout(halfExtent: 100, roadCenters: [0], roadWidth: 10, buildings: [lot])
        var crowd = PedestrianCrowd(layout: street, fleet: [:], enabled: false)
        crowd.members = [
            PedestrianState(id: 0, position: [10, 11], lane: 10),
            PedestrianState(id: 1, position: [15, 0], lane: 15)
        ]
        for tick in 1...4 {
            crowd.update(delta: 0.05, layout: street, fleet: [:], player: nil, boss: nil,
                         danger: BossBuildingFootprint(lot: lot))
            XCTAssertEqual(crowd.members[0].shielding, Float(tick) * 0.25)
            XCTAssertEqual(crowd.members[0].activity, .fleeing)
            XCTAssertEqual(crowd.members[1].shielding, 0)
            XCTAssertEqual(crowd.members[1].activity, .walking)
        }
        XCTAssertGreaterThan(crowd.members[0].position.x, 10)
        XCTAssertGreaterThan(crowd.members[0].position.y, 11)
        for _ in 0..<35 {
            crowd.update(delta: 0.05, layout: street, fleet: [:], player: nil, boss: nil)
        }
        XCTAssertEqual(crowd.members[0].shielding, 0)
        XCTAssertEqual(crowd.members[0].activity, .walking)
    }

    func testDowntownPedestriansReactBeforeFirstHitAndResetWithMission() {
        var game = GameState(bossMissionEnabled: true)
        for _ in 0..<100 {
            game.update(deltaTime: 0.05, movement: .zero, cameraYaw: 0)
            if game.pedestrians.contains(where: { $0.shielding > 0 }) { break }
        }
        XCTAssertTrue(game.pedestrians.contains(where: { $0.shielding > 0 }))
        XCTAssertEqual(game.bossMission?.attackSerial, 0)
        game = GameState(bossMissionEnabled: true)
        XCTAssertTrue(game.pedestrians.allSatisfy { $0.shielding == 0 })
    }

    func testEscapeContinuesAcrossAlarmBoundaryWithoutReversing() {
        let street = CityLayout(halfExtent: 100, roadCenters: [0], roadWidth: 10, buildings: [lot])
        var crowd = PedestrianCrowd(layout: street, fleet: [:], enabled: false)
        crowd.members = [PedestrianState(id: 0, position: [0, -15.49])]
        for _ in 0..<20 {
            let previous = crowd.members[0].position
            crowd.update(delta: 0.05, layout: street, fleet: [:], player: nil,
                         boss: [0, -22.55], danger: BossBuildingFootprint(lot: lot))
            XCTAssertGreaterThan(crowd.members[0].position.x, previous.x)
            XCTAssertLessThanOrEqual(crowd.members[0].position.y, previous.y)
        }
        XCTAssertEqual(crowd.members[0].shielding, 1)
    }

    func testCrowdSpawnsClearAndKeepsStableIdentifiers() {
        let crowd = PedestrianCrowd(layout: layout, fleet: Traffic.initialFleet, enabled: true)
        XCTAssertGreaterThanOrEqual(crowd.members.count, 12)
        XCTAssertLessThanOrEqual(crowd.members.count, 20)
        XCTAssertEqual(Set(crowd.members.map(\.id)).count, crowd.members.count)
        XCTAssertTrue(crowd.members.allSatisfy { layout.isClear(at: $0.position, radius: PedestrianCrowd.radius) })
        XCTAssertTrue(GameState().pedestrians.isEmpty)
    }

    func testPedestrianMovesAwayFromBossWithoutEnteringBuilding() {
        var crowd = PedestrianCrowd(layout: layout, fleet: [:], enabled: false)
        crowd.members = [PedestrianState(id: 0, position: SIMD2(6.3,0))]
        let threat = SIMD2<Float>(6.3,-5)
        let before = length(crowd.members[0].position - threat)
        for _ in 0..<20 { crowd.update(delta: 0.05, layout: layout, fleet: [:], player: nil, boss: threat) }
        XCTAssertEqual(crowd.members[0].activity, .fleeing)
        XCTAssertGreaterThan(length(crowd.members[0].position - threat), before)
        XCTAssertTrue(layout.isClear(at: crowd.members[0].position, radius: PedestrianCrowd.radius))
    }

    func testWalkersPassParkedCarsAndReturnToTheirLane() {
        for (vehicle, axis): (VehicleID, Int) in [(.cityCar, 1), (.cityCar, 0), (.lada, 1)] {
            let center: SIMD2<Float> = axis == 1 ? [6.3, 0] : [0, 6.3]
            let fleet = [vehicle: CarState(position: center)]
            for (id, direction): (Int, Float) in [(0, 1), (1, -1)] {
                var crowd = PedestrianCrowd(layout: layout, fleet: fleet, enabled: false)
                var start = center
                start[axis] = -4 * direction
                crowd.members = [PedestrianState(id: id, position: start, routeAxis: axis,
                                                 lane: 6.3, direction: direction)]
                for _ in 0..<300 {
                    crowd.update(delta: 0.05, layout: layout, fleet: fleet, player: nil, boss: nil)
                    XCTAssertFalse(crowd.obstructs(center, yaw: 0, primary: vehicle == .cityCar))
                }
                let end = crowd.members[0].position
                XCTAssertGreaterThan(end[axis] * direction, 3, "\(vehicle) axis \(axis) direction \(direction)")
                XCTAssertEqual(end[1 - axis], 6.3, accuracy: 0.5)
            }
        }
    }

    func testMovingTrafficThreatIsDirectionalAndParkedCarDoesNotScare() {
        guard var car = Traffic.initialFleet[.cityCar] else { return XCTFail("Missing primary car") }
        car.position = .zero
        car.yaw = 0
        car.speed = 0
        XCTAssertNil(PedestrianCrowd.trafficThreat(person:[0,-5],car:car))
        car.speed = 10
        XCTAssertNotNil(PedestrianCrowd.trafficThreat(person:[0,-5],car:car))
        XCTAssertNil(PedestrianCrowd.trafficThreat(person:[0,5],car:car))
        XCTAssertNil(PedestrianCrowd.trafficThreat(person:[8,-5],car:car))
        car.speed = -10
        XCTAssertNotNil(PedestrianCrowd.trafficThreat(person:[0,5],car:car))
        car.altitude = 4
        XCTAssertNil(PedestrianCrowd.trafficThreat(person:[0,5],car:car))
    }

    func testContactAlertsNearbyPeopleButNotDistantCrowd() {
        var crowd = PedestrianCrowd(layout: layout, fleet: [:], enabled: false)
        crowd.members = [
            PedestrianState(id:0,position:[0,-2.5]),
            PedestrianState(id:1,position:[3,-2.5]),
            PedestrianState(id:2,position:[10,0])
        ]
        crowd.alertContact(at:.zero,yaw:0,primary:true)
        crowd.update(delta:0.05,layout:layout,fleet:[:],player:nil,boss:nil)
        XCTAssertEqual(crowd.members[1].activity,.fleeing)
        XCTAssertEqual(crowd.members[2].activity,.walking)
        for _ in 0..<80 { crowd.update(delta:0.05,layout:layout,fleet:[:],player:nil,boss:nil) }
        XCTAssertNotEqual(crowd.members[1].activity,.fleeing)
    }

    func testContactBlocksVehicleAndTriggersBriefNonGraphicReaction() {
        var crowd = PedestrianCrowd(layout: layout, fleet: [:], enabled: false)
        crowd.members = [PedestrianState(id: 0, position: SIMD2(0,-2.5))]
        XCTAssertTrue(crowd.obstructs(.zero, yaw: 0, primary: true))
        XCTAssertFalse(crowd.obstructs(SIMD2(5,0), yaw: 0, primary: true))
        crowd.alertContact(at: .zero, yaw: 0, primary: true)
        XCTAssertEqual(crowd.members[0].activity, .startled)
        XCTAssertEqual(crowd.members[0].speed, 0)
        for _ in 0..<16 { crowd.update(delta: 0.05, layout: layout, fleet: [:], player: nil, boss: nil) }
        XCTAssertEqual(crowd.members[0].activity, .fleeing)
        XCTAssertLessThan(crowd.members[0].position.y, -2.5)
    }

    func testDrivingForwardAndReversingStopsBeforePedestrianAndUsesImpactSpeed() throws {
        for speed: Float in [9, -6] {
            var game = GameState(bossMissionEnabled: true)
            let gap = CityCarFootprint.halfLength + PedestrianCrowd.radius + 0.02
            let offset = SIMD2<Float>(0, speed > 0 ? gap : -gap)
            let person = try XCTUnwrap(game.pedestrians.first {
                CityCarFootprint(center: $0.position + offset, yaw: 0).isClear(in: layout)
            })
            let start = person.position + offset
            game.car = CarState(position: start, speed: speed)
            game.drivenVehicle = .cityCar
            game.player.position = start
            game.update(deltaTime: 1.0 / 60, movement: .zero, cameraYaw: 0)
            XCTAssertEqual(game.car.position, start)
            XCTAssertEqual(game.car.speed, 0)
            for _ in 0..<7 { game.update(deltaTime: 0.05, movement: .zero, cameraYaw: 0) }
            let reacted = try XCTUnwrap(game.pedestrians.first { $0.id == person.id })
            XCTAssertEqual(reacted.activity, .startled)
            XCTAssertEqual(reacted.position, person.position)
            XCTAssertEqual(reacted.contactPose().progress, 1, accuracy: 0.01)
        }
    }

    func testLightContactStaysUprightAndRepeatedPressureCannotTrapPedestrian() {
        for speed: Float in [4.9, 5] {
            var crowd = PedestrianCrowd(layout: layout, fleet: [:], enabled: false)
            crowd.members = [PedestrianState(id: 0, position: [0, -2.5])]
            for tick in 1...32 {
                crowd.alertContact(at: .zero, yaw: 0, primary: true, speed: speed)
                crowd.update(delta: 0.05, layout: layout, fleet: [:], player: nil, boss: nil)
                let person = crowd.members[0]
                if speed < 5 { XCTAssertEqual(person.contactPose().progress, 0) }
                if tick == 10 { XCTAssertEqual(person.activity, speed < 5 ? .fleeing : .startled) }
                if tick == 26 {
                    XCTAssertEqual(person.activity, .fleeing)
                    XCTAssertEqual(person.contactPose().progress, 0)
                }
            }
            XCTAssertLessThan(crowd.members[0].position.y, -2.5)
        }
    }

    func testHardContactAlertsWitnessesWithoutSpreadingTheFallOrChainingAlarm() {
        var crowd = PedestrianCrowd(layout: layout, fleet: [:], enabled: false)
        crowd.members = [0, 3, 6].map { PedestrianState(id: $0, position: [Float($0), -2]) }
        crowd.alertContact(at: .zero, yaw: 0, primary: false, speed: 8)
        for _ in 0..<7 { crowd.update(delta: 0.05, layout: layout, fleet: [:], player: nil, boss: nil) }
        XCTAssertGreaterThan(crowd.members[0].contactPose().progress, 0)
        XCTAssertEqual(crowd.members[1].activity, .fleeing)
        XCTAssertEqual(crowd.members[2].activity, .walking)
        XCTAssertTrue(crowd.members.dropFirst().allSatisfy { $0.contactPose().progress == 0 })
    }
}
