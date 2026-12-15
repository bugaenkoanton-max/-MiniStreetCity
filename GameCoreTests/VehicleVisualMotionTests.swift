import XCTest
@testable import GameCore

final class VehicleVisualMotionTests: XCTestCase {
    func testAuthoredTrackPathInterpolatesAndWrapsTravel() throws {
        let path = try XCTUnwrap(VehicleVisualMotion.TrackPath(points: [[0, -2], [0, 1], [1, 2], [1, -1]]))
        let slope = path.pose(travel: 3 + sqrt(0.5), index: 0, count: 24)
        XCTAssertEqual(slope.y, 0.5, accuracy: 0.0001)
        XCTAssertEqual(slope.z, 1.5, accuracy: 0.0001)
        XCTAssertEqual(slope.pitch, -.pi / 4, accuracy: 0.0001)
        let reverse = path.pose(travel: -0.2, index: 0, count: 24)
        let wrapped = path.pose(travel: path.length - 0.2, index: 0, count: 24)
        XCTAssertEqual(reverse.y, wrapped.y, accuracy: 0.0001)
        XCTAssertEqual(reverse.z, wrapped.z, accuracy: 0.0001)
        XCTAssertNil(VehicleVisualMotion.TrackPath(points: [[0, -2], [0, -2], [1, 2]]))
    }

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

    func testStreetWheelMotionUsesActualSignedDisplacement() {
        let origin = CarState(position: .zero)
        let forward = CarState(position: SIMD2(0,-0.3), steeringAngle: 0.2)
        let backward = CarState(position: SIMD2(0,0.3))
        let a = VehicleVisualMotion.wheelMotion(previous: origin, current: forward, radius: 0.3, previousRoll: 0, usesDriverSteering: true)
        let b = VehicleVisualMotion.wheelMotion(previous: origin, current: backward, radius: 0.3, previousRoll: 0, usesDriverSteering: true)
        XCTAssertEqual(a.roll, -1, accuracy: 0.001)
        XCTAssertEqual(a.steering, 0.2, accuracy: 0.001)
        XCTAssertEqual(b.roll, 1, accuracy: 0.001)
        XCTAssertEqual(VehicleVisualMotion.wheelMotion(previous: origin, current: origin, radius: 0.3, previousRoll: 1, usesDriverSteering: false).roll, 1)
        XCTAssertEqual(VehicleVisualMotion.wheelMotion(previous: origin, current: CarState(position: SIMD2(10,0)), radius: 0.3, previousRoll: 1, usesDriverSteering: false).roll, 0)
    }

    func testRotorTravelIsIndependentOfRenderCadence() {
        for fps in [30, 60, 120] {
            var speed: Float = 0, travel: Float = 0
            for _ in 0..<fps * 3 {
                let next = VehicleVisualMotion.rotorStep(previous: speed, running: true, delta: 1 / Float(fps))
                speed = next.speed
                travel += next.travel
            }
            XCTAssertEqual(speed, 22, accuracy: 0.0001)
            XCTAssertEqual(travel, 44, accuracy: 0.0002)

            speed = 2
            travel = 0
            for _ in 0..<fps {
                let next = VehicleVisualMotion.rotorStep(previous: speed, running: false, delta: 1 / Float(fps))
                speed = next.speed
                travel += next.travel
            }
            XCTAssertEqual(speed, 0)
            XCTAssertEqual(travel, 2 / 7, accuracy: 0.0002)
        }
    }

    func testRotorGraduallySpoolsAndStops() {
        XCTAssertEqual(VehicleVisualMotion.rotorSpeed(previous: 0, running: true, delta: 1), 11)
        XCTAssertEqual(VehicleVisualMotion.rotorSpeed(previous: 11, running: true, delta: 2), 22)
        XCTAssertEqual(VehicleVisualMotion.rotorSpeed(previous: 22, running: false, delta: 1), 15)
        XCTAssertEqual(VehicleVisualMotion.rotorSpeed(previous: 15, running: false, delta: 3), 0)
    }
}
