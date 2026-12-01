import Foundation
import GameCore
import RealityKit
import simd

/// Lightweight visual debris, never an additional collision body.
@MainActor final class BuildingDestructionArt {
    private struct Collapse { let entity: Entity; let rest: SIMD3<Float>; let height: Float; var age: Float }
    private struct Particle { let entity: ModelEntity; let origin: SIMD3<Float>; let velocity: SIMD3<Float>; let dust: Bool; var age: Float; let life: Float }
    private var overlays: [Int:Entity] = [:]
    private var bands: [Int:Int] = [:]
    private var collapses: [Int:Collapse] = [:]
    private var rubble: [Int:Entity] = [:]
    private var particles: [Particle] = []
    private var serial: Int = 0
    var damagedCount: Int { bands.values.filter { $0 == 1 || $0 == 2 }.count }
    var rubbleCount: Int { rubble.count }
    func hasFinishedCollapse(index: Int) -> Bool {
        bands[index] == 3 && collapses[index] == nil && rubble[index]?.isEnabled == true
    }

    func update(index: Int, lot: BuildingLot, health: Int, maximum: Int, hit: Bool,
                building: Entity, root: Entity) {
        let band = DestructionVisualPolicy.damageBand(health:health,maximum:maximum)
        let previous = bands[index] ?? 0
        if band != previous {
            overlays.removeValue(forKey:index)?.removeFromParent()
            bands[index]=band
            if band == 1 || band == 2 {
                // Landmarks use their own geometry; mark only matching standard facades.
                if building.findEntity(named:"city-near-\(index)") != nil {
                    let marks = cracks(lot:lot,level:band)
                    building.addChild(marks); overlays[index]=marks
                }
            } else if band == 3 {
                collapses[index]=Collapse(entity:building,rest:building.position,height:lot.height,age:0)
                let pile=makeRubble(lot:lot)
                root.addChild(pile); rubble[index]=pile
            }
        }
        if hit { burst(lot:lot,collapsed:band==3,root:root) }
        if band < 3 { building.isEnabled=true }
        else if collapses[index] == nil { building.isEnabled=false }
    }

    func step(delta:Float) {
        guard delta.isFinite,delta>0 else { return }
        for key in Array(collapses.keys) {
            guard var c=collapses[key] else { continue }
            c.age += delta
            let f=DestructionVisualPolicy.collapseFraction(age:c.age)
            c.entity.position=c.rest+[0,-(c.height+2)*f,0]
            if f>=1 {
                c.entity.isEnabled=false; c.entity.position=c.rest
                collapses.removeValue(forKey:key)
            } else { collapses[key]=c }
        }
        for i in particles.indices {
            particles[i].age += delta
            let p=particles[i]
            if p.dust {
                p.entity.position=p.origin+p.velocity*p.age
                p.entity.scale=SIMD3<Float>(repeating:0.65+p.age*1.5)
            } else {
                p.entity.position=DestructionVisualPolicy.debrisPosition(origin:p.origin,velocity:p.velocity,age:p.age)
                p.entity.orientation=simd_quatf(angle:p.age*3.8,axis:simd_normalize(SIMD3<Float>(1,0.5,0.7)))
            }
        }
        particles.removeAll { p in
            guard p.age>=p.life else { return false }
            p.entity.removeFromParent(); return true
        }
    }

    func reset() {
        for c in collapses.values { c.entity.position=c.rest; c.entity.isEnabled=true }
        overlays.values.forEach { $0.removeFromParent() }
        rubble.values.forEach { $0.removeFromParent() }
        particles.forEach { $0.entity.removeFromParent() }
        overlays.removeAll(); rubble.removeAll(); particles.removeAll(); collapses.removeAll(); bands.removeAll(); serial=0
    }

    private func cracks(lot:BuildingLot,level:Int)->Entity {
        let group=Entity()
        group.name="facade-damage"
        for side:Float in [-1,1] {
            for line in 0..<(level==1 ? 1:2) {
                let x=lot.position.x+Float(line)*lot.size.x*0.23-lot.size.x*0.12
                let z=lot.position.y+side*(lot.size.y/2+0.055)
                var last=SIMD3<Float>(x,lot.height*0.80,z)
                for segment in 0..<5 {
                    let next=last+[Float(segment%2==0 ? 1:-1)*0.25,-lot.height*0.105,0]
                    let d=next-last
                    let mark=CityArt.box([0.065,simd_length(d),0.018],at:(last+next)/2,color:0x504943)
                    mark.orientation=simd_quatf(from:[0,1,0],to:simd_normalize(d))
                    group.addChild(mark); last=next
                }
            }
        }
        return group
    }

    private func makeRubble(lot:BuildingLot)->Entity {
        let group=Entity()
        group.name="building-rubble"
        // Keep visual rubble inside the former footprint; the mission removes its solid collision.
        for i in 0..<3 {
            let f=Float(i-1)
            let block=CityArt.roundedBox([lot.size.x*0.24,0.45+Float(i%2)*0.3,lot.size.y*0.31],
                at:[lot.position.x+f*lot.size.x*0.27,0.28,lot.position.y+f*lot.size.y*0.12],
                color:i%2==0 ? 0x948B7C:0x787771,radius:0.11)
            block.orientation=simd_quatf(angle:f*0.19,axis:[0,1,0]); group.addChild(block)
        }
        return group
    }

    private func burst(lot:BuildingLot,collapsed:Bool,root:Entity) {
        let available=max(0,DestructionVisualPolicy.particleLimit-particles.count)
        let count=min(available,collapsed ? 15:5)
        for i in 0..<count {
            serial=(serial+1)%10000
            let a=Float(serial)*2.39996
            let direction=SIMD3<Float>(cos(a),0,sin(a))
            let dust=i%3==0
            let origin=SIMD3<Float>(lot.position.x,collapsed ? 1.4+Float(i%4)*0.6:lot.height*0.64,lot.position.y)
                + direction*min(lot.size.x,lot.size.y)*0.32
            let e:ModelEntity
            if dust { e=CityArt.sphere(radius:collapsed ? 0.72:0.37,color:0xB6AA98) }
            else { e=CityArt.roundedBox([0.38,0.28,0.48],at:.zero,color:i%2==0 ? 0x9B8E7F:0x777873,radius:0.035) }
            e.position=origin;root.addChild(e)
            let velocity=direction*(dust ? 0.85:2.5+Float(i%4)*0.5)+[0,dust ? 0.95:1.5,0]
            particles.append(Particle(entity:e,origin:origin,velocity:velocity,dust:dust,age:0,life:dust ? 1.5:2.1))
        }
    }
}
