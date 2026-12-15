import XCTest
@testable import GameCore

final class CrowdTrafficProjectionTests: XCTestCase {
    func testSharedProjectionExactlyMatchesIndependentThreats() {
        let center = SIMD2<Float>(-5.25, 13.5)
        for altitude: Float in [0, 2.99, 3, 5] {
            for speed: Float in [0, 1, -1, 1.01, -1.01, 4, -4, 12, -12] {
                for angle in 0..<8 {
                    var car = CarState(position: center, yaw: Float(angle) * .pi / 4, speed: speed)
                    car.altitude = altitude
                    let projection = PedestrianCrowd.TrafficProjection(car: car)
                    let facing = forward(car.yaw)
                    let side = SIMD2<Float>(-facing.y, facing.x)
                    for ahead: Float in [-8, -4, -0.01, 0, 0.01, 4, 8] {
                        for across: Float in [-3, -2.8, -0.01, 0, 0.01, 2.8, 3] {
                            let viewer = center + facing*ahead + side*across
                            XCTAssertEqual(projection?.threat(to: viewer), originalThreat(viewer, car))
                        }
                    }
                }
            }
        }
    }

    func testCrowdUsesTheNewTrafficDirectionOnFollowingTick() {
        let layout = CityLayout.downtown
        var crowd = PedestrianCrowd(layout: layout, fleet: [:], enabled: false)
        let walker = PedestrianState(id: 0, position: [0, -4])
        crowd.members = [walker]
        let approaching = CarState(position: .zero, yaw: 0, speed: 5)
        crowd.update(delta: PedestrianContact.step, layout: layout, fleet: [.ferrari: approaching],
                     player: nil, boss: nil)
        XCTAssertEqual(crowd.members.first?.activity, .fleeing)

        // Reset the witness's alarm only; the crowd and its simulation persist.
        crowd.members = [walker]
        let departing = CarState(position: .zero, yaw: 0, speed: -5)
        crowd.update(delta: PedestrianContact.step, layout: layout, fleet: [.ferrari: departing],
                     player: nil, boss: nil)
        XCTAssertEqual(crowd.members.first?.activity, .walking)
    }

    private func originalThreat(_ person: SIMD2<Float>, _ car: CarState) -> SIMD2<Float>? {
        guard car.altitude < 3, abs(car.speed) > 1 else { return nil }
        let velocity = forward(car.yaw) * car.speed
        let relative = person - car.position
        let speedSquared = dot(velocity, velocity)
        let approach = dot(relative, velocity) / max(0.001, speedSquared)
        guard approach > 0 else { return nil }
        let future = car.position + velocity * min(0.8, approach)
        let separation = person - future
        let distance = length(separation)
        let clearance: Float = 2.8
        guard distance < clearance, length(relative) < 4 + abs(car.speed)*0.8 else { return nil }
        if distance > 0.01 { return separation / distance * (1 + (clearance-distance)/clearance) }
        let side = SIMD2<Float>(-velocity.y, velocity.x)
        return side / max(0.001, length(side))
    }
}
