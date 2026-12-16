import XCTest
@testable import GameCore

final class MissionStandingCountTests: XCTestCase {
    func testStandingBuildingsRemainAccurateThroughBothOutcomes() {
        var mission = BossMission(buildings: [
            .init(position: [0, 0], health: 25),
            .init(position: [0, 10], health: 20),
        ])
        XCTAssertEqual(mission.standingCount, 2)
        for count in [2, 2, 1] {
            XCTAssertNotNil(mission.damageBuilding(0, attack: BossMission.Attack.allCases[0]))
            XCTAssertEqual(mission.standingCount, count)
            XCTAssertEqual(mission.standingCount, mission.buildings.filter { $0.health > 0 }.count)
        }
        XCTAssertNil(mission.damageBuilding(0, attack: BossMission.Attack.allCases[0]))
        XCTAssertEqual(mission.cityPercent, 50)

        var winningCopy = mission
        XCTAssertTrue(winningCopy.damageBoss(100))
        XCTAssertEqual(winningCopy.outcome, .won)
        XCTAssertEqual(winningCopy.savedBuildingBonus, 25)
        XCTAssertEqual(mission.outcome, .playing)

        XCTAssertNotNil(mission.damageBuilding(1, attack: BossMission.Attack.allCases[0]))
        XCTAssertEqual(mission.standingCount, 1)
        XCTAssertNotNil(mission.damageBuilding(1, attack: BossMission.Attack.allCases[0]))
        XCTAssertEqual(mission.standingCount, 0)
        XCTAssertEqual(mission.cityPercent, 0)
        XCTAssertEqual(mission.outcome, .lostCity)
        XCTAssertEqual(mission.reward, 0)
    }
}
