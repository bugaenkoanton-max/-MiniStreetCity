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
