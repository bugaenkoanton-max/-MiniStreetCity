import Foundation
import GameCore
import RealityKit
import simd

@MainActor
final class BossRig {
    static let assetName = "boss-reptile"
    private static let jointNames = [
        "boss-torso", "boss-head", "boss-jaw", "boss-left-arm", "boss-right-arm",
        "boss-left-leg", "boss-right-leg", "boss-tail", "boss-breath-origin"
    ] + (0..<7).map { "boss-tail-joint-\($0)" }

    private struct AssetRig: Decodable {
        let heightMeters: Float
        let joints: [String]
        let anchors: [String: [Float]]
    }

    @MainActor
    private final class SkinPose {
        private struct Target {
            let mesh: ModelEntity
            let order: [Int]
            let usesCanonicalOrder: Bool
        }

        private struct Anchor {
            let joint: Int
            let point: SIMD4<Float>
        }

        private let targets: [Target]
        private let indices: [String: Int]
        private let parents: [Int?]
        private let order: [Int]
        private let bind: [Transform]
        private let modelToRig: simd_float4x4
        private let parentBases: [simd_quatf]
        private let anchors: [String: Anchor]
        private var local: [Transform]
        private var world: [simd_float4x4]

        init?(root: Entity, data: AssetRig) {
            let names = data.joints.map(Self.leaf)
            guard !names.isEmpty, Set(names).count == names.count else { return nil }
            let indices = Dictionary(uniqueKeysWithValues: names.enumerated().map { ($1, $0) })
            let pathIndices = Dictionary(uniqueKeysWithValues: data.joints.enumerated().map { ($1, $0) })
            let parents = data.joints.map { path in
                path.lastIndex(of: "/").flatMap { pathIndices[String(path[..<$0])] }
            }
            let order = data.joints.indices.sorted {
                data.joints[$0].split(separator: "/").count < data.joints[$1].split(separator: "/").count
            }

            let targets = Self.skinnedMeshes(in: root).compactMap { mesh -> Target? in
                let mapped = mesh.jointNames.compactMap { indices[Self.leaf($0)] }
                guard mapped.count == names.count, Set(mapped).count == names.count,
                      mesh.jointTransforms.count == names.count else { return nil }
                return Target(mesh: mesh, order: mapped, usesCanonicalOrder: mapped.elementsEqual(names.indices))
            }
            guard let reference = targets.first else { return nil }
            var bind = Array(repeating: Transform(), count: names.count)
            for (source, destination) in reference.order.enumerated() {
                bind[destination] = reference.mesh.jointTransforms[source]
            }
            let modelToRig = reference.mesh.transformMatrix(relativeTo: root)
            let world = Self.worldTransforms(bind, parents: parents, order: order)
            let points = [
                "boss_breath_origin": "boss_head",
                "boss_left_sole": "boss_left_foot",
                "boss_right_sole": "boss_right_foot",
            ]
            var anchors: [String: Anchor] = [:]
            for (name, jointName) in points {
                guard let value = data.anchors[name], value.count == 3, value.allSatisfy(\.isFinite),
                      let index = indices[jointName] else { return nil }
                let position = SIMD4<Float>(value[0], value[1], value[2], 1)
                let point = simd_inverse(modelToRig * world[index]) * position
                anchors[name] = Anchor(joint: index, point: point)
            }
            parentBases = parents.map {
                Transform(matrix: modelToRig * ($0.map { world[$0] } ?? matrix_identity_float4x4)).rotation
            }
            self.targets = targets
            self.indices = indices
            self.parents = parents
            self.order = order
            self.bind = bind
            self.modelToRig = modelToRig
            self.anchors = anchors
            local = bind
            self.world = world
        }

        private static func leaf(_ path: String) -> String {
            path.split(separator: "/").last.map(String.init) ?? path
        }

        private static func skinnedMeshes(in entity: Entity) -> [ModelEntity] {
            var meshes = entity.children.flatMap { skinnedMeshes(in: $0) }
            if let model = entity as? ModelEntity, !model.jointNames.isEmpty { meshes.append(model) }
            return meshes
        }

        private static func worldTransforms(
            _ local: [Transform], parents: [Int?], order: [Int]
        ) -> [simd_float4x4] {
            var world = Array(repeating: matrix_identity_float4x4, count: local.count)
            for index in order {
                let parent = parents[index].map { world[$0] } ?? matrix_identity_float4x4
                world[index] = parent * local[index].matrix
            }
            return world
        }

        func contains(_ name: String) -> Bool {
            indices[name] != nil || anchors[name] != nil
        }

        func rotate(_ name: String, by angle: Float, axis: SIMD3<Float>) {
            guard let index = indices[name] else { return }
            let localAxis = parentBases[index].inverse.act(axis)
            local[index].rotation = simd_quatf(angle: angle, axis: localAxis) * bind[index].rotation
        }

        func update() {
            world = Self.worldTransforms(local, parents: parents, order: order)
            for target in targets {
                target.mesh.jointTransforms = target.usesCanonicalOrder ? local : target.order.map { local[$0] }
            }
        }

        func anchor(_ name: String) -> SIMD4<Float>? {
            guard let anchor = anchors[name] else { return nil }
            return modelToRig * world[anchor.joint] * anchor.point
        }
    }

    private struct DorsalSurface {
        let mesh: ModelEntity
        let materials: [any Material]
    }

    let root: Entity
    let assetLoaded: Bool
    let height: Float
    let requiredJoints: Int
    let dorsalGroupCount: Int
    private let fallbackJoints: [String: Entity]
    private let skin: SkinPose?
    private let dorsal: [DorsalSurface]
    private var chargeBand = 0

    init() {
        var model: Entity?
        var loadedSkin: SkinPose?
        var authoredHeight: Float?
        if let url = Bundle.main.url(forResource: Self.assetName, withExtension: "usdz"),
           let metadata = Bundle.main.url(forResource: Self.assetName + "-rig", withExtension: "json"),
           let data = try? Data(contentsOf: metadata),
           let recipe = try? JSONDecoder().decode(AssetRig.self, from: data),
           let imported = try? Entity.load(contentsOf: url) {
            if (10...20).contains(recipe.heightMeters),
               let candidate = SkinPose(root: imported, data: recipe),
               Self.jointNames.allSatisfy({ candidate.contains(Self.usdName($0)) }),
               (0..<8).allSatisfy({ !Self.dorsalSurfaces($0, in: imported).isEmpty }) {
                model = imported
                loadedSkin = candidate
                authoredHeight = recipe.heightMeters
            }
        }
        let boss = model ?? BossPreview.make()
        root = boss
        skin = loadedSkin
        assetLoaded = model != nil
        height = authoredHeight ?? boss.visualBounds(relativeTo: boss).extents.y
        let required = Self.jointNames.compactMap { name in
            Self.find(name, in: boss).map { (name, $0) }
        }
        fallbackJoints = Dictionary(uniqueKeysWithValues: required)
        requiredJoints = loadedSkin == nil ? required.count : Self.jointNames.count
        let plates = (0..<8).map { Self.dorsalSurfaces($0, in: boss) }
        dorsalGroupCount = plates.filter { !$0.isEmpty }.count
        dorsal = plates.flatMap { $0 }
    }

    private static func usdName(_ name: String) -> String {
        name.replacingOccurrences(of: "-", with: "_")
    }

    private static func find(_ name: String, in root: Entity) -> Entity? {
        root.findEntity(named: usdName(name)) ?? root.findEntity(named: name)
    }

    private static func dorsalSurfaces(_ index: Int, in root: Entity) -> [DorsalSurface] {
        guard let plate = find("boss-dorsal-\(index)", in: root) else { return [] }
        return modelSurfaces(in: plate)
    }

    private static func modelSurfaces(in entity: Entity) -> [DorsalSurface] {
        var surfaces = entity.children.flatMap { modelSurfaces(in: $0) }
        if let mesh = entity as? ModelEntity, let model = mesh.model {
            surfaces.append(DorsalSurface(mesh: mesh, materials: model.materials))
        }
        return surfaces
    }

    func apply(_ pose: BossVisualMotion.Pose, time: Float, tailAttack: Float) {
        rotate("boss-left-leg", pose.stride)
        rotate("boss-right-leg", -pose.stride)
        let leftKnee = -max(0, pose.stride) * 0.55
        let rightKnee = -max(0, -pose.stride) * 0.55
        rotate("boss-left-knee", leftKnee)
        rotate("boss-right-knee", rightKnee)
        rotate("boss-left-foot", -(pose.stride + leftKnee) * 0.72)
        rotate("boss-right-foot", (pose.stride - rightKnee) * 0.72)
        rotate("boss-left-arm", pose.armSwing)
        rotate("boss-right-arm", pose.armSwing - pose.stride * 0.4)
        rotate("boss-head", pose.head)
        // The imported bind pose already has an open mouth.
        let jawPitch = skin == nil ? pose.jawPitch : max(0, 0.63 + pose.jawPitch)
        rotate("boss-jaw", jawPitch)
        rotate("boss-tail", pose.tail, axis: [0, 1, 0])
        for index in 0..<7 {
            let angle = BossVisualMotion.tailJoint(time: time, index: index, attack: tailAttack)
            rotate("boss-tail-joint-\(index)", angle, axis: [0, 1, 0])
        }
        skin?.update()
    }

    private func rotate(_ name: String, _ angle: Float, axis: SIMD3<Float> = [1, 0, 0]) {
        if let skin {
            skin.rotate(Self.usdName(name), by: angle, axis: axis)
        } else {
            fallbackJoints[name]?.orientation = simd_quatf(angle: angle, axis: axis)
        }
    }

    private func position(of name: String, relativeTo scene: Entity) -> SIMD3<Float>? {
        guard let position = skin?.anchor(name) else { return nil }
        let point = root.transformMatrix(relativeTo: scene) * position
        return [point.x, point.y, point.z]
    }

    func plantFeet(relativeTo scene: Entity) {
        let first = position(of: "boss_left_sole", relativeTo: scene)?.y
        let second = position(of: "boss_right_sole", relativeTo: scene)?.y
        guard let first, let second else { return }
        root.position.y -= min(0.95, max(-0.95, min(first, second)))
    }

    func breathOrigin(relativeTo scene: Entity) -> SIMD3<Float>? {
        position(of: "boss_breath_origin", relativeTo: scene) ??
            fallbackJoints["boss-breath-origin"]?.position(relativeTo: scene)
    }

    func setChargeBand(_ band: Int) {
        guard band != chargeBand else { return }
        chargeBand = band
        let tint = CityArt.color(band == 2 ? 0xFAD8A0 : 0xD17D40)
        for surface in dorsal {
            guard var model = surface.mesh.model else { continue }
            if band == 0 {
                model.materials = surface.materials
            } else {
                model.materials = surface.materials.map { material in
                    guard var skin = material as? PhysicallyBasedMaterial else { return material }
                    skin.emissiveColor = .init(color: tint)
                    skin.emissiveIntensity = band == 2 ? 0.75 : 0.35
                    return skin
                }
            }
            surface.mesh.model = model
        }
    }
}
