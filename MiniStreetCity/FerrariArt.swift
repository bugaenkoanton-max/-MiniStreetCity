import Foundation
import RealityKit
import simd

@MainActor
enum FerrariArt {
    static func importedDamageModel() -> Entity? {
        guard let car = CityArt.imported("ferrari", height: 1.244, length: 4.54) else { return nil }
        // These exact authored material batches were verified against the
        // bundled USD. The dashboard is separate from rear exterior lamps.
        let bindings = [
            ("Body_Color", "damage-paint"),
            ("Projector_Glass", "damage-lamp-front"),
            ("Turn_Signal_LED", "damage-lamp-front"),
            ("Ferrari_Rear_Lamp", "damage-lamp-rear"),
            ("Taillight_Glass", "Ferrari_Dashboard"),
            ("Ferrari_Glass_Front", "damage-glass-front"),
            ("Ferrari_Glass_Rear", "damage-glass-rear"),
            ("Glass_Gray", "Ferrari_Instrument_Covers"),
        ]
        // The verified child names (body_001, lights_001, leds_001,
        // rear_lamp_mesh, lights_red_001) have no conflicting damage tags.
        for (source, tag) in bindings {
            car.findEntity(named: source)?.name = tag
        }
        // The old combined glass mesh now contains only instrument covers.
        // Avoid inheriting the generic glass classification on the dashboard.
        car.findEntity(named: "Ferrari_Instrument_Covers")?
            .findEntity(named: "glass_001")?.name = "Ferrari_Instrument_Cover_Mesh"
        return car
    }

    static func makeCar() -> Entity {
        let car = Entity()
        let wheelCenters: [Float] = [-1.05, 1.06]
        let body = VehicleMesh.body(stations, wheelCenters: wheelCenters, wheelRadius: 0.31)
        car.addChild(VehicleDamageArt.tag(body.model(color: 0xEA293B, roughness: 0.27), "paint"))

        let cabin = VehicleMesh.cabin([
            .init(z: -0.59, width: 0.70, sill: 0.56, roofWidth: 0.64, roof: 0.68),
            .init(z: -0.38, width: 0.69, sill: 0.56, roofWidth: 0.58, roof: 0.92),
            .init(z: -0.12, width: 0.67, sill: 0.56, roofWidth: 0.53, roof: 1.08),
            .init(z: 0.11, width: 0.67, sill: 0.57, roofWidth: 0.52, roof: 1.11),
            .init(z: 0.36, width: 0.67, sill: 0.61, roofWidth: 0.52, roof: 1.08),
            .init(z: 0.66, width: 0.67, sill: 0.63, roofWidth: 0.53, roof: 0.94),
            .init(z: 0.99, width: 0.61, sill: 0.70, roofWidth: 0.52, roof: 0.82),
            .init(z: 1.15, width: 0.58, sill: 0.69, roofWidth: 0.56, roof: 0.76),
        ])
        car.addChild(VehicleDamageArt.tag(cabin.model(color: 0x294455, roughness: 0.19), "glass"))

        let roof = VehicleMesh.cabin([
            .init(z: -0.17, width: 0.53, sill: 1.044, roofWidth: 0.49, roof: 1.077),
            .init(z: 0.02, width: 0.54, sill: 1.079, roofWidth: 0.49, roof: 1.121),
            .init(z: 0.24, width: 0.54, sill: 1.089, roofWidth: 0.49, roof: 1.129),
            .init(z: 0.48, width: 0.54, sill: 1.009, roofWidth: 0.49, roof: 1.051),
        ])
        car.addChild(VehicleDamageArt.tag(roof.model(color: 0xED3443, roughness: 0.24), "paint"))

        var intakes = VehicleMesh()
        var lamps = VehicleMesh()
        for side: Float in [-1, 1] {
            intakes.quad(
                [side * 0.867, 0.41, 0.02], [side * 0.860, 0.548, -0.10],
                [side * 0.936, 0.636, 0.48], [side * 0.932, 0.49, 0.56],
                facing: [side, 0, 0]
            )
            lamps.quad(
                [side * 0.43, 0.499, -1.679], [side * 0.61, 0.517, -1.598],
                [side * 0.79, 0.653, -1.192], [side * 0.68, 0.629, -1.27],
                facing: [0, 1, 0]
            )
        }
        car.addChild(intakes.model(color: 0x18242E, roughness: 0.42))
        car.addChild(VehicleDamageArt.tag(lamps.model(color: 0xECFBFF, glow: true), "lamp-front"))

        car.addChild(CityArt.box([1.20, 0.080, 0.076], at: [0, 0.337, -1.711], color: 0x202835))
        car.addChild(CityArt.box([1.46, 0.154, 0.058], at: [0, 0.574, 1.729], color: 0x262630))
        car.addChild(CityArt.box([1.29, 0.093, 0.071], at: [0, 0.342, 1.731], color: 0x202835))
        var taillights = VehicleMesh()
        var brakeCenters = VehicleMesh()
        var exhausts = VehicleMesh()
        for side: Float in [-1, 1] {
            for x in [Float(0.50), 0.68] {
                taillights.disk(center: [side * x, 0.609, 1.762], radiusX: 0.067, radiusY: 0.064)
                brakeCenters.disk(center: [side * x, 0.609, 1.764], radiusX: 0.038, radiusY: 0.036)
            }
            exhausts.disk(center: [side * 0.51, 0.367, 1.773], radiusX: 0.054, radiusY: 0.037)
        }
        car.addChild(VehicleDamageArt.tag(taillights.model(color: 0x96212B, glow: true), "lamp-rear"))
        car.addChild(VehicleDamageArt.tag(brakeCenters.model(color: 0xFF5760, glow: true), "lamp-rear"))
        car.addChild(exhausts.model(color: 0xA0A1A9, metallic: true))
        car.addChild(CityArt.box([0.12, 0.016, 0.12], at: [0, 0.553, -1.57], color: 0xF0C15F))

        VehicleMesh.addWheels(to: car, axles: wheelCenters, track: 0.786, radius: 0.31, rimColor: 0xB9C8D6, animated: true)
        VehicleMesh.addShadow(to: car)
        return car
    }

    private static let stations: [VehicleMesh.BodyStation] = [
        .init(z: -1.74, width: 0.65, shoulder: 0.426, crown: 0.466),
        .init(z: -1.63, width: 0.73, shoulder: 0.467, crown: 0.515),
        .init(z: -1.43, width: 0.83, shoulder: 0.536, crown: 0.575),
        .init(z: -1.22, width: 0.90, shoulder: 0.602, crown: 0.638),
        .init(z: -1.03, width: 0.92, shoulder: 0.668, crown: 0.698),
        .init(z: -0.78, width: 0.91, shoulder: 0.631, crown: 0.665),
        .init(z: -0.53, width: 0.87, shoulder: 0.607, crown: 0.644),
        .init(z: -0.19, width: 0.845, shoulder: 0.558, crown: 0.602),
        .init(z: 0.14, width: 0.881, shoulder: 0.578, crown: 0.621),
        .init(z: 0.41, width: 0.922, shoulder: 0.627, crown: 0.672),
        .init(z: 0.72, width: 0.941, shoulder: 0.706, crown: 0.751),
        .init(z: 1.03, width: 0.939, shoulder: 0.738, crown: 0.781),
        .init(z: 1.34, width: 0.902, shoulder: 0.688, crown: 0.740),
        .init(z: 1.56, width: 0.858, shoulder: 0.645, crown: 0.701),
        .init(z: 1.74, width: 0.795, shoulder: 0.621, crown: 0.652),
    ]
}

struct VehicleMesh {
    struct BodyStation {
        let z: Float
        let width: Float
        let shoulder: Float
        let crown: Float
    }

    struct CabinStation {
        let z: Float
        let width: Float
        let sill: Float
        let roofWidth: Float
        let roof: Float
    }

    private var positions: [SIMD3<Float>] = []
    private var normals: [SIMD3<Float>] = []
    private var indices: [UInt32] = []

    static func body(_ stations: [BodyStation], wheelCenters: [Float], wheelRadius: Float) -> Self {
        let archRadius = wheelRadius + 0.053
        let offsets: [Float] = [-1.03, -0.90, -0.72, -0.45, 0, 0.45, 0.72, 0.90, 1.03]
        let sampleZ = Set(stations.map(\.z) + wheelCenters.flatMap { center in
            offsets.map { center + $0 * archRadius }
        }).sorted()
        let profiles = sampleZ.map { z -> [SIMD3<Float>] in
            let upper = stations.firstIndex { $0.z >= z } ?? stations.count - 1
            let right = stations[upper]
            let left = stations[max(0, upper - 1)]
            let progress = right.z > left.z ? (z - left.z) / (right.z - left.z) : 0
            let width = left.width + (right.width - left.width) * progress
            let rimHeight = wheelCenters.reduce(Float(0.275)) { height, center in
                let distance = z - center
                if abs(distance) >= archRadius { return height }
                return max(height, wheelRadius + sqrt(archRadius * archRadius - distance * distance))
            }
            let shoulder = max(rimHeight + 0.018, left.shoulder + (right.shoulder - left.shoulder) * progress)
            let crown = max(shoulder + 0.018, left.crown + (right.crown - left.crown) * progress)
            let cheek = max(rimHeight + 0.007, shoulder - 0.068)
            let lowWidth = width - 0.048
            let upperWidth = width - 0.028
            let hoodWidth = width * 0.73
            return [
                [-lowWidth, rimHeight, z], [-width, cheek, z], [-upperWidth, shoulder, z],
                [-hoodWidth, crown, z], [0, crown + 0.016, z],
                [hoodWidth, crown, z], [upperWidth, shoulder, z], [width, cheek, z],
                [lowWidth, rimHeight, z],
            ]
        }
        return loft(profiles)
    }

    static func cabin(_ stations: [CabinStation]) -> Self {
        let profiles = stations.map { s -> [SIMD3<Float>] in
            [
                [-s.width, s.sill, s.z],
                [-s.roofWidth, s.roof - 0.020, s.z],
                [-s.roofWidth * 0.76, s.roof, s.z],
                [0, s.roof + 0.009, s.z],
                [s.roofWidth * 0.76, s.roof, s.z],
                [s.roofWidth, s.roof - 0.020, s.z],
                [s.width, s.sill, s.z],
            ]
        }
        return loft(profiles)
    }

    private static func loft(_ profiles: [[SIMD3<Float>]]) -> Self {
        var mesh = Self()
        let width = profiles[0].count
        for (j, ring) in profiles.enumerated() {
            let before = profiles[max(j - 1, 0)]
            let after = profiles[min(j + 1, profiles.count - 1)]
            for i in ring.indices {
                let along = after[i] - before[i]
                let across = ring[(i + 1) % width] - ring[(i + width - 1) % width]
                mesh.positions.append(ring[i])
                mesh.normals.append(unit(simd_cross(along, across)))
            }
            if j == 0 { continue }
            for i in ring.indices {
                let a = UInt32((j - 1) * width + i)
                let b = UInt32(j * width + i)
                let c = UInt32(j * width + (i + 1) % width)
                let d = UInt32((j - 1) * width + (i + 1) % width)
                mesh.indices += [a, b, c, a, c, d]
            }
        }
        mesh.cap(profiles[0], forward: true)
        mesh.cap(profiles[profiles.count - 1], forward: false)
        return mesh
    }

    private mutating func cap(_ ring: [SIMD3<Float>], forward: Bool) {
        let center = ring.reduce(SIMD3<Float>.zero, +) / Float(ring.count)
        for i in ring.indices {
            let a = ring[i]
            let b = ring[(i + 1) % ring.count]
            triangle(center, forward ? a : b, forward ? b : a)
        }
    }

    mutating func quad(
        _ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ d: SIMD3<Float>,
        facing: SIMD3<Float>
    ) {
        if simd_dot(simd_cross(b - a, c - a), facing) > 0 {
            triangle(a, b, c)
            triangle(a, c, d)
        } else {
            triangle(a, c, b)
            triangle(a, d, c)
        }
    }

    mutating func disk(
        center: SIMD3<Float>, radiusX: Float, radiusY: Float, front: Bool = false,
        segments: Int = 16
    ) {
        let direction: Float = front ? -1 : 1
        for index in 0..<segments {
            let a = Float(index) / Float(segments) * 2 * .pi * direction
            let b = Float(index + 1) / Float(segments) * 2 * .pi * direction
            let start = center + SIMD3<Float>(cos(a) * radiusX, sin(a) * radiusY, 0)
            let end = center + SIMD3<Float>(cos(b) * radiusX, sin(b) * radiusY, 0)
            triangle(center, start, end)
        }
    }

    private mutating func triangle(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>) {
        let face = simd_cross(b - a, c - a)
        if simd_length_squared(face) < 0.000000000001 { return }
        let normal = Self.unit(face)
        let i = UInt32(positions.count)
        positions += [a, b, c]
        normals += [normal, normal, normal]
        indices += [i, i + 1, i + 2]
    }

    private static func unit(_ vector: SIMD3<Float>) -> SIMD3<Float> {
        let length = simd_length(vector)
        return length > 0.000001 ? vector / length : [0, 1, 0]
    }

    @MainActor
    func model(color: UInt32, roughness: Float = 0.45, metallic: Bool = false, glow: Bool = false) -> Entity {
        var descriptor = MeshDescriptor()
        descriptor.positions = MeshBuffers.Positions(positions)
        descriptor.normals = MeshBuffers.Normals(normals)
        descriptor.primitives = .triangles(indices)
        guard let mesh = try? MeshResource.generate(from: [descriptor]) else { return Entity() }
        let tint = CityArt.color(color)
        let material: any Material
        if glow {
            material = UnlitMaterial(color: tint)
        } else {
            material = SimpleMaterial(color: tint, roughness: .init(floatLiteral: roughness), isMetallic: metallic)
        }
        return ModelEntity(mesh: mesh, materials: [material])
    }

    @MainActor
    static func addShadow(to car: Entity) {
        let shadow = CityArt.groundMarker(radius: 1, color: 0x142033)
        shadow.scale = [1.14, 0.016, 1.89]
        shadow.position.y = 0.022
        car.addChild(shadow)
    }

    @MainActor
    static func addWheels(to car: Entity, axles: [Float], track: Float, radius: Float, rimColor: UInt32,
                          animated: Bool = false) {
        let template = wheel(radius: radius, rimColor: rimColor)
        for (axleIndex, axle) in axles.enumerated() {
            for (sideIndex, side) in ([-1, 1] as [Float]).enumerated() {
                let wheel = template.clone(recursive: true)
                let center = SIMD3<Float>(side * track, radius, axle)
                if side < 0 {
                    wheel.orientation = simd_quatf(angle: .pi, axis: [0, 1, 0])
                }
                if animated {
                    let steering = Entity()
                    steering.name = "street-wheel-\(sideIndex)-\(axleIndex)"
                    steering.position = center
                    let spin = Entity()
                    spin.name = "street-wheel-spin"
                    steering.addChild(spin)
                    spin.addChild(wheel)
                    car.addChild(steering)
                } else {
                    wheel.position = center
                    car.addChild(wheel)
                }
            }
        }
    }

    @MainActor
    static func wheel(radius: Float, rimColor: UInt32, tireColor: UInt32 = 0x181D25) -> Entity {
        let template = Entity()
        let steps = 24
        let sidewalls: [(x: Float, r: Float)] = [
            (-0.132, radius * 0.81), (-0.109, radius * 0.93), (-0.076, radius),
            (0.073, radius), (0.110, radius * 0.948), (0.132, radius * 0.83),
        ]
        var tire = Self()
        var rims = Self()
        var backing = Self()
        for index in 0..<steps {
            let a = 2 * .pi * Float(index) / Float(steps)
            let b = 2 * .pi * Float(index + 1) / Float(steps)
            for pair in zip(sidewalls, sidewalls.dropFirst()) {
                let (left, right) = pair
                let direction: SIMD3<Float> = [0, cos((a + b) * 0.5), sin((a + b) * 0.5)]
                tire.quad(
                    radial(left.x, left.r, a), radial(left.x, left.r, b),
                    radial(right.x, right.r, b), radial(right.x, right.r, a), facing: direction
                )
            }
            tire.triangle([0.132, 0, 0], radial(0.132, radius * 0.83, a), radial(0.132, radius * 0.83, b))
            tire.triangle([-0.132, 0, 0], radial(-0.132, radius * 0.81, b), radial(-0.132, radius * 0.81, a))
            backing.triangle([0.134, 0, 0], radial(0.134, radius * 0.73, a), radial(0.134, radius * 0.73, b))
            rims.quad(
                radial(0.138, radius * 0.72, a), radial(0.144, radius * 0.78, a),
                radial(0.144, radius * 0.78, b), radial(0.138, radius * 0.72, b), facing: [1, 0, 0]
            )
        }

        for index in 0..<5 {
            let angle = 2 * .pi * Float(index) / 5
            rims.quad(
                radial(0.141, radius * 0.115, angle - 0.47), radial(0.143, radius * 0.74, angle - 0.055),
                radial(0.143, radius * 0.74, angle + 0.055), radial(0.141, radius * 0.115, angle + 0.47),
                facing: [1, 0, 0]
            )
        }

        template.addChild(tire.model(color: tireColor, roughness: 0.82))
        template.addChild(backing.model(color: 0x424B59, roughness: 0.46, metallic: true))
        template.addChild(rims.model(color: rimColor, roughness: 0.26, metallic: true))
        return template
    }

    private static func radial(_ x: Float, _ radius: Float, _ angle: Float) -> SIMD3<Float> {
        [x, radius * cos(angle), radius * sin(angle)]
    }
}
