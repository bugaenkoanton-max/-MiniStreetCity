import XCTest
@testable import GameCore

final class CrowdCadenceTests: XCTestCase {
    private let layout = CityLayout(halfExtent: 100, roadCenters: [0], roadWidth: 10, buildings: [])

    private func walk(_ intervals: [Float]) -> PedestrianCrowd {
        var crowd = PedestrianCrowd(layout: layout, fleet: [:], enabled: false)
        crowd.members = [PedestrianState(id: 0, position: .zero)]
        for delta in intervals {
            crowd.update(delta: delta, layout: layout, fleet: [:], player: nil, boss: nil)
        }
        return crowd
    }

    func testOneSecondOfWalkingMatchesTwentyTicksAcrossRefreshRates() {
        let expected = walk(Array(repeating: 0.05, count: 20))
        for fps in [20, 30, 60, 90, 100, 120, 144] {
            let actual = walk(Array(repeating: 1 / Float(fps), count: fps))
            XCTAssertEqual(actual.members[0].position, expected.members[0].position, "fps=\(fps)")
            XCTAssertEqual(actual.tickFraction, 0, accuracy: 0.000_01, "fps=\(fps)")
        }
    }

    func testMixedCallbacksAndGenuinelyEarlyCallback() {
        let mixed = walk(Array(repeating: [Float(0.017), 0.024, 0.009], count: 20).flatMap { $0 })
        let expected = walk(Array(repeating: 0.05, count: 20))
        XCTAssertEqual(mixed.members[0].position, expected.members[0].position)
        let early = walk([0.049_99])
        XCTAssertEqual(early.members[0].position, .zero)
        XCTAssertGreaterThan(early.tickFraction, 0.99)
        XCTAssertLessThan(early.tickFraction, 1)
    }
}
