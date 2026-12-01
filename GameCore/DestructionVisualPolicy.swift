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

    public static func debrisPosition(origin: SIMD3<Float>, velocity: SIMD3<Float>, age: Float) -> SIMD3<Float> {
        let t = age.isFinite ? max(0,min(3,age)) : 0
        var p = origin + velocity*t
        p.y = max(0.13,p.y - 4.9*t*t)
        return p
    }
}
