import XCTest
@testable import GameCore

final class CityPlantingTests: XCTestCase {
    func testDowntownBedsKeepWalkwaysAndBuildingCrownsClear() {
        let layout = CityLayout.downtown
        let sites = CityPlanting.sites(in: layout)
        XCTAssertEqual(sites.count, 50)
        XCTAssertEqual(Set(sites.map(\.position)).count, sites.count)
        XCTAssertEqual(Set(sites.map(\.tree)), Set(CityPlanting.Tree.allCases))
        XCTAssertEqual(Set(sites.map(\.alternateShrub)), [false, true])
        for site in sites {
            // The pavement ends 1.81 m beyond the carriageway.
            for center in layout.roadCenters {
                for coord in [site.position.x, site.position.y] {
                    XCTAssertGreaterThan(abs(coord - center) - 0.725, layout.roadWidth / 2 + 1.81)
                }
            }
            for offset in [site.shrubOffset.x, site.shrubOffset.y] {
                XCTAssertLessThan(abs(offset) + site.shrubDiameter / 2, 0.725)
            }
            for lot in layout.buildings {
                let wall = BossBuildingFootprint(lot: lot)
                let gap = site.position - wall.closest(to: site.position)
                XCTAssertGreaterThanOrEqual(dot(gap, gap), pow(max(1.03, site.height * 0.34), 2))
            }
        }
    }

    func testPlantDetailTracksHeightAndHasAStableTransitionBand() throws {
        let site = try XCTUnwrap(CityPlanting.sites(in: .downtown).first)
        func near(_ dx: Float, _ y: Float, wasNear: Bool) -> Bool {
            site.useNearDetail(viewpoint: [site.position.x + dx, y, site.position.y], wasNear: wasNear)
        }
        XCTAssertTrue(near(37.9, 0, wasNear: false))
        XCTAssertFalse(near(41, 2, wasNear: false))
        XCTAssertTrue(near(41, 2, wasNear: true))
        XCTAssertFalse(near(46.1, 0, wasNear: true))
        XCTAssertTrue(near(0, site.height + 37.9, wasNear: false))
        XCTAssertFalse(near(0, site.height + 46.1, wasNear: true))
    }
}
