import Foundation

/// Arcade flight with inertial controls and roof clearance, using existing city coordinates.
enum HelicopterFlight {
    static let clearanceRadius: Float = 3.1
    private static let ceiling: Float = 23

    static func minimumAltitude(at position: SIMD2<Float>, layout: CityLayout) -> Float {
        var floor: Float = 0
        for lot in layout.buildings {
            let offset = position - lot.position
            let dx = max(0, abs(offset.x) - lot.size.x / 2)
            let dz = max(0, abs(offset.y) - lot.size.y / 2)
            if dx * dx + dz * dz < clearanceRadius * clearanceRadius {
                // Roof trim and rooftop equipment extend beyond the nominal building height.
                floor = max(floor, lot.height + 2.5)
            }
        }
        return floor
    }

    private static func minimumAltitude(from start: SIMD2<Float>, to end: SIMD2<Float>,
                                        layout: CityLayout) -> Float {
        var floor: Float = 0
        for lot in layout.buildings {
            let half = lot.size / 2
            if sweptDiskBlocks(from: start, to: end, lower: lot.position - half, upper: lot.position + half,
                               radius: clearanceRadius) {
                floor = max(floor, lot.height + 2.5)
            }
        }
        return floor
    }

    static func advance(_ original: CarState, input: SIMD2<Float>, delta: Float,
                        layout: CityLayout, landingClear: Bool) -> CarState {
        guard delta.isFinite, delta > 0, input.x.isFinite, input.y.isFinite else { return original }
        var state = original
        let dt = min(delta, 0.1)
        let moving = abs(input.y) > 0.08 || abs(input.x) > 0.08
        state.yaw = (state.yaw + input.x * dt * 1.5).remainder(dividingBy: 2 * .pi)
        let desiredSpeed: Float = moving ? input.y * 24 : 0
        state.speed = toward(state.speed, desiredSpeed, by: (moving ? 9 : 13) * dt)
        let desiredVertical: Float = moving ? 7 : (landingClear && abs(state.speed) < 1.5 ? -5 : 0)
        state.verticalSpeed = toward(state.verticalSpeed, desiredVertical, by: 10 * dt)
        let floor = minimumAltitude(at: state.position, layout: layout)
        // Never snap upward into flight because of a nearby obstacle. Only prevent descent
        // through a roof when already above it. A blocked landing retains a low hover.
        let landingFloor = !landingClear ? max(floor, min(original.altitude, 3)) : floor
        var nextAltitude = max(0, min(ceiling, original.altitude + state.verticalSpeed * dt))
        if nextAltitude < original.altitude {
            nextAltitude = max(nextAltitude, min(original.altitude, landingFloor))
        }
        if nextAltitude == 0 || nextAltitude == ceiling ||
            (nextAltitude <= landingFloor && state.verticalSpeed < 0) { state.verticalSpeed = 0 }
        state.altitude = nextAltitude
        let target = state.position + forward(state.yaw) * state.speed * dt
        let inside = abs(target.x) <= layout.halfExtent - clearanceRadius &&
            abs(target.y) <= layout.halfExtent - clearanceRadius
        if inside && state.altitude >= (state.altitude < floor
            ? minimumAltitude(at: target, layout: layout) // Allow an already intruding craft to leave.
            : minimumAltitude(from: state.position, to: target, layout: layout)) {
            state.position = target
        } else {
            state.speed = 0
        }
        return state
    }

    private static func toward(_ value: Float, _ target: Float, by step: Float) -> Float {
        value + max(-step, min(step, target - value))
    }
}

private func sweptDiskBlocks(from start: SIMD2<Float>, to end: SIMD2<Float>,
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
