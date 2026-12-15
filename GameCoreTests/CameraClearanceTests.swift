import XCTest
@testable import GameCore

final class CameraClearanceTests: XCTestCase {
    private let lot = BuildingLot(position: SIMD2(5,0),size: SIMD2(2,4),height:8,style:0)
    private var layout: CityLayout {
        CityLayout(halfExtent: 50,roadCenters:[0],roadWidth:10,buildings:[lot])
    }

    func testBlocksWallButAllowsFlightAboveRoof() {
        let ground = CameraClearance.fraction(from:[0,2,0],to:[10,3,0],layout:layout)
        XCTAssertGreaterThan(ground,0.30)
        XCTAssertLessThan(ground,0.40)
        XCTAssertLessThan(CameraClearance.fraction(from:[0,4,0],to:[10,5,0],layout:layout),1)
        XCTAssertEqual(CameraClearance.fraction(from:[0,12,0],to:[10,12,0],layout:layout),1)
    }

    func testCornerSmoothingCannotTrapTheCameraInsideItsClearanceMargin() {
        let nearSide = SIMD2<Float>(6.43, 2.01)
        let farSide = SIMD2<Float>(6.01, 2.43)
        XCTAssertTrue(layout.isClear(at: nearSide, radius: GameState.playerRadius))
        XCTAssertTrue(layout.isClear(at: farSide, radius: GameState.playerRadius))
        let actual = SIMD3<Float>(nearSide.x, 1.42, nearSide.y)
        let previous = SIMD3<Float>(farSide.x, 1.42, farSide.y)
        let proposed = (actual + previous) / 2
        let travel = SIMD3<Float>(4, 1, 4)
        XCTAssertEqual(CameraClearance.fraction(from: proposed, to: proposed + travel, layout: layout), 0)

        let focus = CameraClearance.resolvedFocus(actual: actual, proposed: proposed, layout: layout)
        XCTAssertEqual(CameraClearance.fraction(from: focus, to: focus + travel, layout: layout), 1)
    }

    func testOpenSpaceStillSmoothsAndAFacadeStillRetracts() {
        let actual = SIMD3<Float>(0, 1.42, 0)
        let proposed = SIMD3<Float>(1, 1.42, 0)
        let focus = CameraClearance.resolvedFocus(actual: actual, proposed: proposed, layout: layout)
        XCTAssertEqual(focus, proposed)
        XCTAssertLessThan(CameraClearance.fraction(from: focus, to: [10, 2, 0], layout: layout), 1)
        XCTAssertEqual(CameraClearance.resolvedFocus(actual: actual, proposed: [10, 2, 0], layout: layout), actual)
    }

    func testTouchingPaddedFacadeDoesNotTrapAnOutwardCamera() {
        let padding: Float = 0.24
        let actual = SIMD3<Float>(lot.position.x + lot.size.x / 2 + padding, 2, 0)
        let outward = actual + SIMD3<Float>(4, 0, 0)
        let inward = actual + SIMD3<Float>(-4, 0, 0)

        XCTAssertEqual(CameraClearance.fraction(from:actual,to:outward,layout:layout,padding:padding),1)
        XCTAssertEqual(CameraClearance.resolvedFocus(actual:actual,proposed:outward,layout:layout),outward)
        XCTAssertEqual(CameraClearance.fraction(from:actual,to:inward,layout:layout,padding:padding),0)
    }

    func testCameraCanSlideAlongThePaddingOfAWallOrRoof() {
        let padding: Float = 0.24
        let wall = lot.position.x + lot.size.x / 2 + padding
        let roof = lot.height + 1.1 + padding
        let alongWall: SIMD3<Float> = [wall, 2, 3]
        let onWall: SIMD3<Float> = [wall, 2, 0]
        XCTAssertEqual(CameraClearance.fraction(from: onWall, to: alongWall, layout: layout, padding: padding), 1)
        XCTAssertEqual(CameraClearance.resolvedFocus(actual: onWall, proposed: alongWall, layout: layout), alongWall)
        XCTAssertEqual(CameraClearance.fraction(from: [5, roof, 0], to: [8, roof, 0], layout: layout, padding: padding), 1)
        XCTAssertEqual(CameraClearance.fraction(from: onWall, to: [wall - 0.01, 2, 3], layout: layout, padding: padding), 0)
        XCTAssertEqual(CameraClearance.fraction(from: [wall - 0.01, 2, 0], to: [wall - 0.01, 2, 3], layout: layout, padding: padding), 0)
    }

    func testDestroyedBuildingAndCityBoundary() {
        let empty = CityLayout(halfExtent:50,roadCenters:[0],roadWidth:10,buildings:[])
        XCTAssertEqual(CameraClearance.fraction(from:[0,2,0],to:[10,2,0],layout:empty),1)
        XCTAssertLessThan(CameraClearance.fraction(from:[48,2,0],to:[55,2,0],layout:empty),0.30)
        XCTAssertEqual(CameraClearance.fraction(from:[.nan,2,0],to:[5,2,0],layout:empty),0)
    }

    func testRetractionIsImmediateAndExtensionIsSmooth() {
        XCTAssertEqual(CameraClearance.smoothedFraction(previous:1,allowed:0.25,delta:0.016),0.25)
        let extensionStep = CameraClearance.smoothedFraction(previous:0.25,allowed:1,delta:0.016)
        XCTAssertGreaterThan(extensionStep,0.25)
        XCTAssertLessThan(extensionStep,0.4)
        XCTAssertEqual(CameraClearance.smoothedFraction(previous:nil,allowed:0.8,delta:0),0.8)
    }
}
