import Foundation
import RealityKit
import simd

@MainActor enum CityExtras {
    static func jeep() -> Entity {
        let e = Entity()
        e.addChild(CityArt.roundedBox([2.55,1.0,3.7], at:[0,1.03,0],color:0x394D3C,radius:0.12))
        e.addChild(CityArt.roundedBox([2.0,0.75,2.0], at:[0,1.82,0.15],color:0x506D7F,radius:0.12))
        e.addChild(CityArt.box([2.1,0.13,2.05], at:[0,2.22,0.15],color:0x394D3C))
        for x: Float in [-1.12,1.12] { for z: Float in [-1.15,1.15] {
            let w = CityArt.sphere(radius:0.76,color:0x1C1D20); w.position = [x,0.77,z]; w.scale.x = 0.56; e.addChild(w)
            let hub = CityArt.sphere(radius:0.32,color:0x92999D); hub.position=[x * 1.30,0.77,z]; hub.scale.x=0.25; e.addChild(hub)
        }}
        return e
    }
    static func tank() -> Entity {
        let e = Entity()
        for x: Float in [-1,1] {
            e.addChild(CityArt.roundedBox([0.65,0.75,3.5],at:[x,0.48,0],color:0x282E29,radius:0.18))
            for i in 0..<5 { let w = CityArt.sphere(radius:0.29,color:0x65705C); w.scale.x=0.30; w.position=[x*1.30,0.48,Float(i)*0.62-1.24];e.addChild(w) }
        }
        e.addChild(CityArt.roundedBox([2.25,0.68,3.2],at:[0,0.92,0],color:0x65734D,radius:0.12))
        e.addChild(CityArt.roundedBox([1.48,0.6,1.43],at:[0,1.52,0.13],color:0x53603F,radius:0.13))
        e.addChild(CityArt.roundedBox([0.20,0.22,2.1],at:[0,1.6,-1.16],color:0x424C34,radius:0.08))
        return e
    }
    static func helicopter() -> Entity {
        let e = Entity()
        e.addChild(CityArt.roundedBox([1.62,1.45,3.0],at:[0,1.12,0],color:0xB4BBC2,radius:0.32))
        e.addChild(CityArt.roundedBox([1.49,0.94,1.0],at:[0,1.25,-1.15],color:0x395971,radius:0.29))
        e.addChild(CityArt.roundedBox([0.36,0.40,2.7],at:[0,1.33,2.0],color:0xB4BBC2,radius:0.1))
        e.addChild(CityArt.box([0.18,0.95,0.55],at:[0,1.72,3.12],color:0x657782))
        for x: Float in [-0.79,0.79] { e.addChild(CityArt.roundedBox([0.12,0.13,2.9],at:[x,0.16,0],color:0x292D31,radius:0.05)) }
        let rotor = Entity(); rotor.name="rotor"; rotor.position=[0,2.05,0]
        rotor.addChild(CityArt.box([5.8,0.055,0.18],at:.zero,color:0x252B30))
        rotor.addChild(CityArt.box([0.18,0.055,5.8],at:.zero,color:0x252B30))
        e.addChild(rotor); return e
    }
    static func rex() -> Entity {
        let e = Entity()
        func oval(_ parent: Entity,_ p: SIMD3<Float>,_ size: SIMD3<Float>,_ tint: UInt32) {
            let n = CityArt.sphere(radius:1,color:tint); n.position=p; n.scale=size; parent.addChild(n)
        }
        let green: UInt32 = 0x64734B, belly: UInt32 = 0x9C9467
        oval(e,[0,3.25,0],[1.05,1.2,1.75],green)
        oval(e,[0,3.75,-1.15],[0.67,1.05,0.84],green)
        oval(e,[0,4.45,-2.05],[0.77,0.71,1.1],green)
        oval(e,[0,4.19,-2.67],[0.67,0.27,0.73],belly)
        for side: Float in [-1,1] {
            oval(e,[side*0.64,4.63,-2.24],[0.13,0.15,0.14],0xC7AA53)
            oval(e,[side*0.73,4.63,-2.24],[0.04,0.08,0.07],0x202319)
            let leg = Entity(); leg.name = side < 0 ? "left" : "right";leg.position=[side*0.72,2.8,0.3]
            oval(leg,[0,-0.57,0],[0.48,0.90,0.58],green)
            oval(leg,[0,-1.70,0.18],[0.26,0.92,0.31],green)
            oval(leg,[0,-2.51,-0.29],[0.41,0.22,0.66],belly)
            e.addChild(leg)
            oval(e,[side*0.72,3.48,-1.29],[0.13,0.41,0.19],green)
        }
        let tail = Entity();tail.name="tail";tail.position=[0,3.15,1.2]
        for i in 0..<7 { let t=Float(i); let radius=max(0.11,0.65-t*0.085); oval(tail,[0,-t*0.13,t*0.64],[radius,radius,0.74],green) }
        e.addChild(tail);return e
    }
    static func animateRex(_ e: Entity,time: Float) {
        let route:[SIMD2<Float>] = [[-84,-84],[84,-84],[84,84],[-84,84],[-84,0],[0,0],[0,84],[42,84],[42,-84],[-84,-84]]
        var distance = time * 4
        let lengths = route.indices.dropLast().map{simd_length(route[$0+1]-route[$0])}
        distance = distance.truncatingRemainder(dividingBy:lengths.reduce(0,+))
        for i in lengths.indices {
            if distance <= lengths[i] {
                let direction=(route[i+1]-route[i])/lengths[i], p=route[i]+direction*distance
                e.position=[p.x,abs(sin(time*3))*0.09,p.y]
                e.orientation=simd_quatf(angle:-atan2(direction.x,-direction.y),axis:[0,1,0]);break
            }
            distance -= lengths[i]
        }
        e.findEntity(named:"left")?.orientation=simd_quatf(angle:sin(time*3)*0.27,axis:[1,0,0])
        e.findEntity(named:"right")?.orientation=simd_quatf(angle:-sin(time*3)*0.27,axis:[1,0,0])
        e.findEntity(named:"tail")?.orientation=simd_quatf(angle:sin(time*2)*0.18,axis:[0,1,0])
    }
}
