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

    static func install(lot: BuildingLot, roads: [Float], near: Entity, far: Entity) -> Bool {
        guard let design = CoastalBuilding(lot: lot),
              let prototype = library?.findEntity(named: design.assetKey),
              let distant = prototype.findEntity(named: design.assetKey + "Far") else { return false }
        let sections = (0..<3).compactMap { prototype.findEntity(named: design.assetKey + "Section" + String($0)) }
        guard sections.count == 3 else { return false }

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
        for (level, source) in sections.enumerated() {
            near.addChild(placedCopy(source, name: "coastal-section-" + String(level)))
        }
        far.addChild(placedCopy(distant, name: "coastal-distant"))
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
