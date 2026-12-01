import RealityKit
import simd

/// Original temporary gameplay proxy; not the final cinematic model.
@MainActor enum BossPreview {
    static func make() -> Entity {
        let root = Entity()
        let hide: UInt32 = 0x364449
        let belly: UInt32 = 0x66716B
        func oval(_ parent: Entity, _ p: SIMD3<Float>, _ scale: SIMD3<Float>, _ tint: UInt32) {
            let part = CityArt.sphere(radius: 1, color: tint)
            part.position = p; part.scale = scale; parent.addChild(part)
        }
        oval(root, [0,7.1,0], [2.6,4.2,2.3], hide)
        oval(root, [0,7.3,-1.35], [2.0,3.2,1.1], belly)
        oval(root, [0,10.4,-0.9], [1.55,2.0,1.55], hide)
        oval(root, [0,12.5,-1.8], [1.4,1.25,1.8], hide)
        oval(root, [0,11.9,-2.8], [1.2,0.55,1.2], belly)
        for side: Float in [-1,1] {
            oval(root,[side*1.1,12.7,-2.65],[0.18,0.17,0.19],0xF2B65A)
            let leg = Entity()
            leg.name = side < 0 ? "boss-left-leg" : "boss-right-leg"
            leg.position = [side*1.6,5.0,0.2]
            oval(leg,[0,-1.5,0],[1.15,2.0,1.15],hide)
            oval(leg,[0,-3.45,-0.2],[0.8,1.4,0.9],hide)
            oval(leg,[0,-4.4,-0.75],[1.0,0.6,1.5],hide)
            root.addChild(leg)
            oval(root,[side*2.65,8.5,-0.45],[0.75,1.9,0.85],hide)
            oval(root,[side*2.85,7.2,-1.6],[0.72,0.65,1.2],hide)
        }
        let tail = Entity()
        tail.name = "boss-tail"; tail.position = [0,5.1,1.6]
        for i in 0..<11 {
            let f = Float(i), radius = max(0.18,1.45 - f*0.12)
            oval(tail,[0,-f*0.27,f*0.94],[radius,radius,1.15],hide)
        }
        root.addChild(tail)
        for i in 0..<7 {
            let f = Float(i)
            let spine = CityArt.roundedBox([0.46,1.7,1.25], at:[0,5.0+f*0.95,2.0-f*0.08],
                                          color:0x6D8992,radius:0.14)
            spine.orientation = simd_quatf(angle:0.48,axis:[1,0,0])
            root.addChild(spine)
        }
        return root
    }
}
