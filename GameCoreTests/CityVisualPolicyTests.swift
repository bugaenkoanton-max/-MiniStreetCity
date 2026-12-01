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

    func testVerticalMovementRefreshesDetail() {
        XCTAssertTrue(CityVisualPolicy.shouldRefresh(previous: .zero, current: SIMD3(0, 4, 0)))
        XCTAssertFalse(CityVisualPolicy.shouldRefresh(previous: .zero, current: SIMD3(0, 3, 0)))
        XCTAssertTrue(CityVisualPolicy.shouldRefresh(previous: nil, current: .zero))
        XCTAssertFalse(CityVisualPolicy.shouldRefresh(previous: .zero, current: SIMD3(.nan, 0, 0)))
        XCTAssertTrue(CityVisualPolicy.useNearDetail(for: lot, viewpoint: SIMD3(78, 0, 0), wasNear: false))
        XCTAssertFalse(CityVisualPolicy.useNearDetail(for: lot, viewpoint: SIMD3(78, 30, 0), wasNear: false))
    }
}
