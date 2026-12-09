import XCTest
@testable import GameCore

final class CoastalBuildingTests: XCTestCase {
    func testAuthoredBlocksFitTheGameplayLotsAndFaceTheNearestStreet() {
        let city = CityLayout.downtown
        var keys: [String: Int] = [:]
        var total = 0
        for lot in city.buildings {
            guard let design = CoastalBuilding(lot: lot) else {
                XCTAssertTrue(lot.landmark != nil || lot.style >= 3)
                continue
            }
            total += 1
            keys[design.assetKey, default: 0] += 1
            let (yaw, scale) = design.placement(on: lot, roadCenters: city.roadCenters)
            let normal = SIMD2(-sin(yaw), -cos(yaw))
            let halfExtent = SIMD2(abs(cos(yaw)) * scale.x + abs(sin(yaw)) * scale.z,
                                   abs(sin(yaw)) * scale.x + abs(cos(yaw)) * scale.z) * 8
            XCTAssertEqual(halfExtent.x, lot.size.x / 2, accuracy: 0.0001)
            XCTAssertEqual(halfExtent.y, lot.size.y / 2, accuracy: 0.0001)
            XCTAssertEqual(Float(design.storeys) * 3.2 * scale.y, lot.height, accuracy: 0.0001)
            let x = city.roadCenters.map { SIMD2<Float>($0 - lot.position.x, 0) }
            let z = city.roadCenters.map { SIMD2<Float>(0, $0 - lot.position.y) }
            let gaps = (x + z).map { delta -> (gap: Float, facing: Float) in
                let span = delta.x == 0 ? lot.size.y : lot.size.x
                let length = hypot(delta.x, delta.y)
                return (length - span / 2, dot(delta, normal) / length)
            }
            XCTAssertEqual(gaps.filter { $0.facing > 0.999 }.map(\.gap).min(), gaps.map(\.gap).min())
        }
        XCTAssertEqual(total, 21)
        XCTAssertEqual(keys.count, 9)
    }

    func testFacadeDetailUsesDistanceToTheNearestWallAndRetainsItsTransitionBand() {
        let lot = BuildingLot(position: .zero, size: [16, 16], height: 12, style: 0)
        func near(_ x: Float, _ y: Float, previous: Bool) -> Bool {
            CityVisualPolicy.useNearDetail(for: lot, viewpoint: [x, y, 0], wasNear: previous, coastalModel: true)
        }
        XCTAssertTrue(near(49.9, 0, previous: false))
        XCTAssertFalse(near(54, 0, previous: false))
        XCTAssertTrue(near(54, 0, previous: true))
        XCTAssertFalse(near(60.1, 0, previous: true))
        XCTAssertFalse(near(0, 65, previous: true))
    }

    func testStrikeMarksFitBelowTheEavesOfEveryNewBuilding() {
        let city = CityLayout.downtown
        for lot in city.buildings {
            guard let design = CoastalBuilding(lot: lot) else { continue }
            for direction: SIMD2<Float> in [[1,0],[-1,0],[0,-1],[0,1],[1,-1]] {
                let hit = DestructionVisualPolicy.StrikeSurface(lot: lot, attacker: lot.position + direction * 40)
                XCTAssertEqual(hit.height, design.wallHeight, accuracy: 0.0001)
                for severe in [false,true] {
                    let size = hit.markSize(severe: severe)
                    XCTAssertLessThanOrEqual(hit.markCenter(size: size).y + size / 2, design.wallHeight + 0.0001)
                    XCTAssertLessThan(hit.point.y, design.wallHeight)
                }
            }
        }
    }
}
