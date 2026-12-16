import RealityKit
import UIKit
import simd

@MainActor
enum BossEffectArt {
    enum Image: String {
        case flame = "boss-flame", dust = "masonry-dust"
        case fracture = "facade-fracture", scorch = "facade-scorch", warning = "boss-strike-warning"
    }

    private static var templates: [Image: ModelEntity] = [:]

    static func card(_ image: Image) -> ModelEntity? {
        if let template = templates[image] { return template.clone(recursive: false) }
        guard let url = Bundle.main.url(forResource: image.rawValue, withExtension: "png"),
              let texture = try? TextureResource.load(contentsOf: url,
                withName: image.rawValue, options: .init(semantic: .color)) else { return nil }
        // Flame starts at local X=0; every other card is centred on its contact.
        let x: Float = image == .flame ? 0 : -0.5
        var mesh = MeshDescriptor()
        mesh.positions = MeshBuffers.Positions([[x,-0.5,0], [x+1,-0.5,0], [x+1,0.5,0], [x,0.5,0]])
        mesh.normals = MeshBuffers.Normals(Array(repeating: SIMD3<Float>(0,0,1), count: 4))
        mesh.textureCoordinates = MeshBuffers.TextureCoordinates([[0,0],[1,0],[1,1],[0,1]])
        // Reverse every triangle to show both faces on iOS 17 as well.
        mesh.primitives = .triangles([0,1,2,0,2,3,2,1,0,3,2,0])
        guard let resource = try? MeshResource.generate(from: [mesh]) else { return nil }
        var material = UnlitMaterial()
        material.color = .init(tint: .white, texture: .init(texture))
        material.blending = .transparent(opacity: .init(floatLiteral: 1))
        let template = ModelEntity(mesh: resource, materials: [material])
        templates[image] = template
        return template.clone(recursive: false)
    }
}

/// A single short burst tracks the animated jaw. Both sheets share one mesh and texture.
@MainActor
final class BossBreathArt {
    private let node = Entity()
    private var target: SIMD3<Float>?
    private var age: Float = 0
    private let duration: Float = 0.48
    private let travelTime: Float = 0.12
    private var preparing = false
    var isActive: Bool { target != nil }

    private func attach(at point: SIMD3<Float>, in root: Entity) {
        if node.children.isEmpty {
            guard let first = BossEffectArt.card(.flame) else { return }
            let second = first.clone(recursive: false)
            second.orientation = simd_quatf(angle: .pi / 2, axis: [1,0,0])
            node.addChild(first)
            node.addChild(second)
            root.addChild(node)
        }
        target = point
        node.isEnabled = true
    }

    func prepare(at point: SIMD3<Float>, progress: Float, in root: Entity) {
        attach(at: point, in: root)
        preparing = true
        age = progress * travelTime
    }

    func ignite(at point: SIMD3<Float>, in root: Entity) {
        attach(at: point, in: root)
        preparing = false
        age = travelTime
    }

    func cancelPreparation() { if preparing { reset() } }

    func step(origin: SIMD3<Float>, delta: Float) {
        guard let target else { return }
        if !preparing { age += max(0, delta) }
        let t = age / duration
        let axis = target - origin
        let distance = simd_length(axis)
        guard t < 1, distance > 0.02 else { reset(); return }
        let reach = min(1, age / travelTime)
        let retreat = max(0, (t - 0.65) / 0.35)
        node.position = origin + axis * retreat
        let direction = simd_quatf(from: SIMD3<Float>(1,0,0), to: axis / distance)
        node.orientation = direction * simd_quatf(angle: t * 2.6, axis: [1,0,0])
        let spread = (1.8 + distance * 0.13) * (1 - retreat * 0.8)
        node.scale = [max(0.01, distance * (reach - retreat)), spread, spread]
    }

    func reset() { target = nil; preparing = false; node.isEnabled = false }
}
