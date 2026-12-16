import XCTest
@testable import GameCore

final class CameraSweepBroadPhaseTests: XCTestCase {
    func testSegmentCullingPreservesExactClearanceAcrossCityAndCollapsedLots() {
        var seed: UInt64 = 0x93274945
        func value(_ range: ClosedRange<Float>) -> Float {
            seed = seed &* 6364136223846793005 &+ 1
            let ratio = Float((seed >> 40) & 0xffffff) / 0xffffff
            return range.lowerBound + (range.upperBound-range.lowerBound)*ratio
        }
        let city = CityLayout.downtown
        let damaged = CityLayout(halfExtent: city.halfExtent, roadCenters: city.roadCenters,
                                 roadWidth: city.roadWidth,
                                 buildings: city.buildings.enumerated().filter { $0.offset % 3 != 0 }.map(\.element))
        for layout in [city, damaged] {
            for i in 0..<4500 {
                let start = SIMD3<Float>(value(-115...115),value(0...35),value(-115...115))
                let d = SIMD3<Float>(value(-14...14),value(-3...5),value(-14...14))
                let direction = i.isMultiple(of: 8) ? SIMD3<Float>(0,d.y,d.z) :
                    i.isMultiple(of: 11) ? SIMD3<Float>(d.x,0,0.000001) : d
                let end = start + direction
                let padding: Float = i.isMultiple(of: 2) ? 0.24 : 0.4
                let actual = CameraClearance.fraction(from: start, to: end, layout: layout, padding: padding)
                let expected = referenceFraction(from: start, to: end, layout: layout, padding: padding)
                XCTAssertEqual(actual, expected, "case \(i) at \(start)")
            }
        }
    }

    private func referenceFraction(from start: SIMD3<Float>, to end: SIMD3<Float>,
                                layout: CityLayout, padding: Float = 0.24) -> Float {
        guard [start.x,start.y,start.z,end.x,end.y,end.z,padding].allSatisfy(\.isFinite) else { return 0 }
        let margin = max(0,padding)
        let delta = end - start
        let edge = layout.halfExtent - margin
        var allowed: Float = 1
        for axis in [0,2] {
            guard abs(start[axis]) <= edge else { return 0 }
            if abs(delta[axis]) > 0.00001 {
                let boundary = delta[axis] > 0 ? edge : -edge
                allowed = min(allowed, max(0,(boundary-start[axis])/delta[axis]))
            }
        }
        for lot in layout.buildings {
            let lower = SIMD3<Float>(lot.position.x-lot.size.x/2-margin,-margin,
                                     lot.position.y-lot.size.y/2-margin)
            // Conservative allowance for roof trim and rooftop utility structures.
            let upper = SIMD3<Float>(lot.position.x+lot.size.x/2+margin,lot.height+1.1+margin,
                                     lot.position.y+lot.size.y/2+margin)
            var near: Float = 0
            var far = allowed
            var intersects = true
            for axis in 0..<3 {
                if abs(delta[axis]) < 0.00001 {
                    if start[axis] < lower[axis] || start[axis] > upper[axis] {
                        intersects = false; break
                    }
                } else {
                    let a = (lower[axis]-start[axis])/delta[axis]
                    let b = (upper[axis]-start[axis])/delta[axis]
                    near = max(near,min(a,b)); far = min(far,max(a,b))
                    if near > far { intersects = false; break }
                }
            }
            // Merely touching at the origin must not trap the camera when the ray is leaving.
            if intersects && far > 0 { allowed = min(allowed,max(0,near-0.015)) }
        }
        return max(0,min(1,allowed))
    }

    func testNearZeroComponentStillChecksTouchingFacade() {
        let lot = BuildingLot(position: [5,0],size: [2,4],height:8,style:0)
        let layout = CityLayout(halfExtent: 50,roadCenters:[0],roadWidth:10,buildings:[lot])
        let side: Float = 6 + 0.24
        let start = SIMD3<Float>(side,2,-4)
        let end = SIMD3<Float>(side+0.000001,2,4)
        let actual = CameraClearance.fraction(from: start, to: end, layout: layout)
        XCTAssertEqual(actual, referenceFraction(from: start, to: end, layout: layout))
        XCTAssertLessThan(actual, 1)
    }
}
