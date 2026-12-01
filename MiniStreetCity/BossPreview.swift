import RealityKit
import simd
import Foundation

/// Original articulated intermediate kaiju, authored in metres. No third-party meshes.
/// Final textured/rigged cinematic asset remains a separate deliverable.
@MainActor enum BossPreview {
    private static let hide: UInt32 = 0x3B4847
    private static let belly: UInt32 = 0x687165
    private static let horn: UInt32 = 0x89918A
    private static let unitSphere = MeshResource.generateSphere(radius: 1)

    private struct Ring {
        let y: Float
        let centerZ: Float
        let rx: Float
        let rz: Float
    }

    private static func skin(_ color: UInt32) -> PhysicallyBasedMaterial {
        var m = PhysicallyBasedMaterial()
        m.baseColor = .init(tint: CityArt.color(color))
        m.roughness = .init(floatLiteral: 0.88)
        return m
    }

    // Smooth continuous cross sections, with deterministic shallow surface relief.
    private static func bodyMesh(_ rings: [Ring], color: UInt32, relief: Float = 0.035) -> Entity {
        let sides = 64
        var dense: [Ring] = []
        // Four subdivisions between each sculpted control section, avoiding sharp
        // transitions between torso and neck. Geometry remains a small fixed mesh.
        for row in 0..<(rings.count-1) {
            let a=rings[row], b=rings[row+1]
            for step in 0..<5 {
                let f=Float(step)/5
                let k=f*f*(3-2*f)
                dense.append(Ring(y:a.y+(b.y-a.y)*f,centerZ:a.centerZ+(b.centerZ-a.centerZ)*k,
                                  rx:a.rx+(b.rx-a.rx)*k,rz:a.rz+(b.rz-a.rz)*k))
            }
        }
        dense.append(rings[rings.count-1])
        var positions: [SIMD3<Float>] = []
        var indices: [UInt32] = []
        for (row, ring) in dense.enumerated() {
            for i in 0..<sides {
                let a = Float(i) * 2 * .pi / Float(sides)
                let stagger: Float = row%2 == 0 ? 0 : 0.5
                let grain = cos((Float(i)+stagger)*2*Float.pi/4)*cos(Float(row)*Float.pi/2)
                let noise = (grain*0.72+sin(Float(i*17+row*31))*0.28)*relief
                let radius = 1 + noise
                positions.append([cos(a) * ring.rx * radius, ring.y,
                                  ring.centerZ + sin(a) * ring.rz * radius])
            }
        }
        for r in 0..<(dense.count - 1) {
            for i in 0..<sides {
                let a = UInt32(r * sides + i), b = UInt32(r * sides + (i+1)%sides)
                let c = a + UInt32(sides), d = b + UInt32(sides)
                indices += [a,c,d,a,d,b]
            }
        }
        let lower = UInt32(positions.count)
        positions.append([0,dense[0].y,dense[0].centerZ])
        let upper = UInt32(positions.count)
        let last = dense[dense.count-1]
        positions.append([0,last.y,last.centerZ])
        for i in 0..<sides {
            let n = (i+1)%sides, top = (dense.count-1)*sides
            indices += [lower,UInt32(i),UInt32(n),upper,UInt32(top+n),UInt32(top+i)]
        }
        var normals = Array(repeating: SIMD3<Float>.zero, count: positions.count)
        for i in stride(from: 0, to: indices.count, by: 3) {
            let a = Int(indices[i]), b = Int(indices[i+1]), c = Int(indices[i+2])
            let n = simd_cross(positions[b]-positions[a],positions[c]-positions[a])
            normals[a] += n; normals[b] += n; normals[c] += n
        }
        normals = normals.map { simd_length_squared($0) > 0.000001 ? simd_normalize($0) : SIMD3<Float>(0,1,0) }
        var descriptor = MeshDescriptor()
        descriptor.positions = MeshBuffers.Positions(positions)
        descriptor.normals = MeshBuffers.Normals(normals)
        descriptor.primitives = .triangles(indices)
        guard let mesh = try? MeshResource.generate(from: [descriptor]) else {
            return CityArt.sphere(radius: 1, color: color)
        }
        return ModelEntity(mesh: mesh, materials: [skin(color)])
    }

    private static func oval(_ parent: Entity, _ p: SIMD3<Float>, _ scale: SIMD3<Float>, _ tint: UInt32) {
        let part = ModelEntity(mesh: unitSphere, materials: [skin(tint)])
        part.position = p; part.scale = scale
        parent.addChild(part)
    }

    private static func ridge(_ parent: Entity, at position: SIMD3<Float>, width: Float, height: Float, length: Float, color: UInt32) {
        // Irregular mineral-like dorsal plate, with flat triangular facets.
        let v: [SIMD3<Float>] = [
            [-width/2,0,-length/2],[width/2,0,-length/2],
            [width/2,0,length/2],[-width/2,0,length/2],
            [0,height*0.68,length*0.44],[0,height,-length*0.12]
        ]
        let faces = [[0,1,5],[1,2,4],[1,4,5],[2,3,4],[3,0,5],[3,5,4],[0,3,2],[0,2,1]]
        var p: [SIMD3<Float>] = [], n: [SIMD3<Float>] = [], ix: [UInt32] = []
        for f in faces {
            let a=v[f[0]], b=v[f[1]], c=v[f[2]]
            let cross=simd_cross(b-a,c-a)
            guard simd_length_squared(cross)>0.000001 else { continue }
            let normal=simd_normalize(cross), base=UInt32(p.count)
            p += [a,b,c]; n += [normal,normal,normal]; ix += [base,base+1,base+2]
        }
        var d=MeshDescriptor()
        d.positions=MeshBuffers.Positions(p); d.normals=MeshBuffers.Normals(n); d.primitives = .triangles(ix)
        guard let mesh=try? MeshResource.generate(from:[d]) else { return }
        let e=ModelEntity(mesh:mesh,materials:[skin(color)])
        e.position=position; parent.addChild(e)
    }

    static func make() -> Entity {
        let root=Entity(); root.name="boss-articulated"
        let torso=Entity(); torso.name="boss-torso"; root.addChild(torso)
        let body = bodyMesh([
            Ring(y:3.7,centerZ:0.45,rx:0.65,rz:0.9),
            Ring(y:4.7,centerZ:0.30,rx:2.02,rz:1.68),
            Ring(y:6.0,centerZ:0.25,rx:2.65,rz:2.15),
            Ring(y:7.2,centerZ:0.10,rx:2.53,rz:2.35),
            Ring(y:8.6,centerZ:-0.15,rx:2.10,rz:2.05),
            Ring(y:10.0,centerZ:-0.60,rx:1.52,rz:1.50),
            Ring(y:10.8,centerZ:-0.95,rx:0.92,rz:1.05),
            Ring(y:11.5,centerZ:-1.20,rx:0.65,rz:0.75)
        ],color:hide)
        torso.addChild(body)
        // Ventral armor bands follow the curved silhouette, with restrained contrast.
        for i in 0..<6 {
            let f=Float(i), taper=max(0.65,1-abs(f-2.5)*0.12)
            oval(torso,[0,5.2+f*0.80,-1.67+max(0,f-3)*0.09],[1.72*taper,0.39,0.55],belly)
        }
        // Paired rows of subtle raised scales, not individual high-poly objects.
        for side: Float in [-1,1] {
            for i in 0..<8 {
                let f=Float(i), taper=max(0.55,1-abs(f-3)*0.12)
                let x=side*(1.57*taper+0.42)
                ridge(torso,at:[x,4.85+f*0.69,0.85],width:0.48,height:0.30,length:0.68,color:0x56645D)
            }
        }
        for i in 0..<8 {
            let f=Float(i)
            let plate=Entity()
            plate.name="boss-dorsal-\(i)"
            plate.position=[0,4.95+f*0.76,1.90-max(0,f-4)*0.22]
            plate.orientation=simd_quatf(angle:0.95,axis:[1,0,0])
            ridge(plate,at:.zero,width:0.72,height:1.40+0.35*sin(f*0.60),length:1.10,color:horn)
            torso.addChild(plate)
        }

        let head=Entity(); head.name="boss-head"; head.position=[0,11.4,-1.35]
        oval(head,[0,0.84,-0.44],[1.35,1.12,1.52],hide)
        oval(head,[0,0.51,-1.55],[1.13,0.64,1.25],hide)
        let mouth=CityArt.roundedBox([1.56,0.25,1.35],at:[0,0.05,-1.52],color:0x282A29,radius:0.10)
        head.addChild(mouth)
        let jaw=Entity(); jaw.name="boss-jaw"; jaw.position=[0,0.06,-0.48]
        oval(jaw,[0,-0.08,-0.92],[1.07,0.35,1.25],belly)
        for side: Float in [-1,1] {
            oval(head,[side*1.02,1.06,-1.06],[0.32,0.24,0.39],0x242A28)
            let eye=CityArt.sphere(radius:0.17,color:0xF2B65A)
            eye.position=[side*1.16,1.04,-1.20]; head.addChild(eye)
            oval(head,[side*1.03,1.23,-1.02],[0.41,0.19,0.48],hide)
            for i in 0..<5 {
                let z = -0.58-Float(i)*0.25
                let tooth=CityArt.roundedBox([0.12,0.23,0.15],at:[side*0.72,0.03,z-0.48],color:0xD2CDB5,radius:0.03)
                tooth.orientation=simd_quatf(angle:side*0.20,axis:[0,0,1]); head.addChild(tooth)
                let lower=CityArt.roundedBox([0.10,0.15,0.12],at:[side*0.69,0.14,z],color:0xC5C2AE,radius:0.025)
                jaw.addChild(lower)
            }
        }
        let breath=Entity(); breath.name="boss-breath-origin"; breath.position=[0,0.04,-2.77]
        head.addChild(breath); head.addChild(jaw); torso.addChild(head)

        for side: Float in [-1,1] {
            let leg=Entity(); leg.name=side<0 ? "boss-left-leg":"boss-right-leg"
            leg.position=[side*1.58,5.0,0.22]
            oval(leg,[0,-1.28,0],[1.22,1.75,1.17],hide)
            oval(leg,[0,-2.98,0.04],[0.92,1.65,0.91],hide)
            oval(leg,[0,-4.34,-0.53],[1.04,0.65,1.48],hide)
            for i in 0..<3 {
                oval(leg,[Float(i-1)*0.48,-4.63,-1.60],[0.22,0.22,0.55],horn)
            }
            root.addChild(leg)
            let arm=Entity(); arm.name=side<0 ? "boss-left-arm":"boss-right-arm"
            arm.position=[side*2.02,9.05,-0.52]
            oval(arm,[side*0.35,-0.77,0.02],[0.74,1.12,0.80],hide)
            oval(arm,[side*0.52,-1.70,-0.64],[0.55,0.75,1.02],hide)
            for i in 0..<3 {
                oval(arm,[side*0.52+Float(i-1)*0.25,-2.05,-1.48],[0.13,0.19,0.42],horn)
            }
            torso.addChild(arm)
        }

        // Separate nested segments allow a travelling wave along the long tail.
        let tail=Entity(); tail.name="boss-tail"; tail.position=[0,5.0,1.42]
        var parent=tail
        for i in 0..<7 {
            let joint=Entity(); joint.name="boss-tail-joint-\(i)"
            joint.position=i==0 ? .zero : [0,-0.35,1.48]
            let r=max(0.23,1.42-Float(i)*0.18)
            oval(joint,[0,-0.10,0.73],[r,r*0.85,1.20],hide)
            if i<5 {
                ridge(joint,at:[0,r*0.55,0.66],width:r*0.52,height:r*0.74,length:r*0.78,color:horn)
            }
            parent.addChild(joint); parent=joint
        }
        root.addChild(tail)
        return root
    }
}
