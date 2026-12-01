import XCTest
@testable import GameCore

final class PedestrianCrowdTests: XCTestCase {
    private let layout = CityLayout.downtown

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
}
