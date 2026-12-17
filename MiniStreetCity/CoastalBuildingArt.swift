import Foundation
import GameCore
import RealityKit
import simd

@MainActor
enum CoastalBuildingArt {
    private static let library: Entity? = {
        guard let url = Bundle.main.url(forResource: "coastal-buildings", withExtension: "usdz") else { return nil }
        return try? Entity.load(contentsOf: url)
    }()

    private struct Prototype {
        let sections: [Entity]
        let distant: Entity
    }

    private enum PrototypeLookup {
        case loaded(Prototype)
        case missing
    }

    // The bundled library is immutable. Resolve its named source nodes once
    // per design; every lot still receives its own clones and placement.
    private static var prototypes: [String: PrototypeLookup] = [:]

    private static func resolvePrototype(_ key: String) -> Prototype? {
        if let cached = prototypes[key] {
            if case .loaded(let prototype) = cached { return prototype }
            return nil
        }
        guard let prototype = library?.findEntity(named: key),
              let distant = prototype.findEntity(named: key + "Far") else {
            prototypes[key] = .missing
            return nil
        }
        let sections = (0..<3).compactMap { prototype.findEntity(named: key + "Section" + String($0)) }
        guard sections.count == 3 else {
            prototypes[key] = .missing
            return nil
        }
        let result = Prototype(sections: sections, distant: distant)
        prototypes[key] = .loaded(result)
        return result
    }

    static func install(lot: BuildingLot, roads: [Float], near: Entity, far: Entity) -> Bool {
        guard let design = CoastalBuilding(lot: lot),
              let prototype = resolvePrototype(design.assetKey) else { return false }

        let placement = design.placement(on: lot, roadCenters: roads)
        func placedCopy(_ source: Entity, name: String) -> Entity {
            let placed = Entity()
            placed.name = name
            placed.position = [lot.position.x, 0, lot.position.y]
            placed.orientation = simd_quatf(angle: placement.yaw, axis: [0, 1, 0])
            placed.scale = placement.scale
            placed.addChild(source.clone(recursive: true))
            return placed
        }
        for (level, source) in prototype.sections.enumerated() {
            near.addChild(placedCopy(source, name: "coastal-section-" + String(level)))
        }
        far.addChild(placedCopy(prototype.distant, name: "coastal-distant"))
        return true
    }

    /// Lift this exact, already-fitted section out of the intact building and give it its own fall pivot.
    static func collapseSection(building: Entity, level: Int) -> Entity? {
        guard let source = building.findEntity(named: "coastal-section-" + String(level)) else { return nil }
        let moving = Entity()
        let geometry = source.clone(recursive: true)
        moving.addChild(geometry)
        // Measure the detached copy so a disabled near level cannot hide its bounds.
        let pivot = geometry.visualBounds(relativeTo: moving).center
        geometry.position -= pivot
        moving.position = pivot
        return moving
    }
}
