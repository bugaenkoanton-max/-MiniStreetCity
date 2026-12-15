import Foundation

/// Horizontal bounds of the visible building, including trim and projecting canopies.
struct BossBuildingFootprint: Sendable {
    // Maximum sampled horizontal extent of the skinned boss is 12.37 m, including its fall.
    static let clearance: Float = 13
    let lower: SIMD2<Float>
    let upper: SIMD2<Float>

    init(lot: BuildingLot) {
        let half = lot.size / 2 + SIMD2<Float>(repeating: 0.5)
        var lo = lot.position - half
        var hi = lot.position + half
        switch lot.landmark {
        case .shop: lo.x -= 1.1
        case .station: hi.x += 5.1
        case nil: break
        }
        lower = lo
        upper = hi
    }

    func closest(to point: SIMD2<Float>) -> SIMD2<Float> {
        [min(upper.x, max(lower.x, point.x)), min(upper.y, max(lower.y, point.y))]
    }

    /// A swept disk against the rectangle, including the arcs around its corners.
    func blocks(from start: SIMD2<Float>, to end: SIMD2<Float>) -> Bool {
        sweptDiskBlocks(from: start, to: end, lower: lower, upper: upper, radius: Self.clearance)
    }

    static func clearSpawn(_ requested: SIMD2<Float>, among walls: [Self]) -> SIMD2<Float> {
        func clear(_ p: SIMD2<Float>) -> Bool { !walls.contains { $0.blocks(from: p, to: p) } }
        guard !clear(requested) else { return requested }
        // Evaluate aligned street positions once, including exits from overlapping lots.
        let margin = clearance + 0.05
        let xs = [requested.x] + walls.flatMap { [$0.lower.x - margin, $0.upper.x + margin] }
        let zs = [requested.y] + walls.flatMap { [$0.lower.y - margin, $0.upper.y + margin] }
        var result = requested
        var best = Float.infinity
        for x in xs {
            for z in zs {
                let p = SIMD2(x, z)
                let diff = p - requested
                let distance = dot(diff, diff)
                if distance < best && clear(p) { best = distance; result = p }
            }
        }
        return result
    }
}

/// Test a rounded rectangle against a moving horizontal disk, not just its end positions.
func sweptDiskBlocks(from start: SIMD2<Float>, to end: SIMD2<Float>,
                     lower: SIMD2<Float>, upper: SIMD2<Float>, radius r: Float) -> Bool {
    func closest(to point: SIMD2<Float>) -> SIMD2<Float> {
        [min(upper.x, max(lower.x, point.x)), min(upper.y, max(lower.y, point.y))]
    }
    if max(start.x, end.x) <= lower.x - r || min(start.x, end.x) >= upper.x + r ||
        max(start.y, end.y) <= lower.y - r || min(start.y, end.y) >= upper.y + r { return false }
    let delta = end - start
    let squaredTravel = dot(delta, delta)
    let startGap = start - closest(to: start)
    let endGap = end - closest(to: end)
    if min(dot(startGap, startGap), dot(endGap, endGap)) < r * r { return true }
    guard squaredTravel > 0 else { return false }
    // If the centreline crosses the rectangle it also crosses the expanded obstacle.
    let travel = sqrt(squaredTravel)
    if rayBoxDistance(origin: start, direction: delta / travel, lower: lower,
                      upper: upper, maximum: travel) != nil { return true }
    for x in [lower.x, upper.x] {
        for z in [lower.y, upper.y] {
            let relative = SIMD2(x, z) - start
            let t = min(1, max(0, dot(relative, delta) / squaredTravel))
            let gap = relative - t * delta
            if dot(gap, gap) < r * r { return true }
        }
    }
    return false
}
