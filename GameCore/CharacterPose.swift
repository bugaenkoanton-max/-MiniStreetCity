import Foundation

/// Playback of the six trimmed clips in the bundled character rigs.
public enum CharacterPose: String, Sendable {
    case idle, walk, run, seated, enter, exit

    public static let walkDuration: TimeInterval = 32.0 / 30
    public static let runDuration: TimeInterval = 22.0 / 30

    private var strideDuration: TimeInterval? {
        switch self {
        case .walk: return Self.walkDuration
        case .run: return Self.runDuration
        default: return nil
        }
    }

    public static func onFoot(speed: Float, previous: Self?) -> Self {
        guard speed.isFinite, speed > 0 else { return .idle }
        let moving = previous == .walk || previous == .run
        if speed < (moving ? 0.08 : 0.14) { return .idle }
        return speed >= (previous == .run ? 2.35 : 2.55) ? .run : .walk
    }

    public func playbackRate(speed: Float, height: Float) -> Float {
        // Mean backward speed of both toe bases during midstance in Danya's USDZ.
        // The other two rigs share the capture at their own standing height.
        let referenceSpeed: Float
        switch self {
        case .walk: referenceSpeed = 1.27
        case .run: referenceSpeed = 3.03
        default: return 1
        }
        guard height.isFinite, height > 0, speed.isFinite else { return 1 }
        let rate = speed / (referenceSpeed * height / 1.533)
        // Followers can briefly catch up at 12 m/s. Keep their cadence bounded.
        return min(self == .walk ? 2.05 : 1.8, max(0.06, rate))
    }

    public func timeMatchingStride(of previous: Self?, at time: TimeInterval) -> TimeInterval? {
        guard let source = previous?.strideDuration, let destination = strideDuration,
              time.isFinite, time >= 0 else { return nil }
        // Both clips bring the right support foot under the hip a quarter-cycle in.
        return time.truncatingRemainder(dividingBy: source) / source * destination
    }
}
