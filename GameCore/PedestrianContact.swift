import Foundation

/// Contact is timed on the same 20 Hz clock as the crowd, including the
/// short period in which bystanders notice the initial stumble.
struct PedestrianContact: Sendable {
    static let step: Float = 0.05
    private static let flinchTicks = 7
    private static let fallTicks = 25
    private static let graceTicks = 20
    private var duration = 0
    private var age = 0
    private var grace = 0

    var active: Bool { age < duration }
    var alertsNeighbors: Bool { active && age < Self.flinchTicks }

    mutating func begin(closingSpeed: Float) -> Bool {
        // Continued pressure must not restart the pose or pin a walker.
        let ready = !active && grace == 0
        grace = Self.graceTicks
        guard ready else { return false }
        duration = closingSpeed >= 5 ? Self.fallTicks : Self.flinchTicks
        age = 0
        return true
    }

    mutating func advance() {
        if active { age += 1 }
        else if grace > 0 { grace -= 1 }
    }

    func pose(fraction: Float) -> PedestrianContactPose {
        guard active else { return .standing }
        let tick = Float(age) + min(1, max(0, fraction))
        func ease(_ value: Float) -> Float {
            let t = min(1, max(0, value))
            return t * t * (3 - 2 * t)
        }
        let remaining = Float(duration) - tick
        if duration == Self.flinchTicks {
            return PedestrianContactPose(progress: 0, brace: ease(tick / 2) * ease(remaining / 5))
        }
        // Drop onto one knee, settle, then push back to standing more slowly.
        let depth = ease(tick / 7) * ease(remaining / 13)
        return PedestrianContactPose(progress: depth, brace: ease(tick / 3) * ease(remaining / 10))
    }
}

/// Local joint angles in radians for the two equal leg segments. Legs hang
/// along -Y at rest, and the pedestrian looks along -Z. The root stays level.
public struct PedestrianContactPose: Sendable {
    public static let standing = Self(progress: 0, brace: 0)
    public let progress: Float
    public let brace: Float
    public static let hipHeight: Float = 0.86
    public static let segment: Float = 0.395

    public var hipDrop: Float { 0.386 * progress * progress }
    public var hipForward: Float { 0.10 * progress }
    public var torsoPitch: Float { 0.14 * brace - 0.42 * progress }

    public struct Leg: Sendable {
        public let thigh: Float
        public let shin: Float
    }

    /// Absolute pitches relative to the upright root. Both ankles end at
    /// their standing height, even when the trailing knee reaches the ground.
    public func leg(trailing: Bool) -> Leg {
        guard progress > 0 else { return Leg(thigh: 0, shin: 0) }
        let reach = Self.segment * 2 - hipDrop
        if trailing {
            let thigh: Float = 0.20 * progress
            let shinCosine = reach / Self.segment - cos(thigh)
            return Leg(thigh: thigh, shin: -acos(min(1, max(-1, shinCosine))))
        }
        let forward: Float = 0.15 * progress
        let axis = atan2(forward, reach)
        let bend = acos(min(1, hypot(forward, reach) / (2 * Self.segment)))
        return Leg(thigh: axis + bend, shin: axis - bend)
    }
}
