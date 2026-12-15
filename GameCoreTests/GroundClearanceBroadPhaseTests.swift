import XCTest
@testable import GameCore

final class GroundClearanceBroadPhaseTests: XCTestCase {
    func testHorizontalEarlyOutMatchesFullCircleClearance() {
        let city = CityLayout.downtown
        let changed = CityLayout(halfExtent: city.halfExtent, roadCenters: city.roadCenters,
                                 roadWidth: city.roadWidth,
                                 buildings: city.buildings.enumerated().filter { $0.offset % 2 == 0 }.map(\.element))
        var seed: UInt64 = 73261
        func coordinate() -> Float {
            seed = seed &* 6364136223846793005 &+ 1
            return Float((seed >> 40) & 0xffffff) / 0xffffff * 244 - 122
        }
        for layout in [city, changed] {
            for i in 0..<8_000 {
                let radius: Float = [PedestrianCrowd.radius, GameState.playerRadius, GameState.carRadius, 0][i % 4]
                let point = SIMD2<Float>(coordinate(), coordinate())
                XCTAssertEqual(layout.isClear(at: point, radius: radius), reference(at: point, radius: radius, in: layout))
            }
        }
    }

    func testTangencyAndDiagonalCornerRemainClearButTinyOverlapDoesNot() {
        let lot = BuildingLot(position: .zero, size: [8, 8], height: 5, style: 0)
        let city = CityLayout(halfExtent: 20, roadCenters: [0], roadWidth: 8, buildings: [lot])
        let tangent: Float = 5
        XCTAssertTrue(city.isClear(at: [tangent, 0], radius: 1))
        XCTAssertFalse(city.isClear(at: [tangent.nextDown, 0], radius: 1))
        XCTAssertTrue(city.isClear(at: [4.75, 4.75], radius: 1))
        XCTAssertFalse(city.isClear(at: [4.5, 4.5], radius: 1))
        XCTAssertTrue(city.isClear(at: [19, 0], radius: 1))
        XCTAssertFalse(city.isClear(at: [Float(19).nextUp, 0], radius: 1))
    }

    func testPaddedGroundPathCanLeaveOrFollowATouchingWallButCannotEnter() {
        let block = BuildingLot(position: .zero, size: [8, 8], height: 5, style: 0)
        let next = BuildingLot(position: [12, 0], size: [4, 4], height: 5, style: 0)
        let layout = CityLayout(halfExtent: 30, roadCenters: [0], roadWidth: 8, buildings: [block, next])
        XCTAssertEqual(layout.clearDistance(from: [5, 0], direction: [1, 0], maximum: 20, padding: 1), 4)
        XCTAssertEqual(layout.clearDistance(from: [5, 0], direction: [0, 1], maximum: 8, padding: 1), 8)
        XCTAssertEqual(layout.clearDistance(from: [5, 0], direction: [-1, 0], maximum: 8, padding: 1), 0)
        XCTAssertEqual(layout.clearDistance(from: [4.99, 0], direction: [1, 0], maximum: 8, padding: 1), 0)
        XCTAssertEqual(layout.clearDistance(from: [4, 0], direction: [1, 0], maximum: 8), 0)
    }

    private func reference(at position: SIMD2<Float>, radius: Float, in layout: CityLayout) -> Bool {
        guard abs(position.x) + radius <= layout.halfExtent,
              abs(position.y) + radius <= layout.halfExtent else { return false }
        for b in layout.buildings {
            let delta = position - b.position
            let gap = SIMD2(max(0,abs(delta.x) - b.size.x / 2), max(0,abs(delta.y) - b.size.y / 2))
            if dot(gap, gap) < radius * radius { return false }
        }
        return true
    }
}
