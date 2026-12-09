import Foundation

/// Fixed street plantings shared by scene setup and clearance checks. Distances are in metres.
public struct CityPlanting: Sendable {
    public enum Tree: String, CaseIterable, Sendable {
        case palm = "Palm", quiver = "Quiver", youngQuiver = "YoungQuiver"

        var height: Float {
            switch self {
            case .palm: return 5.1
            case .quiver: return 2.95
            case .youngQuiver: return 1.68
            }
        }
    }

    public let tree: Tree
    public let position: SIMD2<Float>
    public let height: Float
    public let yaw: Float
    public let shrubOffset: SIMD2<Float>
    public let shrubDiameter: Float
    public let alternateShrub: Bool

    public static func sites(in layout: CityLayout) -> [Self] {
        let walls = layout.buildings.map(BossBuildingFootprint.init(lot:))
        var sites: [Self] = []
        for (street, x) in layout.roadCenters.enumerated() {
            for (crossing, z) in layout.roadCenters.enumerated() {
                for (edge, side) in [Float(-1), 1].enumerated() {
                    let slot = (street * 3 + crossing * 2 + edge) % 8
                    let tree: Tree = slot < 4 ? .palm : (slot < 6 ? .quiver : .youngQuiver)
                    let yaw = x * 0.13 + z * 0.07 + side * 1.3
                    let height = tree.height * (1 + 0.12 * sin(yaw))
                    // Enclose the entire square bed and the crowns in either level of detail.
                    let clearance = max(1.03, height * 0.34)
                    let cornerX = x + side * (layout.roadWidth / 2 + 2.56)
                    let setback = layout.roadWidth / 2 + 3.3
                    let oppositeX = x - side * (layout.roadWidth / 2 + 2.56)
                    // Some corners have facades on both sides of the cross street.
                    let candidates = [SIMD2(cornerX, z - setback), SIMD2(cornerX, z + setback),
                                      SIMD2(oppositeX, z + setback), SIMD2(oppositeX, z - setback),
                                      SIMD2(oppositeX, z + setback + 4), SIMD2(oppositeX, z - setback - 4)]
                    guard let point = candidates.first(where: { point in
                        abs(point.x) + clearance <= layout.halfExtent &&
                        abs(point.y) + clearance <= layout.halfExtent &&
                        sites.allSatisfy {
                            let delta = point - $0.position
                            return dot(delta, delta) >= 16
                        } &&
                        walls.allSatisfy {
                            let gap = point - $0.closest(to: point)
                            return dot(gap, gap) >= clearance * clearance
                        }
                    }) else { continue }
                    sites.append(Self(tree: tree, position: point, height: height, yaw: yaw,
                                      shrubOffset: [side * 0.35, 0.29 * cos(yaw)],
                                      shrubDiameter: 0.56 + 0.06 * sin(yaw),
                                      alternateShrub: (street + crossing + edge).isMultiple(of: 2)))
                }
            }
        }
        return sites
    }

    public func useNearDetail(viewpoint: SIMD3<Float>, wasNear: Bool) -> Bool {
        let dx = viewpoint.x - position.x, dz = viewpoint.z - position.y
        let dy = max(0, max(-viewpoint.y, viewpoint.y - height))
        let radius: Float = wasNear ? 46 : 38
        return dx * dx + dy * dy + dz * dz < radius * radius
    }
}
