import Foundation
import RealityKit
import simd

@MainActor
enum StreetCarArt {
    private static let chrome: UInt32 = 0xCFD9D9
    private static let rubber: UInt32 = 0x20242A
    private static let windshield: UInt32 = 0x354F66
    private static let headlamp: UInt32 = 0xE1F7FF
    private static let tailLamp: UInt32 = 0xE75651
    private static let wheelOrientation = simd_quatf(angle: .pi / 2, axis: [0, 0, 1])
    private static let lightOrientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
    private static let cylinderMesh = makeCylinder()

    static func gelandewagen() -> Entity {
        guard let car = importedStreetCar(named: "g-class") else { return fallbackGelandewagen() }
        VehicleDamageArt.addScuffs(to: car, x: 0.802, y: 0.70)
        VehicleDamageArt.addCracks(to: car,
            lowerLeft: [-0.731, 1.075, -0.657], lowerRight: [0.731, 1.075, -0.657],
            upperLeft: [-0.722, 1.565, -0.450], upperRight: [0.722, 1.565, -0.450])
        return car
    }

    private static func importedStreetCar(named name: String) -> Entity? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "usdz"),
              let body = try? Entity.load(contentsOf: url),
              let frontBumper = body.findEntity(named: "bumper_front"),
              let rearBumper = body.findEntity(named: "bumper_rear") else { return nil }

        // The unscaled, Y-up file uses local axle centres and the same X roll
        // axis as the existing traffic and driving animation.
        for side in 0..<2 {
            for axle in 0..<2 {
                guard let wheel = body.findEntity(named: "wheel_\(side)_\(axle)"),
                      let parent = wheel.parent else { return nil }
                let steering = Entity()
                steering.name = "street-wheel-\(side)-\(axle)"
                steering.position = wheel.position
                parent.addChild(steering)
                let spin = Entity()
                spin.name = "street-wheel-spin"
                steering.addChild(spin)
                spin.addChild(wheel)
                wheel.position = .zero
            }
        }
        frontBumper.name = "damage-bumper-front"
        rearBumper.name = "damage-bumper-rear"
        let car = Entity()
        car.name = name
        car.addChild(body)
        return car
    }

    private static func fallbackGelandewagen() -> Entity {
        let car = Entity()
        car.name = "g-class-fallback"
        let paint: UInt32 = 0x263B35
        let trim: UInt32 = 0x202D2E

        car.addChild(VehicleDamageArt.tag(CityArt.roundedBox([1.80, 0.58, 3.35], at: [0, 0.72, 0], color: paint, radius: 0.10), "paint"))
        car.addChild(CityArt.roundedBox([1.59, 0.10, 1.10], at: [0, 1.02, -1.01], color: 0x354C44, radius: 0.04))
        car.addChild(CityArt.roundedBox([1.62, 0.65, 1.99], at: [0, 1.30, 0.37], color: paint, radius: 0.055))
        car.addChild(CityArt.roundedBox([1.66, 0.12, 1.99], at: [0, 1.67, 0.37], color: trim, radius: 0.055))
        car.addChild(VehicleDamageArt.tag(CityArt.box([1.33, 0.41, 0.023], at: [0, 1.33, -0.633], color: windshield), "glass-front"))
        car.addChild(VehicleDamageArt.tag(CityArt.box([1.27, 0.36, 0.023], at: [0, 1.36, 1.371], color: windshield), "glass-rear"))

        car.addChild(VehicleDamageArt.tag(CityArt.roundedBox([1.77, 0.19, 0.16], at: [0, 0.51, -1.655], color: trim, radius: 0.05), "bumper-front"))
        car.addChild(VehicleDamageArt.tag(CityArt.roundedBox([1.77, 0.16, 0.16], at: [0, 0.49, 1.655], color: trim, radius: 0.05), "bumper-rear"))
        car.addChild(CityArt.box([0.83, 0.32, 0.035], at: [0, 0.80, -1.689], color: trim))
        for y: Float in [0.72, 0.81, 0.90] {
            car.addChild(CityArt.box([0.75, 0.023, 0.012], at: [0, y, -1.714], color: 0x879994))
        }

        for side: Float in [-1, 1] {
            for z: Float in [-0.31, 0.31, 0.95] {
                car.addChild(VehicleDamageArt.tag(CityArt.box([0.022, 0.38, 0.53], at: [side * 0.816, 1.35, z], color: windshield), "glass-side"))
            }
            car.addChild(CityArt.box([0.066, 0.080, 1.24], at: [side * 0.902, 0.79, 0], color: trim))
            car.addChild(CityArt.box([0.17, 0.10, 0.16], at: [side * 0.89, 1.23, -0.53], color: trim))
            car.addChild(
                disc(
                    radius: 0.135, thickness: 0.047, at: [side * 0.61, 0.82, -1.684],
                    color: chrome, orientation: lightOrientation))
            car.addChild(
                VehicleDamageArt.tag(disc(
                    radius: 0.104, thickness: 0.023, at: [side * 0.61, 0.82, -1.713],
                    color: headlamp, orientation: lightOrientation, glow: true), "lamp-front"))
            car.addChild(
                VehicleDamageArt.tag(CityArt.box(
                    [0.12, 0.085, 0.042], at: [side * 0.72, 0.64, 1.683],
                    color: tailLamp, glow: true), "lamp-rear"))
        }

        car.addChild(
            disc(
                radius: 0.316, thickness: 0.19, at: [0, 0.99, 1.756],
                color: rubber, orientation: lightOrientation))
        car.addChild(
            disc(
                radius: 0.258, thickness: 0.037, at: [0, 0.99, 1.856],
                color: paint, orientation: lightOrientation))
        VehicleDamageArt.addScuffs(to: car, x: 0.90, y: 0.70)
        VehicleDamageArt.addCracks(to: car, lowerLeft: [-0.665,1.125,-0.645],
            lowerRight: [0.665,1.125,-0.645], upperLeft: [-0.665,1.535,-0.645], upperRight: [0.665,1.535,-0.645])
        addSideDetails(to: car, halfWidth: 0.902, beltY: 1.02, paint: paint)
        addWheels(to: car, radius: 0.37, width: 0.25, offset: 0.83, wheelbase: 1.04, hub: 0x7A8A89)
        return car
    }

    static func lada() -> Entity {
        importedVehicleWithDamageOverlays(named: "lada") ?? fallbackLada()
    }

    static func importedVehicleWithDamageOverlays(named name: String) -> Entity? {
        guard let car = importedStreetCar(named: name),
              let cracks = car.findEntity(named: "windshield_cracks") else { return nil }
        let scuffs: Entity
        if let legacy = car.findEntity(named: "scuff_marks") {
            scuffs = legacy
        } else {
            guard let left = car.findEntity(named: "scuff_marks_left"),
                  let right = car.findEntity(named: "scuff_marks_right"),
                  let parent = left.parent, parent === right.parent else { return nil }
            // Both authored sides share the original vehicle root and local frame.
            scuffs = Entity()
            parent.addChild(scuffs)
            left.name = "damage-scuffs-left"
            right.name = "damage-scuffs-right"
            scuffs.addChild(left)
            scuffs.addChild(right)
            left.isEnabled = false
            right.isEnabled = false
        }
        scuffs.name = "damage-scuffs"
        cracks.name = "damage-cracks"
        scuffs.isEnabled = false
        cracks.isEnabled = false
        return car
    }

    private static func fallbackLada() -> Entity {
        let car = Entity()
        car.name = "lada-fallback"
        let paint: UInt32 = 0x327ECE
        let trim: UInt32 = 0x244561

        car.addChild(VehicleDamageArt.tag(CityArt.roundedBox([1.76, 0.49, 3.47], at: [0, 0.61, 0], color: paint, radius: 0.13), "paint"))
        car.addChild(CityArt.roundedBox([1.48, 0.12, 1.11], at: [0, 0.857, -1.04], color: 0x4693DA, radius: 0.05))
        car.addChild(VehicleDamageArt.tag(CityArt.roundedBox([1.59, 0.14, 0.17], at: [0, 0.43, -1.61], color: trim, radius: 0.055), "bumper-front"))
        car.addChild(VehicleDamageArt.tag(CityArt.roundedBox([1.58, 0.13, 0.15], at: [0, 0.43, 1.61], color: trim, radius: 0.05), "bumper-rear"))
        addCabin(
            to: car, baseWidth: 1.53, roofWidth: 1.19,
            baseRange: [-0.84, 1.20], roofRange: [-0.35, 0.69],
            yRange: [0.82, 1.35], roofColor: paint)
        car.addChild(CityArt.box([0.79, 0.19, 0.036], at: [0, 0.63, -1.747], color: trim))
        car.addChild(CityArt.box([0.68, 0.024, 0.012], at: [0, 0.66, -1.77], color: chrome))
        car.addChild(CityArt.box([0.35, 0.097, 0.028], at: [0, 0.57, 1.743], color: 0xC4D0D8))

        for side: Float in [-1, 1] {
            let lamp = CityArt.roundedBox(
                [0.35, 0.091, 0.048], at: [side * 0.61, 0.73, -1.719], color: headlamp, radius: 0.021)
            lamp.orientation = simd_quatf(angle: side * 0.12, axis: [0, 0, 1])
            car.addChild(VehicleDamageArt.tag(lamp, "lamp-front"))

            let grilleEdge = CityArt.box([0.035, 0.175, 0.024], at: [side * 0.41, 0.61, -1.763], color: chrome)
            grilleEdge.orientation = simd_quatf(angle: -side * 0.63, axis: [0, 0, 1])
            car.addChild(grilleEdge)
            car.addChild(
                VehicleDamageArt.tag(CityArt.box(
                    [0.35, 0.115, 0.043], at: [side * 0.58, 0.68, 1.729],
                    color: tailLamp, glow: true), "lamp-rear"))
            car.addChild(CityArt.box([0.026, 0.052, 1.62], at: [side * 0.879, 0.54, 0.06], color: trim))
            car.addChild(CityArt.box([0.16, 0.08, 0.15], at: [side * 0.81, 0.99, -0.56], color: paint))
        }

        VehicleDamageArt.addScuffs(to: car, x: 0.88, y: 0.62)
        addSideDetails(to: car, halfWidth: 0.881, beltY: 0.79, paint: paint)
        addWheels(to: car, radius: 0.33, width: 0.21, offset: 0.81, wheelbase: 1.045, hub: 0xA8B8CC)
        return car
    }

    static func zhiguli() -> Entity {
        importedVehicleWithDamageOverlays(named: "zhiguli") ?? fallbackZhiguli()
    }

    private static func fallbackZhiguli() -> Entity {
        let car = Entity()
        car.name = "zhiguli-fallback"
        let paint: UInt32 = 0xD9B77C
        let cream: UInt32 = 0xF2D9A4

        car.addChild(VehicleDamageArt.tag(CityArt.roundedBox([1.63, 0.44, 3.42], at: [0, 0.62, 0], color: paint, radius: 0.075), "paint"))
        car.addChild(CityArt.roundedBox([1.51, 0.08, 1.03], at: [0, 0.831, -1.13], color: cream, radius: 0.033))
        car.addChild(CityArt.roundedBox([1.45, 0.065, 0.63], at: [0, 0.827, 1.30], color: cream, radius: 0.03))
        car.addChild(VehicleDamageArt.tag(CityArt.roundedBox([1.66, 0.12, 0.13], at: [0, 0.49, -1.70], color: chrome, radius: 0.035), "bumper-front"))
        car.addChild(VehicleDamageArt.tag(CityArt.roundedBox([1.64, 0.12, 0.13], at: [0, 0.49, 1.70], color: chrome, radius: 0.035), "bumper-rear"))
        addCabin(
            to: car, baseWidth: 1.47, roofWidth: 1.30,
            baseRange: [-0.70, 1.09], roofRange: [-0.44, 0.74],
            yRange: [0.825, 1.38], roofColor: cream)

        car.addChild(CityArt.box([0.84, 0.25, 0.035], at: [0, 0.68, -1.715], color: 0x252A2B))
        for y: Float in [0.60, 0.655, 0.71, 0.765] {
            car.addChild(CityArt.box([0.78, 0.02, 0.018], at: [0, y, -1.743], color: chrome))
        }
        car.addChild(CityArt.box([0.36, 0.10, 0.03], at: [0, 0.66, 1.72], color: 0xE6E0C9))

        for side: Float in [-1, 1] {
            car.addChild(
                disc(
                    radius: 0.129, thickness: 0.042, at: [side * 0.57, 0.68, -1.717],
                    color: chrome, orientation: lightOrientation))
            car.addChild(
                VehicleDamageArt.tag(disc(
                    radius: 0.104, thickness: 0.028, at: [side * 0.57, 0.68, -1.742],
                    color: 0xFFF1BF, orientation: lightOrientation, glow: true), "lamp-front"))
            car.addChild(
                CityArt.box(
                    [0.12, 0.078, 0.032], at: [side * 0.735, 0.62, -1.706],
                    color: 0xF2A852, glow: true))
            car.addChild(VehicleDamageArt.tag(CityArt.box([0.18, 0.15, 0.042], at: [side * 0.64, 0.65, 1.708], color: tailLamp), "lamp-rear"))
            car.addChild(VehicleDamageArt.tag(CityArt.box([0.18, 0.047, 0.042], at: [side * 0.64, 0.748, 1.708], color: 0xEDAC53), "lamp-rear"))
            car.addChild(CityArt.box([0.028, 0.037, 2.31], at: [side * 0.812, 0.70, 0], color: chrome))
        }

        VehicleDamageArt.addScuffs(to: car, x: 0.815, y: 0.62)
        addSideDetails(to: car, halfWidth: 0.816, beltY: 0.76, paint: paint)
        addWheels(to: car, radius: 0.31, width: 0.19, offset: 0.765, wheelbase: 1.045, hub: chrome)
        return car
    }

    private static func addSideDetails(to car: Entity, halfWidth: Float, beltY: Float, paint: UInt32) {
        for side: Float in [-1,1] {
            for z: Float in [-0.12,0.70] {
                car.addChild(CityArt.roundedBox([0.021,0.037,0.15], at: [side * (halfWidth + 0.012),beltY,z], color: chrome, radius:0.009))
                car.addChild(CityArt.box([0.006,0.22,0.014], at: [side * (halfWidth + 0.003),beltY-0.13,z+0.11], color: 0x39434A))
            }
            car.addChild(CityArt.box([0.008,0.029,1.25], at:[side*(halfWidth+0.004),beltY-0.28,0.25],color:paint))
        }
    }

    private static func addCabin(
        to car: Entity, baseWidth: Float, roofWidth: Float,
        baseRange: SIMD2<Float>, roofRange: SIMD2<Float>, yRange: SIMD2<Float>, roofColor: UInt32
    ) {
        let low = baseWidth / 2
        let high = roofWidth / 2
        let frontBottomLeft = SIMD3<Float>(-low, yRange.x, baseRange.x)
        let frontBottomRight = SIMD3<Float>(low, yRange.x, baseRange.x)
        let rearBottomLeft = SIMD3<Float>(-low, yRange.x, baseRange.y)
        let rearBottomRight = SIMD3<Float>(low, yRange.x, baseRange.y)
        let frontTopLeft = SIMD3<Float>(-high, yRange.y, roofRange.x)
        let frontTopRight = SIMD3<Float>(high, yRange.y, roofRange.x)
        let rearTopLeft = SIMD3<Float>(-high, yRange.y, roofRange.y)
        let rearTopRight = SIMD3<Float>(high, yRange.y, roofRange.y)
        let faces = [
            [frontBottomRight, frontBottomLeft, frontTopLeft, frontTopRight],
            [rearBottomLeft, rearBottomRight, rearTopRight, rearTopLeft],
            [frontBottomLeft, rearBottomLeft, rearTopLeft, frontTopLeft],
            [rearBottomRight, frontBottomRight, frontTopRight, rearTopRight],
        ]

        var normals: [SIMD3<Float>] = []
        var indices: [UInt32] = []
        for (index, face) in faces.enumerated() {
            let normal = simd_normalize(simd_cross(face[1] - face[0], face[2] - face[0]))
            normals.append(contentsOf: repeatElement(normal, count: 4))
            let start = UInt32(index * 4)
            indices.append(contentsOf: [start, start + 1, start + 2, start, start + 2, start + 3])
        }
        var descriptor = MeshDescriptor()
        descriptor.positions = MeshBuffers.Positions(faces.flatMap { $0 })
        descriptor.normals = MeshBuffers.Normals(normals)
        descriptor.primitives = .triangles(indices)
        if let resource = try? MeshResource.generate(from: [descriptor]) {
            let glass = SimpleMaterial(color: CityArt.color(windshield), roughness: 0.32, isMetallic: false)
            car.addChild(VehicleDamageArt.tag(ModelEntity(mesh: resource, materials: [glass]), "glass-cabin"))
            VehicleDamageArt.addCracks(to: car, lowerLeft: frontBottomLeft, lowerRight: frontBottomRight,
                upperLeft: frontTopLeft, upperRight: frontTopRight)
        }

        let roofLength = roofRange.y - roofRange.x
        let roofMidpoint = (roofRange.x + roofRange.y) / 2
        car.addChild(
            CityArt.roundedBox(
                [roofWidth + 0.08, 0.105, roofLength + 0.10], at: [0, yRange.y + 0.016, roofMidpoint],
                color: roofColor, radius: 0.047))

        let pillarHeight = yRange.y - yRange.x
        let pillarSlope = atan2(low - high, pillarHeight)
        for side: Float in [-1, 1] {
            let pillar = CityArt.box(
                [0.046, pillarHeight, 0.078], at: [side * ((low + high) / 2), (yRange.x + yRange.y) / 2, 0.34],
                color: roofColor)
            pillar.orientation = simd_quatf(angle: side * pillarSlope, axis: [0, 0, 1])
            car.addChild(pillar)
        }
    }

    // Nested yaw/spin pivots preserve the original tire footprint. Spokes
    // and contrasting hub geometry make rotation visible at driving speeds.
    static func addWheels(
        to car: Entity, radius: Float, width: Float, offset: Float, wheelbase: Float, hub: UInt32
    ) {
        let tireMaterial = SimpleMaterial(color: CityArt.color(rubber), roughness: 0.91, isMetallic: false)
        let hubMaterial = SimpleMaterial(color: CityArt.color(hub), roughness: 0.38, isMetallic: true)
        let rimDark = SimpleMaterial(color: CityArt.color(0x3C454B), roughness: 0.66, isMetallic: true)

        for (sideIndex, side) in [Float(-1), Float(1)].enumerated() {
            for (axleIndex, axle) in [-wheelbase, wheelbase].enumerated() {
                let steering = Entity()
                steering.name = "street-wheel-\(sideIndex)-\(axleIndex)"
                steering.position = [side * offset, radius + 0.006, axle]
                let spin = Entity()
                spin.name = "street-wheel-spin"
                let tire = ModelEntity(mesh: cylinderMesh, materials: [tireMaterial])
                tire.scale = [radius, width, radius]
                tire.orientation = wheelOrientation
                spin.addChild(tire)

                let rimRadius = radius * 0.63
                let rim = ModelEntity(mesh: cylinderMesh, materials: [hubMaterial])
                rim.scale = [rimRadius, 0.034, rimRadius]
                rim.position.x = side * (width / 2 + 0.004)
                rim.orientation = wheelOrientation
                spin.addChild(rim)
                let inset = ModelEntity(mesh: cylinderMesh, materials: [rimDark])
                inset.scale = [rimRadius * 0.84, 0.018, rimRadius * 0.84]
                inset.position.x = side * (width / 2 + 0.024)
                inset.orientation = wheelOrientation
                spin.addChild(inset)
                for spoke in 0..<5 {
                    let angle = Float(spoke) * 2 * .pi / 5
                    let bar = ModelEntity(mesh: .generateBox(size: [0.025, rimRadius * 0.70, rimRadius * 0.20]), materials: [hubMaterial])
                    bar.position = [side * (width / 2 + 0.038), cos(angle) * rimRadius * 0.43, sin(angle) * rimRadius * 0.43]
                    bar.orientation = simd_quatf(angle: angle, axis: [1,0,0])
                    spin.addChild(bar)
                }
                let cap = ModelEntity(mesh: cylinderMesh, materials: [hubMaterial])
                cap.scale = [rimRadius * 0.24, 0.03, rimRadius * 0.24]
                cap.position.x = side * (width / 2 + 0.045)
                cap.orientation = wheelOrientation
                spin.addChild(cap)
                steering.addChild(spin)
                car.addChild(steering)
            }
        }
    }

    private static func disc(
        radius: Float, thickness: Float, at position: SIMD3<Float>, color: UInt32,
        orientation: simd_quatf, glow: Bool = false
    ) -> ModelEntity {
        let material: any Material
        if glow {
            material = UnlitMaterial(color: CityArt.color(color))
        } else {
            material = SimpleMaterial(color: CityArt.color(color), roughness: 0.63, isMetallic: false)
        }
        let entity = ModelEntity(mesh: cylinderMesh, materials: [material])
        entity.scale = [radius, thickness, radius]
        entity.position = position
        entity.orientation = orientation
        return entity
    }

    // A unit cylinder along Y. Separate cap vertices keep the cap edges sharp.
    private static func makeCylinder() -> MeshResource {
        let segments = 24
        let bottomCenter = UInt32(segments * 4)
        let topCenter = bottomCenter + 1
        var positions: [SIMD3<Float>] = []
        var normals: [SIMD3<Float>] = []
        var indices: [UInt32] = []
        for segment in 0..<segments {
            let angle = Float(segment) * 2 * .pi / Float(segments)
            let radial = SIMD3<Float>(cos(angle), 0, sin(angle))
            let bottom = SIMD3<Float>(radial.x, -0.5, radial.z)
            let top = SIMD3<Float>(radial.x, 0.5, radial.z)
            positions += [bottom, top, bottom, top]
            normals += [radial, radial, [0, -1, 0], [0, 1, 0]]

            let current = UInt32(segment * 4)
            let next = UInt32((segment + 1) % segments * 4)
            indices += [
                current, current + 1, next + 1, current, next + 1, next,
                bottomCenter, current + 2, next + 2,
                topCenter, next + 3, current + 3,
            ]
        }
        positions += [[0, -0.5, 0], [0, 0.5, 0]]
        normals += [[0, -1, 0], [0, 1, 0]]

        var descriptor = MeshDescriptor()
        descriptor.positions = MeshBuffers.Positions(positions)
        descriptor.normals = MeshBuffers.Normals(normals)
        descriptor.primitives = .triangles(indices)
        return (try? MeshResource.generate(from: [descriptor])) ?? .generateBox(size: [2, 1, 2])
    }
}
