import Foundation
import GameCore
import RealityKit
import simd

@MainActor enum CityExtras {
    static let tankAssetName = "battle-tank"
    static let tankTreadsPerSide = 40
    static let helicopterAssetName = "light-helicopter"

    private struct TankTrackRig: Decodable {
        let centerX: Float
        let loopYZ: [[Float]]
        let muzzle: [Float]
        let linkCount: Int
    }
    static let jeepAssetName = "monster-jeep"

    static func jeep() -> Entity {
        if let imported = StreetCarArt.importedVehicleWithDamageOverlays(named: jeepAssetName) {
            return imported
        }
        let e = Entity()
        e.name = "monster-jeep-fallback"
        e.addChild(VehicleDamageArt.tag(CityArt.roundedBox([2.55,1.0,3.7], at:[0,1.03,0],color:0x394D3C,radius:0.12), "paint"))
        VehicleDamageArt.addScuffs(to: e, x: 1.275, y: 1.24)
        e.addChild(CityArt.roundedBox([2.0,0.75,2.0], at:[0,1.82,0.15],color:0x506D7F,radius:0.12))
        e.addChild(CityArt.box([2.1,0.13,2.05], at:[0,2.22,0.15],color:0x394D3C))
        for side: Float in [-1,1] {
            e.addChild(CityArt.roundedBox([0.18,0.62,1.26],at:[side*1.18,1.82,0.18],color:0x394D3C,radius:0.06))
            e.addChild(VehicleDamageArt.tag(CityArt.roundedBox([0.045,0.42,0.92],at:[side*1.281,1.85,0.18],color:0x506D7F,radius:0.02), "glass-side"))
            e.addChild(VehicleDamageArt.tag(CityArt.box([0.19,0.14,0.12],at:[side*0.93,1.22,-1.86],color:0xD6E4E3,glow:true), "lamp-front"))
            e.addChild(CityArt.box([0.18,0.13,0.12],at:[side*0.93,1.20,1.86],color:0xBC4D41))
        }
        StreetCarArt.addWheels(to: e, radius: 0.76, width: 0.78, offset: 1.12, wheelbase: 1.15, hub: 0x92999D)
        return e
    }
    static func tank() -> (root: Entity, trackPath: VehicleVisualMotion.TrackPath?) {
        if let imported = importedTank() { return (imported.root, imported.trackPath) }
        let e = Entity()
        e.name = "tank-proxy"
        let olive: UInt32 = 0x687451, dark: UInt32 = 0x354139
        for side: Float in [-1,1] {
            let x = side * 1.05
            e.addChild(CityArt.roundedBox([0.62,0.70,3.36],at:[x,0.40,0],color:0x2E342F,radius:0.16))
            for i in 0..<5 {
                let wheel = CityArt.sphere(radius:0.30,color:0x697163)
                wheel.scale = [0.28,1,1]
                wheel.position = [side*1.37,0.39,Float(i)*0.62-1.24]
                e.addChild(wheel)
                let hub = CityArt.sphere(radius:0.12,color:dark)
                hub.scale.x = 0.35; hub.position = [side*1.46,0.39,wheel.position.z]; e.addChild(hub)
            }
            let track = Entity()
            track.name = side < 0 ? "tank-track-left" : "tank-track-right"
            track.position.x = x
            for _ in 0..<24 {
                track.addChild(CityArt.box([0.64,0.065,0.16],at:.zero,color:0x3D433B))
            }
            e.addChild(track)
            e.addChild(CityArt.roundedBox([0.45,0.32,2.96],at:[side*1.16,0.89,0],color:olive,radius:0.035))
        }
        e.addChild(CityArt.roundedBox([2.20,0.60,3.22],at:[0,0.89,0],color:olive,radius:0.10))
        e.addChild(CityArt.roundedBox([2.12,0.23,0.74],at:[0,1.22,-1.05],color:dark,radius:0.05))
        for side: Float in [-1,1] {
            e.addChild(CityArt.box([0.23,0.15,0.15],at:[side*0.84,1.04,-1.63],color:0xD7D5AC))
        }
        let turret = Entity(); turret.name = "tank-turret"; turret.position = [0,1.23,0.10]
        turret.addChild(CityArt.roundedBox([1.65,0.55,1.48],at:[0,0.28,0],color:0x596749,radius:0.13))
        turret.addChild(CityArt.roundedBox([0.64,0.09,0.57],at:[0.40,0.59,0.14],color:dark,radius:0.035))
        let barrel = Entity(); barrel.name = "tank-barrel"
        barrel.addChild(CityArt.roundedBox([0.19,0.20,2.05],at:[0,0.33,-1.42],color:dark,radius:0.07))
        let muzzle = Entity(); muzzle.name = "tank-muzzle"; muzzle.position = [0,0.33,-2.47]
        barrel.addChild(muzzle); turret.addChild(barrel); e.addChild(turret)
        return (e, nil)
    }

    private static func importedTank() -> (root: Entity, trackPath: VehicleVisualMotion.TrackPath)? {
        guard let url = Bundle.main.url(forResource: tankAssetName, withExtension: "usdz"),
              let trackURL = Bundle.main.url(forResource: tankAssetName + "-tracks", withExtension: "json"),
              let data = try? Data(contentsOf: trackURL),
              let rig = try? JSONDecoder().decode(TankTrackRig.self, from: data),
              rig.centerX.isFinite, rig.centerX > 0, rig.linkCount == tankTreadsPerSide,
              rig.muzzle.count == 3, rig.muzzle.allSatisfy(\.isFinite),
              rig.loopYZ.allSatisfy({ $0.count == 2 }),
              let path = VehicleVisualMotion.TrackPath(points: rig.loopYZ.map({ [$0[0], $0[1]] })),
              let imported = try? Entity.load(contentsOf: url),
              let turret = imported.findEntity(named: "tank_turret"),
              let barrel = turret.findEntity(named: "tank_barrel"),
              let tread = imported.findEntity(named: "tank_tread"),
              tread.visualBounds(relativeTo: tread).extents.z > 0.02 else { return nil }

        let root = Entity()
        root.name = tankAssetName
        root.addChild(imported)
        turret.name = "tank-turret"
        barrel.name = "tank-barrel"
        let muzzle = barrel.findEntity(named: "tank_muzzle") ?? Entity()
        muzzle.name = "tank-muzzle"
        if muzzle.parent == nil {
            muzzle.position = [rig.muzzle[0], rig.muzzle[1], rig.muzzle[2]]
            barrel.addChild(muzzle)
        }

        // Share the imported mesh resources across the two independently posed tracks.
        tread.removeFromParent()
        for side: Float in [-1, 1] {
            let track = Entity()
            track.name = side < 0 ? "tank-track-left" : "tank-track-right"
            track.position.x = side * rig.centerX
            for _ in 0..<rig.linkCount { track.addChild(tread.clone(recursive: true)) }
            root.addChild(track)
        }
        return (root, path)
    }

    static func helicopter() -> Entity {
        if let url = Bundle.main.url(forResource: helicopterAssetName, withExtension: "usdz"),
           let imported = try? Entity.load(contentsOf: url),
           let rotor = imported.findEntity(named: "rotor"),
           let tail = imported.findEntity(named: "tail_rotor"),
           rotor.visualBounds(relativeTo: rotor).extents.x > 0.1,
           tail.visualBounds(relativeTo: tail).extents.y > 0.1 {
            let root = Entity()
            root.name = helicopterAssetName
            tail.name = "tail-rotor"
            root.addChild(imported)
            if let anchor = imported.findEntity(named: "helicopter_muzzle") {
                anchor.name = "helicopter-muzzle"
            } else {
                addHelicopterMuzzle(to: root)
            }
            return root
        }
        let e = Entity()
        e.name = "helicopter-proxy"
        let shell: UInt32 = 0xBFC8CB, navy: UInt32 = 0x45616F, glass: UInt32 = 0x437C95
        e.addChild(CityArt.roundedBox([1.66,1.46,3.04],at:[0,1.13,0],color:shell,radius:0.34))
        e.addChild(CityArt.roundedBox([1.49,0.97,1.02],at:[0,1.30,-1.12],color:glass,radius:0.27))
        e.addChild(CityArt.box([0.055,0.77,0.075],at:[0,1.31,-1.63],color:navy))
        e.addChild(CityArt.roundedBox([1.46,0.30,2.34],at:[0,0.57,-0.03],color:navy,radius:0.08))
        e.addChild(CityArt.roundedBox([0.36,0.40,2.7],at:[0,1.33,2.0],color:shell,radius:0.10))
        e.addChild(CityArt.box([0.18,0.95,0.55],at:[0,1.72,3.12],color:navy))
        e.addChild(CityArt.roundedBox([1.18,0.12,0.46],at:[0,1.36,2.65],color:shell,radius:0.04))
        for x: Float in [-0.79,0.79] {
            e.addChild(CityArt.roundedBox([0.12,0.13,2.9],at:[x,0.12,0],color:0x292D31,radius:0.05))
            for z: Float in [-0.82,0.82] {
                e.addChild(CityArt.box([0.10,0.47,0.10],at:[x,0.34,z],color:navy))
            }
            e.addChild(CityArt.roundedBox([0.045,0.64,0.95],at:[x*1.04,1.32,0.27],color:glass,radius:0.018))
            e.addChild(CityArt.box([0.08,0.075,0.28],at:[x*1.06,0.90,0.41],color:navy))
        }
        e.addChild(CityArt.roundedBox([0.84,0.34,1.21],at:[0,1.87,0.15],color:shell,radius:0.10))
        e.addChild(CityArt.box([0.17,0.24,0.17],at:[0,2.12,0],color:navy))
        let rotor = Entity(); rotor.name="rotor"; rotor.position=[0,2.25,0]
        rotor.addChild(CityArt.box([5.8,0.055,0.18],at:.zero,color:0x252B30))
        rotor.addChild(CityArt.box([0.18,0.055,5.8],at:.zero,color:0x252B30))
        e.addChild(rotor)
        let tail = Entity(); tail.name="tail-rotor"; tail.position=[0.14,1.75,3.16]
        tail.addChild(CityArt.box([0.045,0.92,0.09],at:.zero,color:0x252B30))
        tail.addChild(CityArt.box([0.045,0.09,0.92],at:.zero,color:0x252B30))
        e.addChild(tail)
        addHelicopterMuzzle(to: e)
        return e
    }

    private static func addHelicopterMuzzle(to helicopter: Entity) {
        let muzzle = Entity()
        muzzle.name = "helicopter-muzzle"
        muzzle.position = [0, 0.48, -1.45]
        helicopter.addChild(muzzle)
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
