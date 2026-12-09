import Foundation

/// Reference dimensions of the authored downtown meshes. Gameplay still uses the original lots.
public struct CoastalBuilding: Sendable {
    public enum Kind: String, Sendable { case arcade = "Arcade", hotel = "Hotel", works = "Works" }

    public let kind: Kind
    public let storeys: Int
    public let wallHeight: Float
    public let scaleY: Float
    public var assetKey: String { kind.rawValue + String(storeys) }

    public init?(lot: BuildingLot) {
        guard lot.landmark == nil, lot.height > 0 else { return nil }
        switch lot.style {
        case 0: kind = .arcade
        case 1: kind = .hotel
        case 2: kind = .works
        default: return nil
        }
        storeys = lot.height <= 10 ? 3 : (lot.height <= 15 ? 4 : 6)
        scaleY = lot.height / (Float(storeys) * 3.2)
        wallHeight = lot.height - (kind == .hotel ? 0.66 : 1.25) * scaleY
    }

    /// The meshes face local -Z. Choose the public road nearest an exterior wall.
    public func placement(on lot: BuildingLot, roadCenters: [Float]) -> (yaw: Float, scale: SIMD3<Float>) {
        let dx = roadCenters.map { $0 - lot.position.x }.min { abs($0) < abs($1) } ?? 0
        let dz = roadCenters.map { $0 - lot.position.y }.min { abs($0) < abs($1) } ?? 0
        let facesX = abs(dx) - lot.size.x / 2 < abs(dz) - lot.size.y / 2
        let yaw: Float
        if facesX { yaw = dx < 0 ? .pi / 2 : -.pi / 2 }
        else { yaw = dz > 0 ? .pi : 0 }
        let width = facesX ? lot.size.y : lot.size.x
        let depth = facesX ? lot.size.x : lot.size.y
        return (yaw, [width / 16, scaleY, depth / 16])
    }
}
