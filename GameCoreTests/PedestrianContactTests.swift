import XCTest
@testable import GameCore

final class PedestrianContactTests: XCTestCase {
    func testGlancingContactUsesVelocityNormalToThePanel() {
        let yaw: Float = 0.63
        let front = forward(yaw), right = SIMD2(-front.y, front.x)
        var crowd = PedestrianCrowd(layout: .downtown, fleet: [:], enabled: false)
        crowd.members = [PedestrianState(id: 0, position: right * 1.15)]
        crowd.alertContact(at: .zero, yaw: yaw, primary: true, speed: 15, course: yaw + 0.08)
        XCTAssertEqual(crowd.members[0].activity, .startled)
        XCTAssertEqual(dot(crowd.members[0].escapeDirection, right), 1, accuracy: 0.0001)
        for _ in 0..<3 { crowd.update(delta: 0.05, layout: .downtown, fleet: [:], player: nil, boss: nil) }
        let pose = crowd.members[0].contactPose()
        XCTAssertEqual(pose.progress, 0)
        XCTAssertGreaterThan(pose.brace, 0)
    }

    func testBothShoesStayLevelWithTheGroundThroughoutTheDropAndRise() {
        var contact = PedestrianContact()
        XCTAssertTrue(contact.begin(closingSpeed: 8))
        var lowestKnee = Float.infinity
        var previousDepth: Float = 0
        let segment = PedestrianContactPose.segment
        for tick in 0...25 {
            for substep in 0..<6 {
                let pose = contact.pose(fraction: Float(substep) / 6)
                XCTAssertTrue((0...1).contains(pose.progress))
                XCTAssertTrue((0...1).contains(pose.brace))
                if tick <= 7 { XCTAssertGreaterThanOrEqual(pose.progress, previousDepth) }
                else { XCTAssertLessThanOrEqual(pose.progress, previousDepth) }
                XCTAssertLessThan(abs(pose.progress - previousDepth), 0.04)
                previousDepth = pose.progress
                for trailing in [true, false] {
                    let leg = pose.leg(trailing: trailing)
                    let kneeHeight = PedestrianContactPose.hipHeight - pose.hipDrop - segment * cos(leg.thigh)
                    lowestKnee = min(lowestKnee, kneeHeight)
                    let ankleHeight = kneeHeight - segment * cos(leg.shin)
                    XCTAssertEqual(ankleHeight, 0.07, accuracy: 0.0001)
                    let heel = -pose.hipForward - segment * (sin(leg.thigh) + sin(leg.shin)) + 0.075
                    XCTAssertLessThanOrEqual(heel, PedestrianCrowd.radius)
                }
            }
            contact.advance()
        }
        XCTAssertTrue((0.08...0.10).contains(lowestKnee))
        XCTAssertFalse(contact.active)
        XCTAssertEqual(contact.pose(fraction: 0).progress, 0)
    }

    func testContactRearmsAfterClearIntervalAndOnlyInitialStumbleAlertsOthers() {
        var contact = PedestrianContact()
        XCTAssertTrue(contact.begin(closingSpeed: 10))
        for tick in 0..<25 {
            XCTAssertEqual(contact.alertsNeighbors, tick < 7)
            contact.advance()
        }
        XCTAssertFalse(contact.active)
        for _ in 0..<19 { contact.advance() }
        XCTAssertFalse(contact.begin(closingSpeed: 7))
        for _ in 0..<20 { contact.advance() }
        XCTAssertTrue(contact.begin(closingSpeed: 7))
    }
}
