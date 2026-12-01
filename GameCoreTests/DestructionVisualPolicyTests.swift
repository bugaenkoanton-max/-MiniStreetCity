import XCTest
@testable import GameCore

final class DestructionVisualPolicyTests: XCTestCase {
    func testDamageBandsDoNotCollapseHealthyBuildings() {
        XCTAssertEqual(DestructionVisualPolicy.damageBand(health:100,maximum:100),0)
        XCTAssertEqual(DestructionVisualPolicy.damageBand(health:70,maximum:100),1)
        XCTAssertEqual(DestructionVisualPolicy.damageBand(health:30,maximum:100),2)
        XCTAssertEqual(DestructionVisualPolicy.damageBand(health:1,maximum:100),2)
        XCTAssertEqual(DestructionVisualPolicy.damageBand(health:0,maximum:100),3)
        XCTAssertEqual(DestructionVisualPolicy.damageBand(health:7,maximum:10),1)
    }
    func testCollapseAndDebrisStayBounded() {
        XCTAssertEqual(DestructionVisualPolicy.collapseFraction(age:0),0)
        XCTAssertEqual(DestructionVisualPolicy.collapseFraction(age:0.6),0.25,accuracy:0.001)
        XCTAssertEqual(DestructionVisualPolicy.collapseFraction(age:3),1)
        XCTAssertEqual(DestructionVisualPolicy.collapseFraction(age:.nan),0)
        let p=DestructionVisualPolicy.debrisPosition(origin:[0,2,0],velocity:[2,1,0],age:3)
        XCTAssertEqual(p.y,0.13,accuracy:0.001)
        XCTAssertEqual(p.x,6,accuracy:0.001)
    }
}
