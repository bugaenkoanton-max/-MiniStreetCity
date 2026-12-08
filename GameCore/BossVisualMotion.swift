import Foundation

/// Presentation only: the mission remains the authority for hits and outcomes.
public enum BossVisualMotion {
    public static let gaitCycleMeters: Float = 6.4

    /// Offsets are (height, fore/aft Z) in model space. Forward travel is -Z.
    public struct Gait: Sendable {
        public private(set) var distance: Float = 0
        private var weight: Float = 0

        public init() {}

        public mutating func advance(travel: Float, walking: Bool, delta: Float) {
            guard delta.isFinite, delta > 0 else { return }
            if travel.isFinite, travel > 0 {
                distance = (distance + travel).truncatingRemainder(dividingBy: gaitCycleMeters)
            }
            // Settle both feet when a strike or stop interrupts the stride.
            let change = delta / 0.20
            weight = walking ? min(1, weight + change) : max(0, weight - change)
        }

        public func footOffset(right: Bool) -> SIMD2<Float> {
            guard weight > 0 else { return .zero }
            let phase = (distance / gaitCycleMeters + (right ? 0.5 : 0))
                .truncatingRemainder(dividingBy: 1)
            let stance: Float = 0.60
            let halfStep = stance * gaitCycleMeters / 2
            if phase <= stance {
                // One metre of rearward motion per metre the root travels forward.
                return [0, (phase * gaitCycleMeters - halfStep) * weight]
            }
            let u = (phase - stance) / (1 - stance)
            let eased = u * u * (3 - 2 * u)
            // Position and velocity match the stance path at toe-off and landing.
            let z = halfStep + gaitCycleMeters * ((1 - stance) * u - eased)
            let lift = sin(.pi * u)
            return SIMD2<Float>(0.72 * lift * lift, z) * weight
        }
    }

    /// Two-link leg in the sagittal plane, calibrated from the imported bind pose.
    public struct Leg: Sendable {
        private let thighLength: Float
        private let shinLength: Float
        private let restHip: Float
        private let restKnee: Float
        private let restAnkle: SIMD2<Float>

        public init?(thigh: SIMD2<Float>, shin: SIMD2<Float>) {
            let a = hypot(thigh.x, thigh.y)
            let b = hypot(shin.x, shin.y)
            guard a.isFinite, b.isFinite, a > 0.001, b > 0.001 else { return nil }
            thighLength = a
            shinLength = b
            restHip = atan2(-thigh.y, -thigh.x)
            restKnee = (atan2(-shin.y, -shin.x) - restHip).remainder(dividingBy: 2 * .pi)
            restAnkle = thigh + shin
        }

        /// Returns hip, knee and ankle pitch relative to bind. A level foot
        /// keeps the sole-to-ankle offset constant throughout the support phase.
        public func pitches(offset: SIMD2<Float>) -> SIMD3<Float> {
            guard offset != .zero else { return .zero }
            let ankle = restAnkle + offset
            let reachSquared = ankle.x * ankle.x + ankle.y * ankle.y
            let cosine = (reachSquared - thighLength * thighLength - shinLength * shinLength)
                / (2 * thighLength * shinLength)
            let bend = (restKnee < 0 ? -1 : Float(1)) * acos(min(1, max(-1, cosine)))
            let hip = atan2(-ankle.y, -ankle.x)
                - atan2(shinLength * sin(bend), thighLength + shinLength * cos(bend)) - restHip
            let knee = bend - restKnee
            return [hip, knee, -(hip + knee)]
        }
    }

    public struct Pose: Sendable {
        public let stride: Float
        public let lean: Float
        public let fallPitch: Float
        public let armSwing: Float
        public let jaw: Float
        // The lower jaw extends along -Z, so a negative pitch opens it.
        public var jawPitch: Float { -jaw }
        public let head: Float
        public let tail: Float
        public let tailDrive: Float
    }

    public static func pose(time: Float, moving: Bool, warning: Bool, attack: BossMission.Attack?,
                            pulse: Float, healthPercent: Int, defeated: Float = 0, distanceWalked: Float? = nil,
                            windup: BossMission.StrikeCue? = nil) -> Pose {
        let t = time.isFinite ? time : 0
        let p = pulse.isFinite ? min(1,max(0,pulse)) : 0
        let collapse = defeated.isFinite ? min(1,max(0,defeated)) : 0
        let energy: Float = healthPercent <= 30 ? 1.22 : 1
        let phase = distanceWalked.flatMap { $0.isFinite ? $0 * (2 * .pi / gaitCycleMeters) : nil } ?? (t * 3.4 * energy)
        let gait = moving && p < 0.12 ? sin(phase) * 0.29 : 0
        let progress = windup?.progress ?? 0
        func ease(_ x: Float) -> Float {
            let t = min(1, max(0, x))
            return t * t * (3 - 2 * t)
        }
        let release = ease((progress - 0.62) / 0.38)
        let load = ease(progress / 0.62) * (1 - release) * (1 - collapse)
        let brace = windup?.attack == .shove ? load : 0
        let inhale = windup?.attack == .fire ? load : 0
        let coil = windup?.attack == .tail ? load : 0
        func force(_ kind: BossMission.Attack) -> Float {
            max(attack == kind ? p : 0, windup?.attack == kind ? release : 0)
        }
        let fire = force(.fire), shove = force(.shove), tail = force(.tail)
        let fallPitch = collapse * 1.28
        return Pose(stride: gait * (1-collapse),
                    lean: (warning ? -0.12 : -0.19*shove) + 0.065 * brace + fallPitch,
                    fallPitch: fallPitch,
                    armSwing: (gait*0.65 + 0.48 * brace - shove*0.95 - (warning ? 0.32 : 0))*(1-collapse),
                    jaw: (0.06 + 0.28 * inhale + fire*0.48 + (warning ? 0.23 : 0) + shove*0.22)*(1-collapse),
                    head: (warning ? -0.13 : fire*0.11)*(1-collapse) - 0.09 * inhale,
                    tail: sin(t*1.75)*0.14 + tail*0.75 - coil*0.38,
                    tailDrive: tail - coil*0.52)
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
