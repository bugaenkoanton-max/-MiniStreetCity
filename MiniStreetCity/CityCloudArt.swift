import RealityKit

/// Distant scenery only: no collision, physics or update-loop work.
@MainActor
enum CityCloudArt {
    private static let banks: [(center: SIMD3<Float>, width: Float)] = [
        ([  18, 43, -360], 32), ([ 245, 47, -270], 26),
        ([ 369, 43,   28], 34), ([ 260, 50,  248], 29),
        ([ -28, 45,  360], 35), ([-273, 48,  260], 25),
        ([-364, 44,  -25], 33), ([-252, 49, -270], 28)
    ]

    static func install(under root: Entity) {
        let group = Entity()
        group.name = "distant-clouds"
        let mesh = MeshResource.generateSphere(radius: 1)
        let bright = UnlitMaterial(color: CityArt.color(0xFFF9ED))
        let underside = UnlitMaterial(color: CityArt.color(0xEDF2FA))
        for bank in banks {
            let lobes: [(offset: SIMD3<Float>, scale: SIMD3<Float>, material: UnlitMaterial)] = [
                ([0, 0, 0], [bank.width, 3.4, 11], underside),
                ([-bank.width * 0.28, 2, 0], [bank.width * 0.56, 5.8, 10], bright),
                ([bank.width * 0.22, 2.8, -1], [bank.width * 0.58, 7.1, 10], bright)
            ]
            for lobe in lobes {
                let puff = ModelEntity(mesh: mesh, materials: [lobe.material])
                puff.position = bank.center + lobe.offset
                puff.scale = lobe.scale
                group.addChild(puff)
            }
        }
        root.addChild(group)
    }
}
