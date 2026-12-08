import Foundation
import GameCore
import RealityKit
import simd

/// Cosmetic consequences of authoritative building HP. Nothing here deals damage.
@MainActor
final class BuildingDestructionArt {
    private struct Section {
        let entity: Entity
        let pivot: SIMD3<Float>
        let facing: simd_quatf
    }
    private struct Collapse {
        let sections: [Section]
        let normal: SIMD3<Float>
        let surface: DestructionVisualPolicy.StrikeSurface
        var age: Float = 0
    }
    private struct Particle {
        let entity: Entity
        let origin: SIMD3<Float>
        let velocity: SIMD3<Float>
        let dust: Bool
        let size: Float
        let life: Float
        var age: Float = 0
    }

    private var marks: [Int: [Entity]] = [:]
    private var bands: [Int: Int] = [:]
    private var collapses: [Int: Collapse] = [:]
    private struct Ruin {
        let entity: Entity
        let lot: BuildingLot
        let details: [Entity]
        func updateDetail(viewpoint: SIMD3<Float>) {
            let near = CityVisualPolicy.useNearDetail(for: lot, viewpoint: viewpoint, wasNear: details.first?.isEnabled == true)
            for detail in details where detail.isEnabled != near { detail.isEnabled = near }
        }
    }

    private var rubble: [Int: Ruin] = [:]
    private var lastViewpoint: SIMD3<Float>?
    func updateDetail(viewpoint: SIMD3<Float>) {
        lastViewpoint = viewpoint
        for ruin in rubble.values { ruin.updateDetail(viewpoint: viewpoint) }
    }
    private var particles: [Particle] = []
    private struct Preparation {
        let index: Int
        let lot: BuildingLot
        let building: Entity
        var sections: [Entity] = []
    }
    private var prepared: Preparation?
    private var serial = 0
    private lazy var ruinTemplate: Entity? = {
        guard let url = Bundle.main.url(forResource: "collapse-rubble", withExtension: "usdz") else { return nil }
        return try? Entity.load(contentsOf: url)
    }()
    private lazy var fragment: Entity? = ruinTemplate?.findEntity(named: "Loose_fragment")

    var damagedCount: Int { bands.values.filter { $0 == 1 || $0 == 2 }.count }
    var rubbleCount: Int { rubble.count }
    func hasFinishedCollapse(index: Int) -> Bool {
        guard bands[index] == 3, collapses[index] == nil, let pile = rubble[index]?.entity else { return false }
        return pile.isEnabled && pile.findEntity(named: "Foundation") != nil
            && pile.findEntity(named: "Loose_fragment") != nil
    }

    func update(index: Int, lot: BuildingLot, health: Int, maximum: Int, strike: BossMission.Attack?,
                surface: DestructionVisualPolicy.StrikeSurface, building: Entity, root: Entity) {
        let band = DestructionVisualPolicy.damageBand(health: health, maximum: maximum)
        let previous = bands[index] ?? 0
        if let strike, band < 3 {
            // The first hit leaves a wound. Replace the oldest at the next damage band.
            var wounds = marks[index] ?? []
            if wounds.isEmpty || previous < band || strike == .fire && !wounds.contains(where: { $0.name == "scorch" }) {
                let fire = strike == .fire
                if let mark = BossEffectArt.card(fire ? .scorch : .fracture) {
                    let size = surface.markSize(severe: band == 2) * (band == 0 ? 0.62 : 1)
                    mark.name = fire ? "scorch" : "fracture"
                    mark.scale = [size, size, 1]
                    mark.orientation = simd_quatf(from: [0,0,1], to: surface.normal)
                    mark.position = surface.markCenter(size: size) + surface.normal * Float(band) * 0.012
                    if wounds.count >= 2 { wounds.removeFirst().removeFromParent() }
                    root.addChild(mark)
                    wounds.append(mark)
                    marks[index] = wounds
                }
            }
        }
        if band != previous {
            bands[index] = band
            if band == 2 {
                // Prepare one target at a time, before the killing blow.
                prepared = Preparation(index: index, lot: lot, building: building)
            } else if band == 3 {
                var parts = prepared?.index == index ? prepared?.sections ?? [] : []
                if prepared?.index == index { prepared = nil }
                while parts.count < 3 {
                    parts.append(CityArt.collapseSection(lot: lot, building: building, level: parts.count))
                }
                let sections = parts.map { part in
                    root.addChild(part)
                    return Section(entity: part, pivot: part.position, facing: part.orientation)
                }
                collapses[index] = Collapse(sections: sections, normal: surface.normal, surface: surface)
                building.isEnabled = false
                marks.removeValue(forKey: index)?.forEach { $0.removeFromParent() }
                if let pile = ruinTemplate?.clone(recursive: true) {
                    pile.position = [lot.position.x, 0, lot.position.y]
                    pile.orientation = simd_quatf(angle: index.isMultiple(of: 2) ? 0 : .pi, axis: [0,1,0])
                    pile.scale = [lot.size.x / 16, 1, lot.size.y / 16]
                    pile.isEnabled = false
                    root.addChild(pile)
                    let details = ["Masonry", "Facing", "Rebar", "Loose_fragment"].compactMap { pile.findEntity(named: $0) }
                    let ruin = Ruin(entity: pile, lot: lot, details: details)
                    if let lastViewpoint { ruin.updateDetail(viewpoint: lastViewpoint) }
                    rubble[index] = ruin
                }
            }
        }
        if strike != nil { burst(surface: surface, atBase: false, collapsing: band == 3, root: root) }
    }

    func step(delta: Float, camera: SIMD3<Float>, root: Entity) {
        guard delta.isFinite, delta > 0 else { return }
        if var next = prepared, next.sections.count < 3 {
            next.sections.append(CityArt.collapseSection(lot: next.lot, building: next.building, level: next.sections.count))
            prepared = next
        }
        for index in Array(collapses.keys) {
            guard var collapse = collapses[index] else { continue }
            let oldAge = collapse.age
            collapse.age += delta
            let axis = SIMD3<Float>(-collapse.normal.z, 0, collapse.normal.x)
            for (level, section) in collapse.sections.enumerated() {
                let f = DestructionVisualPolicy.sectionFall(age: collapse.age, level: level)
                // Lower storeys buckle first; upper sections keep their windows and roof as they drop.
                let roll = sin(.pi * f) * (0.055 + Float(level) * 0.027)
                section.entity.orientation = simd_quatf(angle: roll, axis: axis) * section.facing
                var p = section.pivot - collapse.normal * (0.28 * f)
                p.y = section.pivot.y * (1 - f) + (0.18 + Float(level) * 0.18) * f
                section.entity.position = p
                section.entity.scale = [1 - 0.12 * f, 1 - 0.92 * f, 1 - 0.12 * f]
            }
            let impactTime = DestructionVisualPolicy.collapseDuration * 0.68
            if oldAge < impactTime && collapse.age >= impactTime {
                rubble[index]?.entity.isEnabled = true
                burst(surface: collapse.surface, atBase: true, collapsing: true, root: root)
            }
            if collapse.age >= DestructionVisualPolicy.collapseDuration {
                collapse.sections.forEach { $0.entity.removeFromParent() }
                collapses.removeValue(forKey: index)
            } else {
                collapses[index] = collapse
            }
        }
        for i in particles.indices {
            particles[i].age += delta
            let p = particles[i]
            if p.dust {
                p.entity.position = p.origin + p.velocity * p.age
                p.entity.look(at: camera, from: p.entity.position, relativeTo: root)
                let t = min(1, p.age / p.life)
                p.entity.scale = SIMD3(repeating: p.size * (0.55 + 1.8 * t) * min(1, (1 - t) * 4))
            } else {
                // Stop tumbling and sliding when the chip reaches the pavement.
                let landing = (p.velocity.y + sqrt(p.velocity.y * p.velocity.y + 19.6 * max(0, p.origin.y - 0.13))) / 9.8
                let t = min(p.age, landing)
                p.entity.position = DestructionVisualPolicy.debrisPosition(origin: p.origin, velocity: p.velocity, age: t)
                p.entity.orientation = simd_quatf(angle: t * (3.2 + p.size), axis: simd_normalize(SIMD3(1,0.5,0.7)))
            }
        }
        particles.removeAll { p in
            guard p.age >= p.life else { return false }
            p.entity.removeFromParent()
            return true
        }
    }

    private func burst(surface: DestructionVisualPolicy.StrikeSurface, atBase: Bool, collapsing: Bool, root: Entity) {
        let count = min(DestructionVisualPolicy.particleLimit - particles.count, collapsing ? 12 : 5)
        let tangent = SIMD3<Float>(surface.normal.z, 0, -surface.normal.x)
        for i in 0..<count {
            serial = (serial + 1) % 10000
            let side = sin(Float(serial) * 2.39996)
            let dust = i.isMultiple(of: 3) || atBase
            let source: Entity? = dust ? BossEffectArt.card(.dust) : fragment?.clone(recursive: true)
            guard let entity = source else { continue }
            var origin = surface.point + tangent * (side * (atBase ? 2.8 : 0.46)) + surface.normal * 0.25
            if atBase { origin.y = 0.4 }
            let velocity = surface.normal * (dust ? 1.3 : 2.1) + tangent * side * 1.7
                + SIMD3<Float>(0, dust ? 0.95 : 1.5 + abs(side), 0)
            let size: Float = dust ? (collapsing ? 2.4 : 1.35) : 0.48 + abs(side) * 0.7
            entity.position = origin
            entity.scale = SIMD3(repeating: size)
            root.addChild(entity)
            particles.append(Particle(entity: entity, origin: origin, velocity: velocity, dust: dust,
                                      size: size, life: dust ? 1.45 : 2.1))
        }
    }

    func reset() {
        for c in collapses.values { c.sections.forEach { $0.entity.removeFromParent() } }
        marks.values.forEach { $0.forEach { $0.removeFromParent() } }
        rubble.values.forEach { $0.entity.removeFromParent() }
        particles.forEach { $0.entity.removeFromParent() }
        prepared = nil
        lastViewpoint = nil
        marks.removeAll(); rubble.removeAll(); particles.removeAll(); collapses.removeAll(); bands.removeAll()
        serial = 0
    }
}
