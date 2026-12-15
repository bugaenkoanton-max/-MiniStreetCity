import XCTest
@testable import GameCore

final class CrowdFootprintTests: XCTestCase {
    func testObstructionMatchesRectangularAndCircularReference() {
        let empty = CityLayout(halfExtent: 100, roadCenters: [0], roadWidth: 10, buildings: [])
        var crowd = PedestrianCrowd(layout: empty, fleet: [:], enabled: false)
        let center: SIMD2<Float> = [8, -3]
        XCTAssertFalse(crowd.obstructs(center, yaw: 0, primary: true))
        for turn in 0..<8 {
            let yaw = Float(turn) * .pi / 4
            let body = CityCarFootprint(center: center, yaw: yaw)
            for x in -12...12 {
                for y in -12...12 {
                    let point = center + SIMD2(Float(x) * 0.25, Float(y) * 0.25)
                    crowd.members = [PedestrianState(id: 0, position: point)]
                    XCTAssertEqual(crowd.obstructs(center, yaw: yaw, primary: true),
                                   body.overlaps(circleAt: point, radius: PedestrianCrowd.radius))
                    XCTAssertEqual(crowd.obstructs(center, yaw: yaw, primary: false),
                                   length(point - center) < GameState.carRadius + PedestrianCrowd.radius)
                }
            }
        }
    }

    func testCrowdUsesCurrentPoseForCollisionOnEachTick() {
        let empty = CityLayout(halfExtent: 100, roadCenters: [0], roadWidth: 10, buildings: [])
        var crowd = PedestrianCrowd(layout: empty, fleet: [:], enabled: false)
        crowd.members = [PedestrianState(id: 0, position: [0, 3], yaw: 0, lane: 0, direction: -1)]
        let initial: SIMD2<Float> = [0, 3]
        let elsewhere = CarState(position: [12, 0], yaw: 0)
        crowd.update(delta: 0.05, layout: empty, fleet: [.cityCar: elsewhere], player: nil, boss: nil)
        XCTAssertLessThan(crowd.members[0].position.y, initial.y)
        let near = CarState(position: [0, 0.27], yaw: 0)
        let body = CityCarFootprint(center: near.position, yaw: near.yaw)
        for _ in 0..<12 {
            crowd.update(delta: 0.05, layout: empty, fleet: [.cityCar: near], player: nil, boss: nil)
            XCTAssertFalse(body.overlaps(circleAt: crowd.members[0].position, radius: PedestrianCrowd.radius))
        }
        let beforeMove = crowd.members[0].position
        for _ in 0..<4 {
            crowd.update(delta: 0.05, layout: empty, fleet: [.cityCar: elsewhere], player: nil, boss: nil)
        }
        XCTAssertLessThan(crowd.members[0].position.y, beforeMove.y)
    }
}
