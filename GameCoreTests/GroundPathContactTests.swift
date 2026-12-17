import XCTest
@testable import GameCore

final class GroundPathContactTests: XCTestCase {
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

}
