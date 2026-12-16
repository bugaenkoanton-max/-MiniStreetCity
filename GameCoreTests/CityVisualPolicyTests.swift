import XCTest
@testable import GameCore

final class CityVisualPolicyTests: XCTestCase {
    private let lot = BuildingLot(position: .zero, size: SIMD2(20, 16), height: 12, style: 0)

    func testDistanceUsesBuildingFootprintAndHysteresis() {
        XCTAssertTrue(CityVisualPolicy.useNearDetail(for: lot, viewpoint: SIMD3(79, 0, 0), wasNear: false))
        XCTAssertFalse(CityVisualPolicy.useNearDetail(for: lot, viewpoint: SIMD3(81, 0, 0), wasNear: false))
        XCTAssertTrue(CityVisualPolicy.useNearDetail(for: lot, viewpoint: SIMD3(81, 0, 0), wasNear: true))
        XCTAssertFalse(CityVisualPolicy.useNearDetail(for: lot, viewpoint: SIMD3(93, 0, 0), wasNear: true))
    }

    func testPedestrianRenderSweepMatchesSparseIDsAndRestartsEachFrame() {
        for ids in [Array(0..<20), [1, 4, 19], [0, 3, 18, 21], []] {
            let people = ids.map { PedestrianState(id: $0, position: [Float($0), 2]) }
            for _ in 0..<2 {
                var cursor = people.startIndex
                for slot in 0..<20 {
                    let original = people.first { $0.id == slot }
                    let indexed = CityVisualPolicy.nextPedestrian(in: people, for: slot, cursor: &cursor)
                    XCTAssertEqual(indexed?.id, original?.id)
                    XCTAssertEqual(indexed?.position, original?.position)
                }
                XCTAssertEqual(cursor, ids.filter { $0 < 20 }.count)
            }
        }
    }

    func testVerticalMovementRefreshesDetail() {
        XCTAssertTrue(CityVisualPolicy.shouldRefresh(previous: .zero, current: SIMD3(0, 4, 0)))
        XCTAssertFalse(CityVisualPolicy.shouldRefresh(previous: .zero, current: SIMD3(0, 3, 0)))
        XCTAssertTrue(CityVisualPolicy.shouldRefresh(previous: nil, current: .zero))
        XCTAssertFalse(CityVisualPolicy.shouldRefresh(previous: .zero, current: SIMD3(.nan, 0, 0)))
        XCTAssertTrue(CityVisualPolicy.useNearDetail(for: lot, viewpoint: SIMD3(78, 0, 0), wasNear: false))
        XCTAssertFalse(CityVisualPolicy.useNearDetail(for: lot, viewpoint: SIMD3(78, 30, 0), wasNear: false))
    }
}
