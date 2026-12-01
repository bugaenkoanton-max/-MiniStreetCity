import XCTest
@testable import GameCore

final class BossVisualMotionTests: XCTestCase {
    func testAttackPosesAndWarning() {
        let fire = BossVisualMotion.pose(time: 1,moving:false,warning:false,attack:.fire,pulse:1,healthPercent:100)
        let rest = BossVisualMotion.pose(time: 1,moving:false,warning:false,attack:nil,pulse:0,healthPercent:100)
        let warning = BossVisualMotion.pose(time: 1,moving:false,warning:true,attack:nil,pulse:0,healthPercent:100)
        XCTAssertGreaterThan(fire.jaw,rest.jaw)
        XCTAssertGreaterThan(warning.jaw,rest.jaw)
        XCTAssertEqual(rest.stride,0)
        let tail = BossVisualMotion.pose(time: 1,moving:false,warning:false,attack:.tail,pulse:1,healthPercent:100)
        XCTAssertGreaterThan(tail.tail,rest.tail)
    }
    func testDefeatAndFiniteMotion() {
        let pose = BossVisualMotion.pose(time: 1,moving:true,warning:false,attack:nil,pulse:0,healthPercent:0,defeated:1)
        XCTAssertEqual(pose.stride,0)
        XCTAssertGreaterThan(pose.lean,1)
        XCTAssertTrue(BossVisualMotion.tailJoint(time:.nan,index:4,attack:.nan).isFinite)
        XCTAssertNotEqual(BossVisualMotion.tailJoint(time:1,index:0,attack:0),BossVisualMotion.tailJoint(time:1,index:4,attack:0))
    }
}
