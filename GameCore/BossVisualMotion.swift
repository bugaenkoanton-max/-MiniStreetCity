import Foundation

/// Presentation only: the mission remains the authority for hits and outcomes.
public enum BossVisualMotion {
    public static let gaitCycleMeters: Float = 6.4

    public struct Pose: Sendable {
        public let stride: Float
        public let lean: Float
        public let armSwing: Float
        public let jaw: Float
        // The lower jaw extends along -Z, so a negative pitch opens it.
        public var jawPitch: Float { -jaw }
        public let head: Float
        public let tail: Float
    }

    public static func pose(time: Float, moving: Bool, warning: Bool, attack: BossMission.Attack?,
                            pulse: Float, healthPercent: Int, defeated: Float = 0, distanceWalked: Float? = nil) -> Pose {
        let t = time.isFinite ? time : 0
        let p = pulse.isFinite ? min(1,max(0,pulse)) : 0
        let collapse = defeated.isFinite ? min(1,max(0,defeated)) : 0
        let energy: Float = healthPercent <= 30 ? 1.22 : 1
        let phase = distanceWalked.flatMap { $0.isFinite ? $0 * (2 * .pi / gaitCycleMeters) : nil } ?? (t * 3.4 * energy)
        let gait = moving && p < 0.12 ? sin(phase) * 0.29 : 0
        let fire = attack == .fire ? p : 0
        let shove = attack == .shove ? p : 0
        let tail = attack == .tail ? p : 0
        return Pose(stride: gait * (1-collapse),
                    lean: (warning ? -0.12 : -0.19*shove) + collapse*1.28,
                    armSwing: (gait*0.65 - shove*0.95 - (warning ? 0.32 : 0))*(1-collapse),
                    jaw: (0.06 + fire*0.48 + (warning ? 0.23 : 0) + shove*0.22)*(1-collapse),
                    head: (warning ? -0.13 : fire*0.11)*(1-collapse),
                    tail: sin(t*1.75)*0.14 + tail*0.75)
    }

    public static func chargeBand(impending: BossMission.Attack?, active: BossMission.Attack?,
                                  pulse: Float, defeated: Bool) -> Int {
        guard !defeated else { return 0 }
        if active == .fire, pulse.isFinite, pulse > 0.25 { return 2 }
        return impending == .fire ? 1 : 0
    }

    public static func tailJoint(time: Float, index: Int, attack: Float) -> Float {
        let t=time.isFinite ? time : 0
        let p=attack.isFinite ? max(-1,min(1,attack)) : 0
        let i=Float(max(0,min(6,index)))
        return sin(t*1.7-i*0.52)*(0.07+i*0.012) + p*0.16
    }
}
