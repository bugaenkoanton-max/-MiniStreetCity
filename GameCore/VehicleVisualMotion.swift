import Foundation

/// Render-only motion for fictional vehicle previews. No collision or damage changes.
public enum VehicleVisualMotion {
    /// A closed track centerline in the vehicle's Y/Z plane, starting on the lower run.
    public struct TrackPath: Sendable {
        private struct Segment: Sendable {
            let point: SIMD2<Float>
            let delta: SIMD2<Float>
            let start: Float
            let end: Float
            let pitch: Float
        }

        private let segments: [Segment]
        public let length: Float

        public init?(points: [SIMD2<Float>]) {
            guard points.count >= 3 else { return nil }
            var segments: [Segment] = []
            var length: Float = 0
            for index in points.indices {
                let point = points[index]
                let delta = points[(index + 1) % points.count] - point
                let distance = hypot(delta.x, delta.y)
                let end = length + distance
                guard end.isFinite, distance > 0.0001 else { return nil }
                segments.append(Segment(point: point, delta: delta, start: length, end: end,
                                        pitch: atan2(-delta.x, delta.y)))
                length = end
            }
            self.segments = segments
            self.length = length
        }

        public func wrappedTravel(_ travel: Float) -> Float {
            VehicleVisualMotion.wrappedDistance(travel, length: length)
        }

        public func pose(travel: Float, index: Int, count: Int) -> (y: Float, z: Float, pitch: Float) {
            let distance = wrappedTravel(travel + Float(index) * length / Float(max(count, 1)))
            var lower = 0
            var upper = segments.count - 1
            while lower < upper {
                let middle = (lower + upper) / 2
                if distance < segments[middle].end { upper = middle }
                else { lower = middle + 1 }
            }
            let segment = segments[lower]
            let fraction = (distance - segment.start) / (segment.end - segment.start)
            let point = segment.point + fraction * segment.delta
            return (point.x, point.y, segment.pitch)
        }
    }

    private static let straight: Float = 2.60
    private static let radius: Float = 0.34
    private static var loopLength: Float { 2 * straight + 2 * .pi * radius }

    public static func wrappedTrackTravel(_ travel: Float) -> Float {
        wrappedDistance(travel, length: loopLength)
    }

    private static func wrappedDistance(_ travel: Float, length: Float) -> Float {
        guard travel.isFinite else { return 0 }
        let remainder = travel.truncatingRemainder(dividingBy: length)
        let wrapped = remainder < 0 ? remainder + length : remainder
        return wrapped < length ? wrapped : 0
    }

    public static func trackPose(travel: Float, index: Int, count: Int) -> (y: Float, z: Float, pitch: Float) {
        let d = wrappedTrackTravel(travel + Float(index) * loopLength / Float(max(count, 1)))
        let arc = .pi * radius
        let bottom: Float = 0.06
        if d < straight { return (bottom, -straight / 2 + d, 0) }
        if d < straight + arc {
            let a = (d - straight) / radius
            return (bottom + radius * (1 - cos(a)), straight / 2 + radius * sin(a), -a)
        }
        if d < 2 * straight + arc {
            return (bottom + 2 * radius, straight / 2 - (d - straight - arc), -.pi)
        }
        let a = (d - 2 * straight - arc) / radius
        return (bottom + radius * (1 + cos(a)), -straight / 2 - radius * sin(a), -.pi - a)
    }

    /// Parked street wheels can retain their pose without recalculating travel.
    /// A driver change still refreshes the steering source with no movement.
    public static func needsStreetWheelUpdate(previous: CarState?, current: CarState,
                                              steeringSourceChanged: Bool) -> Bool {
        guard let previous else { return true }
        return steeringSourceChanged || previous.position != current.position ||
            previous.yaw != current.yaw || previous.steeringAngle != current.steeringAngle ||
            abs(current.speed) > 0.001 || abs(previous.speed) > 0.001
    }

    /// Signed travel prevents wheels spinning through blocked movement or teleporting.
    public static func wheelMotion(previous: CarState?, current: CarState, radius: Float,
                                   previousRoll: Float, usesDriverSteering: Bool) -> (roll: Float, steering: Float) {
        guard radius.isFinite, radius > 0 else { return (0, 0) }
        let driverAngle = usesDriverSteering && current.steeringAngle.isFinite
            ? max(-0.53, min(0.53, current.steeringAngle)) : 0
        // A fresh or reset pose has no wheel travel to integrate, but still
        // needs the current steering before stationary updates can be skipped.
        guard let previous else { return (0, driverAngle) }
        let delta = current.position - previous.position
        let distanceSquared = delta.x * delta.x + delta.y * delta.y
        guard distanceSquared.isFinite, distanceSquared < 9 else { return (0, driverAngle) }
        let heading = SIMD2<Float>(sin(current.yaw), -cos(current.yaw))
        let signedTravel = delta.x * heading.x + delta.y * heading.y
        let roll = (previousRoll - signedTravel / radius).truncatingRemainder(dividingBy: 2 * .pi)
        let yawDelta = (current.yaw - previous.yaw).remainder(dividingBy: 2 * .pi)
        let turn = usesDriverSteering ? driverAngle :
            (abs(signedTravel) > 0.005 ? atan(2.72 * yawDelta / signedTravel) : 0)
        return (roll, max(-0.53, min(0.53, turn)))
    }

    /// Integrate the rotation across the speed ramp, including hitting the
    /// speed cap or stopping partway through a rendered frame.
    public static func rotorStep(previous: Float, running: Bool, delta: Float) -> (speed: Float, travel: Float) {
        guard previous.isFinite, delta.isFinite, delta >= 0 else { return (0, 0) }
        let start = max(0, min(22, previous))
        let rate: Float = running ? 11 : -7
        let goal: Float = running ? 22 : 0
        let ramp = min(delta, (goal - start) / rate)
        let speed = max(0, min(22, start + rate * ramp))
        let travel = (start + speed) * 0.5 * ramp + speed * (delta - ramp)
        return (speed, travel.isFinite ? travel : 0)
    }

    public static func rotorSpeed(previous: Float, running: Bool, delta: Float) -> Float {
        rotorStep(previous: previous, running: running, delta: delta).speed
    }
}
