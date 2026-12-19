import Foundation
import GameCore
import RealityKit
import simd
import UIKit

/// Restores saved runtime components; never edits the bundled vehicle USDZ.
/// Cosmetic condition bands are deliberately independent of collision geometry.
@MainActor
final class VehicleDamageArt {
    private enum Kind { case paint, glass, light, bumper, scuff, crack }
    private struct Part {
        let entity: Entity
        let kind: Kind
        let originalModel: ModelComponent?
        let originalTransform: Transform
        let originalEnabled: Bool
        let panel: VehicleDamage.Panel?
    }
    private var parts: [Part] = []
    private var modelPaths: [String] = []
    private let paintOverride: UIColor?
    private let isMustang: Bool
    private let localizeImportedLampEnds: Bool
    private(set) var recoloredPaintCount = 0
    var diagnosticPaths: String { modelPaths.prefix(36).joined(separator:";") }
    private struct SplitScuffs {
        let group: Entity
        let left: Entity
        let right: Entity
    }
    private var splitScuffs: [SplitScuffs] = []
    private var appliedFront: VehicleDamage.Appearance = .pristine
    private var appliedRear: VehicleDamage.Appearance = .pristine
    private var appliedLeft: VehicleDamage.Appearance = .pristine
    private var appliedRight: VehicleDamage.Appearance = .pristine
    private(set) var level: VehicleDamage.Appearance = .pristine
    var partCount: Int { parts.count }
    var hasPaint: Bool { parts.contains { $0.kind == .paint } }
    var hasGlass: Bool { parts.contains { $0.kind == .glass } }
    var hasLight: Bool { parts.contains { $0.kind == .light } }

    init(root: Entity, paintOverride: UIColor? = nil, isMustang: Bool = false, localizeImportedLampEnds: Bool = false) {
        self.paintOverride = paintOverride
        self.isMustang = isMustang
        self.localizeImportedLampEnds = localizeImportedLampEnds
        collect(root, inherited: nil, path: "", inheritedPanel: nil)
    }

    private func collect(_ entity: Entity, inherited: Kind?, path: String, inheritedPanel: VehicleDamage.Panel?) {
        let name = entity.name.lowercased()
        // Never assign imported damage to wheel assemblies or seat anchors.
        guard !name.hasPrefix("wheel_"), !name.hasPrefix("seat_") else { return }
        let currentPath = path + "/" + (name.isEmpty ? "_" : name.replacingOccurrences(of:" ",with:"_"))
        var model = entity.components[ModelComponent.self]
        if model != nil { modelPaths.append(currentPath) }
        let declared: Kind?
        if name == "damage-scuffs",
           let left = entity.children.first(where: { $0.name == "damage-scuffs-left" }),
           let right = entity.children.first(where: { $0.name == "damage-scuffs-right" }) {
            splitScuffs.append(SplitScuffs(group: entity, left: left, right: right))
            return
        }
        if name.hasPrefix("damage-scuffs") { declared = .scuff }
        else if name.hasPrefix("damage-cracks") { declared = .crack }
        else if name.hasPrefix("damage-paint") { declared = .paint }
        else if name.hasPrefix("damage-glass") { declared = .glass }
        else if name.hasPrefix("damage-lamp") { declared = .light }
        else if name.hasPrefix("damage-bumper") { declared = .bumper }
        else {
            switch VehicleDamage.importedPart(named:name) {
            case .paint: declared = .paint
            case .glass: declared = .glass
            case .light: declared = .light
            case nil: declared = nil
            }
        }
        // A bumper can own several material batches. Move its pivot once,
        // so its number plate, inserts and trim follow the same impact.
        if declared == .bumper {
            parts.append(Part(entity: entity, kind: .bumper, originalModel: model,
                              originalTransform: entity.transform, originalEnabled: entity.isEnabled, panel: nil))
            return
        }
        let resolved = declared ?? inherited
        var panel = resolved == inherited ? inheritedPanel : nil
        if isMustang {
            // Authored USD batches and their mesh children. Body_carroserie spans both ends.
            switch name {
            case "body_white_light", "light_line_av_white_light_0_001",
                 "body_phare_glass", "phare_glass_phare_glass_0_001",
                 "body_glass", "parbrise_glass_0_001": panel = .front
            case "body_red_light", "light_arr_red_light_0_001": panel = .rear
            case "door_left_carroserie", "plane_carroserie_0_002": panel = .left
            case "door_right_carroserie", "plane_carroserie_0_003": panel = .right
            default: break
            }
        } else if resolved == .glass {
            // Street-car Xforms, runtime tags and the Ferrari's two named meshes.
            switch name {
            case "glass_front", "damage-glass-front", "glass_front_mesh": panel = .front
            case "glass_rear", "damage-glass-rear", "glass_rear_mesh": panel = .rear
            case "glass_left", "damage-glass-left": panel = .left
            case "glass_right", "damage-glass-right": panel = .right
            default: break
            }
        } else if resolved == .light {
            // Whitelisted USD assets separate these ends, not individual corners.
            switch name {
            case "damage-lamp-front": panel = .front
            case "damage-lamp-rear": panel = .rear
            case "white_light" where localizeImportedLampEnds: panel = .front
            case "red_light" where localizeImportedLampEnds: panel = .rear
            default: break
            }
        }
        if let kind = resolved {
            let overlay = kind == .scuff || kind == .crack
            if kind == .paint, let paintOverride, var painted = model,
               painted.materials.count == 1 {
                // The exporter batches by material. Never recolor a mixed-material
                // component or any glass/trim/wheel/seat group.
                painted.materials = painted.materials.map { material -> any Material in
                    var pbr = (material as? PhysicallyBasedMaterial) ?? PhysicallyBasedMaterial()
                    pbr.baseColor = .init(tint: paintOverride)
                    pbr.metallic = .init(floatLiteral: 0.36)
                    pbr.roughness = .init(floatLiteral: 0.32)
                    return pbr
                }
                entity.components.set(painted)
                model = painted
                recoloredPaintCount += 1
            }
            if (overlay && declared != nil) || (!overlay && model != nil) {
                // Save the red paint as the pristine baseline for damage/restart.
                parts.append(Part(entity:entity,kind:kind,originalModel:model,
                                  originalTransform:entity.transform,originalEnabled:entity.isEnabled,panel:panel))
            }
            if overlay { return }
        }
        for child in entity.children { collect(child,inherited:resolved,path:currentPath,inheritedPanel:panel) }
    }

    func apply(condition: Int, panels: VehicleDamage.Panels? = nil) {
        let target = VehicleDamage.appearance(condition: condition)
        // Cache the rendered bands. A reset without panels and the first intact draw look identical.
        let front = panels.map { VehicleDamage.appearance(condition: $0.condition(for: .front)) } ?? target
        let rear = panels.map { VehicleDamage.appearance(condition: $0.condition(for: .rear)) } ?? target
        // A pane can go from clear to fogged while its side scuffs stay visible.
        let left = panels.map { VehicleDamage.appearance(condition: $0.condition(for: .left)) } ?? target
        let right = panels.map { VehicleDamage.appearance(condition: $0.condition(for: .right)) } ?? target
        guard target != level || front != appliedFront || rear != appliedRear ||
              left != appliedLeft || right != appliedRight else {
            return
        }
        level = target
        appliedFront = front
        appliedRear = rear
        appliedLeft = left
        appliedRight = right
        let sides = VehicleDamage.sideScuffs(condition: condition, panels: panels)
        for scuffs in splitScuffs {
            scuffs.left.isEnabled = sides.left
            scuffs.right.isEnabled = sides.right
            scuffs.group.isEnabled = sides.left || sides.right
        }
        for part in parts {
            if part.kind == .bumper { part.entity.transform = part.originalTransform }
            part.entity.isEnabled = part.originalEnabled
            if let model = part.originalModel { part.entity.components.set(model) }
            let rank: Int
            if part.kind == .bumper {
                let sign = part.originalTransform.translation.z
                let name = part.entity.name.lowercased()
                let isFront = name.hasSuffix("-front") || (!name.hasSuffix("-rear") && sign < 0)
                rank = (isFront ? front : rear).rawValue
            } else if part.kind == .crack {
                // Crack overlays are authored on the front windshield.
                rank = front.rawValue
            } else if let panel = part.panel, let panels {
                rank = VehicleDamage.appearance(condition: panels.condition(for: panel)).rawValue
            } else {
                rank = target.rawValue
            }
            guard rank > 0 else { continue }
            switch part.kind {
            case .scuff:
                part.entity.isEnabled = true
            case .crack:
                part.entity.isEnabled = rank >= 2
            case .paint:
                guard var model = part.originalModel else { continue }
                // Preserve original paint hue and textures. Only increase roughness.
                model.materials = model.materials.map { material -> any Material in
                    if var pbr = material as? PhysicallyBasedMaterial {
                        pbr.roughness = .init(floatLiteral: [0.32,0.52,0.70,0.86][rank])
                        return pbr
                    }
                    return material
                }
                part.entity.components.set(model)
            case .glass:
                guard rank >= 2, var model = part.originalModel else { continue }
                let fog = CityArt.color(rank == 2 ? 0x78878E : 0x505D65)
                model.materials = model.materials.map { material -> any Material in
                    if var pbr = material as? PhysicallyBasedMaterial {
                        pbr.roughness = .init(floatLiteral: rank == 2 ? 0.68 : 0.91)
                        return pbr
                    }
                    return SimpleMaterial(color: fog, roughness: 0.86, isMetallic: false)
                }
                part.entity.components.set(model)
            case .light:
                guard rank >= 2, var model = part.originalModel else { continue }
                // A damaged lamp loses its emissive material, without removing body geometry.
                let tint = CityArt.color(rank == 2 ? 0x666E70 : 0x30373C)
                model.materials = model.materials.map { _ in
                    SimpleMaterial(color: tint, roughness: 0.84, isMetallic: false) as any Material
                }
                part.entity.components.set(model)
            case .bumper:
                guard rank >= 2 else { continue }
                let sign: Float = part.originalTransform.translation.z < 0 ? -1 : 1
                part.entity.position.z -= sign * (rank == 2 ? 0.035 : 0.09)
                part.entity.position.y -= rank == 2 ? 0.025 : 0.07
                part.entity.orientation = simd_quatf(angle: sign * (rank == 2 ? 0.035 : 0.10), axis: [1,0,0]) * part.originalTransform.rotation
            }
        }
    }

    static func tag<T: Entity>(_ entity: T, _ name: String) -> T {
        entity.name = "damage-" + name
        return entity
    }

    // Small authored marks on known planar side surfaces, not guessed on imported meshes.
    static func addScuffs(to car: Entity, x: Float, y: Float) {
        let group = Entity(); group.name = "damage-scuffs"
        for side: Float in [-1,1] {
            let sideGroup = Entity()
            sideGroup.name = side < 0 ? "damage-scuffs-left" : "damage-scuffs-right"
            sideGroup.isEnabled = false
            for i in 0..<5 {
                let start = SIMD3<Float>(side * (x + 0.003), y + Float(i) * 0.024, -0.53 + Float(i % 3) * 0.08)
                let end = start + SIMD3<Float>(0, Float(i % 2) * 0.018 - 0.009, 0.19 + Float(i) * 0.035)
                addMark(to: sideGroup, from: start, to: end, color: i % 2 == 0 ? 0xC1B8AA : 0x525B5B, width: 0.009)
            }
            group.addChild(sideGroup)
        }
        group.isEnabled = false
        car.addChild(group)
    }

    static func addCracks(to car: Entity, lowerLeft: SIMD3<Float>, lowerRight: SIMD3<Float>,
                          upperLeft: SIMD3<Float>, upperRight: SIMD3<Float>) {
        let group = Entity(); group.name = "damage-cracks"
        func point(_ u: Float, _ v: Float) -> SIMD3<Float> {
            let lower = lowerLeft + (lowerRight - lowerLeft) * u
            let upper = upperLeft + (upperRight - upperLeft) * u
            return lower + (upper - lower) * v + SIMD3<Float>(0, 0, -0.006)
        }
        let center = point(0.66,0.42)
        let ends: [SIMD2<Float>] = [[0.22,0.18],[0.31,0.74],[0.61,0.94],[0.94,0.68],[0.91,0.12]]
        for end in ends {
            let mid = point((end.x + 0.66) * 0.5 + 0.025, (end.y + 0.42) * 0.5)
            addMark(to: group, from: center, to: mid, color: 0xCBD5D6, width: 0.006)
            addMark(to: group, from: mid, to: point(end.x,end.y), color: 0xCBD5D6, width: 0.004)
        }
        group.isEnabled = false
        car.addChild(group)
    }

    private static func addMark(to group: Entity, from: SIMD3<Float>, to: SIMD3<Float>, color: UInt32, width: Float) {
        let delta = to - from
        let size = simd_length(delta)
        guard size > 0.001 else { return }
        let mark = CityArt.box([width,size,0.003], at:(from+to)/2, color:color)
        mark.orientation = simd_quatf(from: [0,1,0], to: delta/size)
        group.addChild(mark)
    }
}
