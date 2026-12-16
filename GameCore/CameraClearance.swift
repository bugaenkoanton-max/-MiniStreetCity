import Foundation

/// Camera-only swept segment checks against the current, destructible city layout.
/// Units are metres; fraction 1 is the requested camera position.
public enum CameraClearance {
    public static func fraction(from start: SIMD3<Float>, to end: SIMD3<Float>,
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
        // Skip distant buildings before the three-axis slab intersection.
        // Keep overlaps at the boundary so touching and corner handling are unchanged.
        let minX = min(start.x, end.x), maxX = max(start.x, end.x)
        let minZ = min(start.z, end.z), maxZ = max(start.z, end.z)
        let minY = min(start.y, end.y), maxY = max(start.y, end.y)
        for lot in layout.buildings {
            let left = lot.position.x-lot.size.x/2-margin
            let right = lot.position.x+lot.size.x/2+margin
            guard left <= maxX, right >= minX else { continue }
            let back = lot.position.y-lot.size.y/2-margin
            let front = lot.position.y+lot.size.y/2+margin
            guard back <= maxZ, front >= minZ else { continue }
            // Conservative allowance for roof trim and rooftop utility structures.
            let roof = lot.height+1.1+margin
            guard -margin <= maxY, roof >= minY else { continue }
            let lower = SIMD3<Float>(left,-margin,back)
            let upper = SIMD3<Float>(right,roof,front)
            var near: Float = 0
            var far = allowed
            var intersects = true
            for axis in 0..<3 {
                if abs(delta[axis]) < 0.00001 {
                    // The swept segment may slide along the exterior of a padded face.
                    // Require exact tangency, so a tiny inward move still retracts.
                    let tangent = delta[axis] == 0 &&
                        (start[axis] == lower[axis] || start[axis] == upper[axis])
                    if tangent || start[axis] < lower[axis] || start[axis] > upper[axis] {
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

    /// Avoid moving the smoothed camera anchor through a corner.
    public static func resolvedFocus(actual: SIMD3<Float>, proposed: SIMD3<Float>,
                                     layout: CityLayout) -> SIMD3<Float> {
        fraction(from: actual, to: proposed, layout: layout) < 1 ? actual : proposed
    }

    /// Retract immediately to avoid clipping; ease outward only when clear.
    public static func smoothedFraction(previous: Float?, allowed: Float, delta: Float) -> Float {
        let safe = allowed.isFinite ? max(0,min(1,allowed)) : 0
        guard let previous, previous.isFinite else { return safe }
        let old = max(0,min(1,previous))
        guard old < safe else { return safe }
        let dt = delta.isFinite ? max(0,min(0.1,delta)) : 0
        return min(safe,old+(safe-old)*(1-exp(-5*dt)))
    }
}
