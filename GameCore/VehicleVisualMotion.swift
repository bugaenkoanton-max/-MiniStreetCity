import Foundation

/// Render-only motion for fictional vehicle previews. No collision or damage changes.
public enum VehicleVisualMotion {
    private static let straight: Float = 2.60
    private static let radius: Float = 0.34
    private static var loopLength: Float { 2 * straight + 2 * .pi * radius }

    public static func wrappedTrackTravel(_ travel: Float) -> Float {
        guard travel.isFinite else { return 0 }
        let remainder = travel.truncatingRemainder(dividingBy: loopLength)
        return remainder < 0 ? remainder + loopLength : remainder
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

    /// Signed travel prevents wheels spinning through blocked movement or teleporting.
    public static func wheelMotion(previous: CarState?, current: CarState, radius: Float,
                                   previousRoll: Float, usesDriverSteering: Bool) -> (roll: Float, steering: Float) {
        guard let previous, radius.isFinite, radius > 0 else { return (0, 0) }
        let delta = current.position - previous.position
        let distanceSquared = delta.x * delta.x + delta.y * delta.y
        guard distanceSquared.isFinite, distanceSquared < 9 else { return (0, 0) }
        let heading = SIMD2<Float>(sin(current.yaw), -cos(current.yaw))
        let signedTravel = delta.x * heading.x + delta.y * heading.y
        let roll = (previousRoll - signedTravel / radius).truncatingRemainder(dividingBy: 2 * .pi)
        let yawDelta = (current.yaw - previous.yaw).remainder(dividingBy: 2 * .pi)
        let turn = usesDriverSteering ? current.steeringAngle :
            (abs(signedTravel) > 0.005 ? atan(2.72 * yawDelta / signedTravel) : 0)
        return (roll, max(-0.53, min(0.53, turn)))
    }

    public static func rotorSpeed(previous: Float, running: Bool, delta: Float) -> Float {
        guard previous.isFinite, delta.isFinite, delta >= 0 else { return 0 }
        let speed = max(0, min(22, previous))
        return running ? min(22, speed + delta * 11) : max(0, speed - delta * 7)
    }
}
