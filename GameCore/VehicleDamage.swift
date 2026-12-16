import Foundation

/// Arcade vehicle condition, independent of rendering. All figures are game balance.
public enum VehicleDamage {
    public enum Panel: CaseIterable, Equatable, Sendable { case front, rear, left, right }

    /// Compact cosmetic state; handling continues to use the vehicle-wide condition.
    public struct Panels: Equatable, Sendable {
        private var front = 100
        private var rear = 100
        private var left = 100
        private var right = 100

        public init() {}

        public func condition(for panel: Panel) -> Int {
            switch panel {
            case .front: return front
            case .rear: return rear
            case .left: return left
            case .right: return right
            }
        }

        /// One effect per presentation frame; prefer the largest fresh condition drop.
        public func impactEffectPanel(since previous: Panels) -> Panel? {
            var strongest: Panel?
            var largestDrop = 0
            for panel in Panel.allCases {
                let drop = previous.condition(for: panel) - condition(for: panel)
                if drop > largestDrop {
                    largestDrop = drop
                    strongest = panel
                }
            }
            return strongest
        }

        public mutating func record(_ damage: Int, toward impact: SIMD2<Float>, yaw: Float) {
            guard damage > 0, let panel = VehicleDamage.panel(toward: impact, yaw: yaw) else { return }
            let remaining = VehicleDamage.afterImpact(condition: condition(for: panel), damage: damage)
            switch panel {
            case .front: front = remaining
            case .rear: rear = remaining
            case .left: left = remaining
            case .right: right = remaining
            }
        }
    }

    /// Converts the direction from the vehicle to an impact into a local panel.
    public static func panel(toward impact: SIMD2<Float>, yaw: Float) -> Panel? {
        guard yaw.isFinite, impact.x.isFinite, impact.y.isFinite, impact != .zero else { return nil }
        let nose = forward(yaw)
        let along = dot(impact, nose)
        let across = dot(impact, SIMD2(-nose.y, nose.x))
        if abs(along) >= abs(across) { return along >= 0 ? .front : .rear }
        return across >= 0 ? .right : .left
    }

    public static func impactEffectOffset(
        _ panel: Panel?, halfWidth: Float, halfLength: Float, height: Float = 0.62
    ) -> SIMD3<Float> {
        switch panel ?? .front {
        case .front: return [0, height, -halfLength]
        case .rear: return [0, height, halfLength]
        case .left: return [-halfWidth, height, 0]
        case .right: return [halfWidth, height, 0]
        }
    }

    public static func collisionDamage(speed: Float, armored: Bool = false, surfaceAlignment: Float = 1) -> Int {
        guard speed.isFinite else { return 0 }
        let alignment = surfaceAlignment.isFinite ? min(1, max(0, surfaceAlignment)) : 1
        // A scrape still wears the touched panel, but only a direct hit
        // uses the entire travel speed for damage. This is arcade tuning.
        let magnitude = min(30, abs(speed)) * (0.30 + 0.70 * alignment)
        guard magnitude >= 3 else { return 0 }
        let damage = Int(((magnitude - 2) * 1.5).rounded())
        return armored ? max(1, damage / 2) : damage
    }

    public static func afterImpact(condition: Int, damage: Int) -> Int {
        max(0, min(100, condition) - max(0, min(100, damage)))
    }

    public static func powerFactor(condition: Int) -> Float {
        let health = Float(max(0, min(100, condition)))
        // A battered vehicle can still crawl; avoid trapping the player in the mission.
        return health >= 65 ? 1 : 0.28 + 0.72 * health / 65
    }

    public static func steeringFactor(condition: Int) -> Float {
        let health = Float(max(0, min(100, condition)))
        return health >= 50 ? 1 : 0.60 + 0.40 * health / 50
    }

    public enum ImportedPart: Equatable, Sendable { case paint, glass, light }

    /// Blender material-batch names can occur on a USD parent transform rather than
    /// on the RealityKit entity owning the ModelComponent. Match complete tokens.
    public static func importedPart(named name: String) -> ImportedPart? {
        let tokens = name.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        let joined = "_" + tokens.joined(separator: "_") + "_"
        if joined.contains("_phare_glass_") || joined.contains("_white_light_") || joined.contains("_red_light_") { return .light }
        if tokens.contains("carroserie") { return .paint }
        if tokens.contains("glass") { return .glass }
        return nil
    }

    public enum Appearance: Int, Sendable { case pristine, scuffed, damaged, severe }

    public static func appearance(condition: Int) -> Appearance {
        if condition <= 25 { return .severe }
        if condition <= 55 { return .damaged }
        if condition <= 85 { return .scuffed }
        return .pristine
    }

    public struct SideScuffs: Equatable, Sendable {
        public let left: Bool
        public let right: Bool

        public init(left: Bool, right: Bool) {
            self.left = left
            self.right = right
        }
    }

    /// Side-specific overlays use local damage; legacy previews have only total condition.
    public static func sideScuffs(condition: Int, panels: Panels? = nil) -> SideScuffs {
        SideScuffs(left: appearance(condition: panels?.condition(for: .left) ?? condition) != .pristine,
                   right: appearance(condition: panels?.condition(for: .right) ?? condition) != .pristine)
    }

    public static func smokeInterval(condition: Int) -> Float? {
        if condition <= 20 { return 0.25 }
        if condition <= 45 { return 0.65 }
        return nil
    }
}
