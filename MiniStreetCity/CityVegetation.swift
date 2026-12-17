import Foundation
import GameCore
import RealityKit
import simd

@MainActor
final class CityVegetation {
    private struct TreeModel {
        let near: Entity
        let far: Entity?
    }
    private struct Bed {
        let site: CityPlanting
        let near: Entity
        let far: Entity?
    }

    private var trees: [CityPlanting.Tree: TreeModel] = [:]
    private var shrubs: [Entity] = []
    private var beds: [Bed] = []
    private(set) var importedAllPlants = false

    init() {
        let library = Bundle.main.url(forResource: "city-vegetation", withExtension: "usdz")
            .flatMap { try? Entity.load(contentsOf: $0) }
        for kind in CityPlanting.Tree.allCases {
            let group = library?.findEntity(named: kind.rawValue)
            let near = kind == .palm ? CityArt.imported("street-tree", height: 1) : group?.findEntity(named: kind.rawValue + "Near")
            let far = group?.findEntity(named: kind.rawValue + "Far")
            if let near {
                trees[kind] = TreeModel(near: near, far: far)
            } else if let far {
                // Keep the correct species visible if only the low-detail mesh imports.
                trees[kind] = TreeModel(near: far, far: nil)
            }
        }
        shrubs = ["ShrubA", "ShrubB"].compactMap { library?.findEntity(named: $0) }
        importedAllPlants = trees.count == CityPlanting.Tree.allCases.count &&
            trees.values.allSatisfy { $0.far != nil } && shrubs.count == 2
    }

    func add(_ site: CityPlanting, to planting: Entity) {
        guard let tree = trees[site.tree] ?? trees[.palm] else { return }
        let bed = Entity()
        bed.position = [site.position.x, 0.008, site.position.y]
        let rotation = simd_quatf(angle: site.yaw, axis: [0, 1, 0])
        func scaledTree(_ source: Entity) -> Entity {
            let copy = source.clone(recursive: true)
            copy.scale *= SIMD3<Float>(repeating: site.height)
            copy.orientation = rotation * copy.orientation
            return copy
        }
        let near = Entity()
        near.addChild(scaledTree(tree.near))
        if let template = site.alternateShrub ? shrubs.last : shrubs.first {
            let shrub = template.clone(recursive: true)
            shrub.position = [site.shrubOffset.x, 0, site.shrubOffset.y]
            shrub.orientation = simd_quatf(angle: -site.yaw, axis: [0, 1, 0])
            shrub.scale = SIMD3<Float>(repeating: site.shrubDiameter)
            near.addChild(shrub)
        }
        bed.addChild(near)
        let far = tree.far.map(scaledTree)
        if let far {
            bed.addChild(far)
            near.isEnabled = false
        }
        planting.addChild(bed)
        beds.append(Bed(site: site, near: near, far: far))
    }

    func update(viewpoint: SIMD3<Float>, resetDetail: Bool) {
        for bed in beds {
            guard let far = bed.far else { continue }
            // Beds with both levels start at far detail when the city is built.
            let wasNear = !resetDetail && bed.near.isEnabled
            let useNear = bed.site.useNearDetail(viewpoint: viewpoint, wasNear: wasNear)
            if useNear != bed.near.isEnabled {
                bed.near.isEnabled = useNear
                far.isEnabled = !useNear
            }
        }
    }

    #if DEBUG && targetEnvironment(simulator)
    var allBedsRendered: Bool {
        importedAllPlants && !beds.isEmpty && beds.allSatisfy { bed in
            guard let far = bed.far else { return false }
            return bed.near.isEnabled != far.isEnabled
        }
    }
    var nearCount: Int { beds.filter { $0.near.isEnabled }.count }
    #endif
}
