import XCTest
@testable import GameCore

final class VehicleVisualMotionTests: XCTestCase {
    func testTrackPoseStaysOnLoopAndReverses() {
        let start = VehicleVisualMotion.trackPose(travel: 0, index: 0, count: 24)
        let next = VehicleVisualMotion.trackPose(travel: 0.2, index: 0, count: 24)
        XCTAssertGreaterThan(next.z, start.z)
        for i in 0..<24 {
            let pose = VehicleVisualMotion.trackPose(travel: -4.2, index: i, count: 24)
            XCTAssertTrue((0.059...0.741).contains(pose.y))
            XCTAssertTrue(abs(pose.z) <= 1.641)
            XCTAssertTrue(pose.pitch.isFinite)
        }
        let reverse = VehicleVisualMotion.wrappedTrackTravel(-0.2)
        XCTAssertGreaterThan(reverse, 0)
        XCTAssertEqual(VehicleVisualMotion.wrappedTrackTravel(.nan), 0)
    }

    func testRotorGraduallySpoolsAndStops() {
        XCTAssertEqual(VehicleVisualMotion.rotorSpeed(previous: 0, running: true, delta: 1), 11)
        XCTAssertEqual(VehicleVisualMotion.rotorSpeed(previous: 11, running: true, delta: 2), 22)
        XCTAssertEqual(VehicleVisualMotion.rotorSpeed(previous: 22, running: false, delta: 1), 15)
        XCTAssertEqual(VehicleVisualMotion.rotorSpeed(previous: 15, running: false, delta: 3), 0)
    }
}
