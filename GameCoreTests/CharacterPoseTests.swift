import XCTest
import GameCore

final class CharacterPoseTests: XCTestCase {
    func testSlightSpeedChangesKeepTheActiveClip() {
        var pose = CharacterPose.idle
        let sequence: [(Float, CharacterPose)] = [
            (0.10, .idle), (0.15, .walk), (0.10, .walk),
            (2.54, .walk), (2.56, .run), (2.50, .run), (2.36, .run),
            (2.34, .walk), (2.50, .walk), (0, .idle),
        ]
        for (speed, expected) in sequence {
            pose = .onFoot(speed: speed, previous: pose)
            XCTAssertEqual(pose, expected)
        }
    }

    func testRatesMatchMeasuredMidstanceMotionOfAllThreeRigs() {
        // Independently sampled right and left toe bases in the shipped USDZs.
        let samples: [(height: Float, walk: [Float], run: [Float])] = [
            (1.533, [1.255, 1.285], [3.031, 3.035]),
            (1.554, [1.277, 1.307], [3.078, 3.084]),
            (1.578, [1.296, 1.327], [3.142, 3.144]),
        ]
        for rig in samples {
            for (pose, speed, feet) in [(CharacterPose.walk, Float(1.4), rig.walk), (.run, 4.1, rig.run)] {
                let rate = pose.playbackRate(speed: speed, height: rig.height)
                for foot in feet {
                    XCTAssertEqual(foot * rate, speed, accuracy: speed * 0.025)
                }
            }
            XCTAssertLessThanOrEqual(CharacterPose.run.playbackRate(speed: 12, height: rig.height), 1.8)
        }
    }

    func testStrideTransfersInBothDirectionsAndIgnoresSeatingClips() throws {
        let walk = CharacterPose.walkDuration
        let run = CharacterPose.runDuration
        for fraction in [0.0, 0.25, 0.75, 0.98] {
            let runTime = try XCTUnwrap(CharacterPose.run.timeMatchingStride(of: .walk, at: walk * (3 + fraction)))
            XCTAssertEqual(runTime, run * fraction, accuracy: 0.00001)
            let walkTime = try XCTUnwrap(CharacterPose.walk.timeMatchingStride(of: .run, at: runTime + 2 * run))
            XCTAssertEqual(walkTime, walk * fraction, accuracy: 0.00001)
        }
        for pose in [CharacterPose.idle, .enter, .seated, .exit] {
            XCTAssertNil(CharacterPose.walk.timeMatchingStride(of: pose, at: 0.3))
            XCTAssertNil(pose.timeMatchingStride(of: .walk, at: 0.3))
            XCTAssertEqual(pose.playbackRate(speed: 4.1, height: 1.533), 1)
        }
    }
}
