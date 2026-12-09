import Foundation

/// Cosmetic thresholds and bounded debris motion. Gameplay HP/collision remain authoritative.
public enum DestructionVisualPolicy {
    public static let collapseDuration: Float = 1.2
    public static let particleLimit = 36

    public static func damageBand(health: Int, maximum: Int) -> Int {
        let fraction = Float(max(0,health)) / Float(max(1,maximum))
        if fraction <= 0 { return 3 }
        if fraction <= 0.30 { return 2 }
        if fraction <= 0.70 { return 1 }
        return 0
    }

    public static func collapseFraction(age: Float) -> Float {
        guard age.isFinite else { return 0 }
        let t = max(0,min(1,age / collapseDuration))
        return t*t
    }

    /// The same physical wall contact drives damage marks, fragments and the breath endpoint.
    public struct StrikeSurface: Sendable {
        public let point: SIMD3<Float>
        public let normal: SIMD3<Float>
        public let width: Float
        public let height: Float
        private let wallCenter: SIMD3<Float>

        public init(lot: BuildingLot, attacker: SIMD2<Float>) {
            let half = lot.size / 2
            let d = attacker - lot.position
            let xGap = abs(d.x) - half.x
            let zGap = abs(d.y) - half.y
            let sideWall = xGap >= zGap
            let sign: Float = (sideWall ? d.x : d.y) < 0 ? -1 : 1
            let x = sideWall ? sign * half.x : min(half.x, max(-half.x, d.x))
            let z = sideWall ? min(half.y, max(-half.y, d.y)) : sign * half.y
            normal = sideWall ? [sign, 0, 0] : [0, 0, sign]
            width = sideWall ? lot.size.y : lot.size.x
            switch lot.landmark {
            case .shop: height = 3.85
            case .station: height = 3.2
            case nil: height = CoastalBuilding(lot: lot)?.wallHeight ?? lot.height
            }
            wallCenter = [lot.position.x + (sideWall ? x : 0), height / 2,
                          lot.position.y + (sideWall ? 0 : z)]
            let y: Float = lot.landmark == nil ? min(height * 0.65, 8) : 2.4
            point = [lot.position.x + x, y, lot.position.y + z]
        }

        public func markSize(severe: Bool) -> Float {
            min(width * 0.82, height * 0.90, severe ? 7.8 : 4.8)
        }

        public func markCenter(size: Float) -> SIMD3<Float> {
            let tangent = SIMD3<Float>(normal.z, 0, -normal.x)
            let d = point - wallCenter
            let along = d.x * tangent.x + d.z * tangent.z
            let margin = max(0, (width - size) / 2)
            let yMargin = max(0, (height - size) / 2)
            return wallCenter + tangent * min(margin, max(-margin, along))
                + SIMD3(0, min(yMargin, max(-yMargin, d.y)), 0) + normal * 0.18
        }
    }

    public static func sectionFall(age: Float, level: Int) -> Float {
        let delay = 0.08 * Float(min(2, max(0, level)))
        return collapseFraction(age: (age - delay) * collapseDuration / (collapseDuration - delay))
    }

    /// Intersect a facade element with a floor section before building its render mesh.
    public static func clippedHeight(center: Float, height: Float, to range: ClosedRange<Float>) -> ClosedRange<Float>? {
        let low = max(center - height / 2, range.lowerBound)
        let high = min(center + height / 2, range.upperBound)
        return high > low ? low...high : nil
    }

    public static func debrisPosition(origin: SIMD3<Float>, velocity: SIMD3<Float>, age: Float) -> SIMD3<Float> {
        let t = age.isFinite ? max(0,min(3,age)) : 0
        var p = origin + velocity*t
        p.y = max(0.13,p.y - 4.9*t*t)
        return p
    }
}
