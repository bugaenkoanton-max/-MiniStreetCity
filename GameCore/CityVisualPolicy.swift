import Foundation

/// Rendering-only policy: distance to the building volume, never a collision edit.
public enum CityVisualPolicy {
    /// Match increasing renderer slots against the crowd's ascending, possibly sparse IDs.
    /// Start the cursor at zero each frame: each member is consumed at most once.
    public static func nextPedestrian(in people: [PedestrianState], for slot: Int,
                                      cursor: inout Int) -> PedestrianState? {
        while cursor < people.endIndex, people[cursor].id < slot { cursor += 1 }
        guard cursor < people.endIndex, people[cursor].id == slot else { return nil }
        let person = people[cursor]
        cursor += 1
        return person
    }

    public static func shouldRefresh(previous: SIMD3<Float>?, current: SIMD3<Float>) -> Bool {
        guard current.x.isFinite, current.y.isFinite, current.z.isFinite else { return false }
        guard let previous else { return true }
        let d = current - previous
        return d.x * d.x + d.y * d.y + d.z * d.z >= 16
    }

    public static func useNearDetail(for lot: BuildingLot, viewpoint: SIMD3<Float>, wasNear: Bool,
                                     coastalModel: Bool = false) -> Bool {
        let dx = max(0, abs(viewpoint.x - lot.position.x) - lot.size.x / 2)
        let dz = max(0, abs(viewpoint.z - lot.position.y) - lot.size.y / 2)
        let dy = max(0, max(-viewpoint.y, viewpoint.y - lot.height))
        let radius: Float = coastalModel ? (wasNear ? 52 : 42) : (wasNear ? 82 : 70)
        return dx * dx + dy * dy + dz * dz < radius * radius
    }
}
