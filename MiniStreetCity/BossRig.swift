import Foundation
import GameCore
import RealityKit
import simd

@MainActor
final class BossRig {
    static let assetName = "boss-reptile"
    private static let dorsalMaterialName = "Dorsal_osteoderm"
    private static let dorsalRoughness: Float = 0.75
    private static let jointNames = [
        "boss-torso", "boss-head", "boss-jaw", "boss-left-arm", "boss-right-arm",
        "boss-left-leg", "boss-right-leg", "boss-tail", "boss-breath-origin"
    ] + (0..<7).map { "boss-tail-joint-\($0)" }

    private struct AssetRig: Decodable {
        let heightMeters: Float
        let joints: [String]
        let restTranslations: [[Float]]
        let anchors: [String: [Float]]
    }

    private enum ImportFailure: Error {
        case missingResources
        case invalidRestPose
        case missingJoints(names: [String], meshes: [String])
        case missingDorsalMaterial(materials: [String])
    }

    @MainActor
    private final class SkinPose {
        private struct Target {
            let mesh: ModelEntity
            let jointIndices: [Int?]
            let bind: [Transform]
        }

        private struct Anchor {
            let joint: Int
            let point: SIMD4<Float>
        }

        private struct LegBinding {
            let leg: BossVisualMotion.Leg
            let right: Bool
            let hip: Int
            let knee: Int
            let foot: Int
        }

        private let legs: [LegBinding]
        private let targets: [Target]
        private let indices: [String: Int]
        private let parents: [Int?]
        private let order: [Int]
        private let anchors: [String: Anchor]
        private var local: [Transform]
        private var world: [simd_float4x4]

        init(meshes: [ModelEntity], data: AssetRig, required: Set<String>) throws {
            let names = data.joints.map(Self.leaf)
            guard !names.isEmpty, Set(names).count == names.count,
                  data.restTranslations.count == names.count else { throw ImportFailure.invalidRestPose }
            let bind = try data.restTranslations.map { translation -> Transform in
                guard translation.count == 3, translation.allSatisfy(\.isFinite) else {
                    throw ImportFailure.invalidRestPose
                }
                var transform = Transform()
                transform.translation = [translation[0], translation[1], translation[2]]
                return transform
            }
            let indices = Dictionary(uniqueKeysWithValues: names.enumerated().map { ($1, $0) })
            let pathIndices = Dictionary(uniqueKeysWithValues: data.joints.enumerated().map { ($1, $0) })
            let parents = data.joints.map { path in
                path.lastIndex(of: "/").flatMap { pathIndices[String(path[..<$0])] }
            }
            let order = data.joints.indices.sorted {
                data.joints[$0].split(separator: "/").count < data.joints[$1].split(separator: "/").count
            }

            // RealityKit can expose different joint palettes for different meshes.
            let targets = meshes.compactMap { mesh -> Target? in
                let jointIndices = mesh.jointNames.map { indices[Self.leaf($0)] }
                let transforms = mesh.jointTransforms
                guard jointIndices.count == transforms.count,
                      jointIndices.contains(where: { $0 != nil }) else { return nil }
                return Target(mesh: mesh, jointIndices: jointIndices, bind: transforms)
            }
            let coverage = Set(targets.flatMap { target in target.jointIndices.compactMap { $0 } })
            let missing = required.filter { name in indices[name].map(coverage.contains) != true }
            guard missing.isEmpty else {
                throw ImportFailure.missingJoints(names: missing.sorted(), meshes: BossRig.meshInventory(meshes))
            }
            let world = Self.worldTransforms(bind, parents: parents, order: order)
            let points = [
                "boss_breath_origin": "boss_head",
                "boss_left_sole": "boss_left_foot",
                "boss_right_sole": "boss_right_foot",
            ]
            var anchors: [String: Anchor] = [:]
            for (name, jointName) in points {
                guard let value = data.anchors[name], value.count == 3, value.allSatisfy(\.isFinite),
                      let index = indices[jointName] else { throw ImportFailure.invalidRestPose }
                let position = SIMD4<Float>(value[0], value[1], value[2], 1)
                let point = simd_inverse(world[index]) * position
                anchors[name] = Anchor(joint: index, point: point)
            }
            legs = try ["left", "right"].map { side in
                guard let hip = indices["boss_\(side)_leg"],
                      let knee = indices["boss_\(side)_knee"],
                      let foot = indices["boss_\(side)_foot"],
                      parents[knee] == hip, parents[foot] == knee else {
                    throw ImportFailure.invalidRestPose
                }
                let thigh = bind[knee].translation
                let shin = bind[foot].translation
                guard let leg = BossVisualMotion.Leg(thigh: [thigh.y, thigh.z], shin: [shin.y, shin.z]) else {
                    throw ImportFailure.invalidRestPose
                }
                return LegBinding(leg: leg, right: side == "right", hip: hip, knee: knee, foot: foot)
            }
            self.targets = targets
            self.indices = indices
            self.parents = parents
            self.order = order
            self.anchors = anchors
            local = bind
            self.world = world
        }

        private static func leaf(_ path: String) -> String {
            path.split(separator: "/").last.map(String.init) ?? path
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

        func rotate(_ name: String, by angle: Float, axis: SIMD3<Float>) {
            guard let index = indices[name] else { return }
            local[index].rotation = simd_quatf(angle: angle, axis: axis)
        }

        func poseLegs(_ gait: BossVisualMotion.Gait) {
            let axis = SIMD3<Float>(1, 0, 0)
            for binding in legs {
                let pitch = binding.leg.pitches(offset: gait.footOffset(right: binding.right))
                local[binding.hip].rotation = simd_quatf(angle: pitch.x, axis: axis)
                local[binding.knee].rotation = simd_quatf(angle: pitch.y, axis: axis)
                local[binding.foot].rotation = simd_quatf(angle: pitch.z, axis: axis)
            }
        }

        func update() {
            world = Self.worldTransforms(local, parents: parents, order: order)
            for target in targets {
                var transforms = target.bind
                for (index, joint) in target.jointIndices.enumerated() {
                    if let joint {
                        transforms[index].rotation = local[joint].rotation * target.bind[index].rotation
                    }
                }
                target.mesh.jointTransforms = transforms
            }
        }

        func anchor(_ name: String) -> SIMD4<Float>? {
            guard let anchor = anchors[name] else { return nil }
            return world[anchor.joint] * anchor.point
        }
    }

    private struct DorsalSurface {
        let mesh: ModelEntity
        let materials: [any Material]
        let slots: [Int]
    }

    let root: Entity
    let assetLoaded: Bool
    let importStatus: String
    let height: Float
    let requiredJoints: Int
    let dorsalSlotCount: Int
    private let fallbackJoints: [String: Entity]
    private let skin: SkinPose?
    private let dorsal: [DorsalSurface]
    private var chargeBand = 0

    init() {
        var model: Entity?
        var loadedSkin: SkinPose?
        var authoredHeight: Float?
        var importedDorsal: [DorsalSurface] = []
        var failure: String?
        do {
            guard let url = Bundle.main.url(forResource: Self.assetName, withExtension: "usdz"),
                  let metadata = Bundle.main.url(forResource: Self.assetName + "-rig", withExtension: "json") else {
                throw ImportFailure.missingResources
            }
            let recipe = try JSONDecoder().decode(AssetRig.self, from: Data(contentsOf: metadata))
            guard (10...20).contains(recipe.heightMeters) else { throw ImportFailure.invalidRestPose }
            let imported = try Entity.load(contentsOf: url)
            let meshes = Self.models(in: imported)
            let required = Self.jointNames.filter { $0 != "boss-breath-origin" } +
                ["boss-left-knee", "boss-right-knee", "boss-left-foot", "boss-right-foot"]
            let candidate = try SkinPose(meshes: meshes, data: recipe, required: Set(required.map(Self.usdName)))
            importedDorsal = Self.dorsalSurfaces(in: meshes)
            guard !importedDorsal.isEmpty else {
                let materials = meshes.flatMap { $0.model?.materials ?? [] }.map { material in
                    guard let pbr = material as? PhysicallyBasedMaterial else {
                        return String(describing: type(of: material))
                    }
                    let name: String
                    if #available(iOS 18.0, *) { name = material.name ?? "unnamed" }
                    else { name = "unnamed" }
                    return "\(name):roughness=\(pbr.roughness.scale):textured=\(pbr.baseColor.texture != nil)"
                }
                throw ImportFailure.missingDorsalMaterial(materials: materials)
            }
            model = imported
            loadedSkin = candidate
            authoredHeight = recipe.heightMeters
        } catch {
            failure = String(describing: error).split(whereSeparator: \.isWhitespace).joined(separator: "_")
        }
        let boss = model ?? BossPreview.make()
        root = boss
        skin = loadedSkin
        assetLoaded = model != nil
        importStatus = failure ?? "ok"
        height = authoredHeight ?? boss.visualBounds(relativeTo: boss).extents.y
        let required = Self.jointNames.compactMap { name in
            Self.find(name, in: boss).map { (name, $0) }
        }
        fallbackJoints = Dictionary(uniqueKeysWithValues: required)
        requiredJoints = loadedSkin == nil ? required.count : Self.jointNames.count
        let surfaces = model == nil ? Self.fallbackDorsalSurfaces(in: boss) : importedDorsal
        dorsal = surfaces
        dorsalSlotCount = surfaces.reduce(0) { $0 + $1.slots.count }
    }

    private static func usdName(_ name: String) -> String {
        name.replacingOccurrences(of: "-", with: "_")
    }

    private static func find(_ name: String, in root: Entity) -> Entity? {
        root.findEntity(named: usdName(name)) ?? root.findEntity(named: name)
    }

    private static func dorsalSurfaces(in meshes: [ModelEntity]) -> [DorsalSurface] {
        meshes.compactMap { mesh in
            guard let materials = mesh.model?.materials else { return nil }
            let slots = materials.indices.filter { index in
                let material = materials[index]
                guard let pbr = material as? PhysicallyBasedMaterial else { return false }
                if #available(iOS 18.0, *),
                   material.name?.split(separator: "/").last.map(String.init) == dorsalMaterialName {
                    return true
                }
                // iOS 17 has no material name accessor. The exporter verifies
                // this signature is unique among the boss's authored materials.
                return pbr.baseColor.texture == nil && abs(pbr.roughness.scale - dorsalRoughness) < 0.005
            }
            guard !slots.isEmpty else { return nil }
            return DorsalSurface(mesh: mesh, materials: materials, slots: slots)
        }
    }

    private static func fallbackDorsalSurfaces(in root: Entity) -> [DorsalSurface] {
        (0..<8).compactMap { find("boss-dorsal-\($0)", in: root) }.flatMap { plate in
            models(in: plate).compactMap { mesh in
                guard let materials = mesh.model?.materials, !materials.isEmpty else { return nil }
                return DorsalSurface(mesh: mesh, materials: materials, slots: Array(materials.indices))
            }
        }
    }

    private static func models(in entity: Entity) -> [ModelEntity] {
        var meshes = entity.children.flatMap { models(in: $0) }
        if let mesh = entity as? ModelEntity { meshes.append(mesh) }
        return meshes
    }

    private static func meshInventory(_ meshes: [ModelEntity]) -> [String] {
        meshes.prefix(16).map { mesh in
            "\(mesh.name):\(mesh.jointNames.count)/\(mesh.jointTransforms.count):\(mesh.jointNames.prefix(2))"
        }
    }

    func apply(_ pose: BossVisualMotion.Pose, gait: BossVisualMotion.Gait, time: Float, tailAttack: Float) {
        if let skin {
            skin.poseLegs(gait)
        } else {
            rotate("boss-left-leg", pose.stride)
            rotate("boss-right-leg", -pose.stride)
        }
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
            var materials = model.materials
            for index in surface.slots {
                let original = surface.materials[index]
                if band == 0 {
                    materials[index] = original
                } else if var dorsal = original as? PhysicallyBasedMaterial {
                    dorsal.emissiveColor = .init(color: tint)
                    dorsal.emissiveIntensity = band == 2 ? 0.75 : 0.35
                    materials[index] = dorsal
                }
            }
            model.materials = materials
            surface.mesh.model = model
        }
    }
}
