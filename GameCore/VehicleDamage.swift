import Foundation

/// Arcade vehicle condition, independent of rendering. All figures are game balance.
public enum VehicleDamage {
    public static func collisionDamage(speed: Float, armored: Bool = false) -> Int {
        guard speed.isFinite else { return 0 }
        let magnitude = min(30, abs(speed))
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

    public static func smokeInterval(condition: Int) -> Float? {
        if condition <= 20 { return 0.25 }
        if condition <= 45 { return 0.65 }
        return nil
    }
}
