import RealityKit

@MainActor
enum BentleyArt {
    static func makeCar() -> Entity {
        let car = Entity()
        let wheelCenters: [Float] = [-1.055, 1.045]
        let body = VehicleMesh.body(stations, wheelCenters: wheelCenters, wheelRadius: 0.315)
        car.addChild(VehicleDamageArt.tag(body.model(color: 0x287F70, roughness: 0.29), "paint"))

        let cabin = VehicleMesh.cabin([
            .init(z: -0.56, width: 0.75, sill: 0.68, roofWidth: 0.70, roof: 0.801),
            .init(z: -0.33, width: 0.73, sill: 0.67, roofWidth: 0.63, roof: 1.06),
            .init(z: -0.08, width: 0.72, sill: 0.66, roofWidth: 0.58, roof: 1.23),
            .init(z: 0.25, width: 0.72, sill: 0.67, roofWidth: 0.565, roof: 1.26),
            .init(z: 0.56, width: 0.71, sill: 0.68, roofWidth: 0.55, roof: 1.205),
            .init(z: 0.82, width: 0.68, sill: 0.69, roofWidth: 0.55, roof: 1.07),
            .init(z: 1.09, width: 0.63, sill: 0.70, roofWidth: 0.55, roof: 0.89),
            .init(z: 1.26, width: 0.56, sill: 0.70, roofWidth: 0.54, roof: 0.786),
        ])
        car.addChild(VehicleDamageArt.tag(cabin.model(color: 0x243B47, roughness: 0.20), "glass"))
        let roof = VehicleMesh.cabin([
            .init(z: -0.15, width: 0.582, sill: 1.162, roofWidth: 0.55, roof: 1.199),
            .init(z: 0.01, width: 0.586, sill: 1.220, roofWidth: 0.54, roof: 1.254),
            .init(z: 0.25, width: 0.586, sill: 1.237, roofWidth: 0.54, roof: 1.278),
            .init(z: 0.53, width: 0.56, sill: 1.195, roofWidth: 0.52, roof: 1.233),
            .init(z: 0.76, width: 0.545, sill: 1.087, roofWidth: 0.51, roof: 1.126),
        ])
        car.addChild(VehicleDamageArt.tag(roof.model(color: 0x319182, roughness: 0.26), "paint"))

        addFront(to: car)
        addRear(to: car)
        addWindowTrim(to: car)
        VehicleMesh.addWheels(to: car, axles: wheelCenters, track: 0.784, radius: 0.315, rimColor: 0xC9BFA7, animated: true)
        VehicleMesh.addShadow(to: car)
        return car
    }

    private static func addFront(to car: Entity) {
        var frame = VehicleMesh()
        var grille = VehicleMesh()
        var mesh = VehicleMesh()
        grilleShape(&frame, width: 0.365, bottom: 0.436, top: 0.757, depth: -1.746)
        grilleShape(&grille, width: 0.329, bottom: 0.465, top: 0.727, depth: -1.751)
        for line in -2...2 {
            let y = 0.592 + Float(line) * 0.038
            for crossing in -3...3 {
                let x = Float(crossing) * 0.084
                mesh.quad(
                    [x, y - 0.016, -1.754], [x + 0.032, y, -1.754],
                    [x, y + 0.016, -1.754], [x - 0.032, y, -1.754],
                    facing: [0, 0, -1]
                )
            }
        }
        car.addChild(frame.model(color: 0xC4CCD0, roughness: 0.27, metallic: true))
        car.addChild(grille.model(color: 0x19252A))
        car.addChild(mesh.model(color: 0x60757B, roughness: 0.4, metallic: true))

        var housings = VehicleMesh()
        var lamps = VehicleMesh()
        for side: Float in [-1, 1] {
            housings.disk(center: [side * 0.515, 0.611, -1.750], radiusX: 0.109, radiusY: 0.097, front: true)
            housings.disk(center: [side * 0.702, 0.584, -1.748], radiusX: 0.076, radiusY: 0.069, front: true)
            lamps.disk(center: [side * 0.515, 0.611, -1.754], radiusX: 0.081, radiusY: 0.071, front: true)
            lamps.disk(center: [side * 0.702, 0.584, -1.752], radiusX: 0.055, radiusY: 0.050, front: true)
        }
        car.addChild(housings.model(color: 0x879AA4, roughness: 0.28, metallic: true))
        car.addChild(VehicleDamageArt.tag(lamps.model(color: 0xF6F3E5, glow: true), "lamp-front"))
        car.addChild(CityArt.box([1.37, 0.079, 0.065], at: [0, 0.357, -1.729], color: 0x1A262E))
        car.addChild(CityArt.box([0.20, 0.014, 0.09], at: [0, 0.776, -1.69], color: 0xDBD4C1))
    }

    private static func grilleShape(
        _ shape: inout VehicleMesh, width: Float, bottom: Float, top: Float, depth: Float
    ) {
        let lower = bottom + 0.056
        let upper = top - 0.036
        let lowerWidth = width * 0.78
        let upperWidth = width * 0.88
        shape.quad(
            [-lowerWidth, bottom, depth], [lowerWidth, bottom, depth],
            [width, lower, depth], [-width, lower, depth], facing: [0, 0, -1]
        )
        shape.quad(
            [-width, lower, depth], [width, lower, depth],
            [width, upper, depth], [-width, upper, depth], facing: [0, 0, -1]
        )
        shape.quad(
            [-width, upper, depth], [width, upper, depth],
            [upperWidth, top, depth], [-upperWidth, top, depth], facing: [0, 0, -1]
        )
    }

    private static func addRear(to car: Entity) {
        var housings = VehicleMesh()
        var brakeLights = VehicleMesh()
        var amber = VehicleMesh()
        for side: Float in [-1, 1] {
            housings.disk(center: [side * 0.583, 0.605, 1.751], radiusX: 0.165, radiusY: 0.076)
            brakeLights.disk(center: [side * 0.583, 0.605, 1.754], radiusX: 0.142, radiusY: 0.056)
            amber.disk(center: [side * 0.583, 0.619, 1.756], radiusX: 0.080, radiusY: 0.012)
            housings.disk(center: [side * 0.584, 0.351, 1.777], radiusX: 0.087, radiusY: 0.044)
        }
        car.addChild(CityArt.box([1.41, 0.084, 0.070], at: [0, 0.348, 1.739], color: 0x18282B))
        car.addChild(housings.model(color: 0x9AA6A8, roughness: 0.28, metallic: true))
        car.addChild(VehicleDamageArt.tag(brakeLights.model(color: 0xD33949, glow: true), "lamp-rear"))
        car.addChild(VehicleDamageArt.tag(amber.model(color: 0xFFE1BD, glow: true), "lamp-rear"))
        car.addChild(CityArt.box([0.305, 0.096, 0.017], at: [0, 0.506, 1.745], color: 0xA3B2B1))
    }

    private static func addWindowTrim(to car: Entity) {
        var trim = VehicleMesh()
        for side: Float in [-1, 1] {
            trim.quad(
                [side * 0.741, 0.742, -0.51], [side * 0.740, 0.758, -0.49],
                [side * 0.724, 0.755, 0.30], [side * 0.727, 0.735, 0.30],
                facing: [side, 0, 0]
            )
            trim.quad(
                [side * 0.727, 0.735, 0.30], [side * 0.724, 0.755, 0.30],
                [side * 0.640, 0.789, 1.10], [side * 0.643, 0.773, 1.10],
                facing: [side, 0, 0]
            )
        }
        car.addChild(trim.model(color: 0xB3C8C5, roughness: 0.29, metallic: true))
    }

    private static let stations: [VehicleMesh.BodyStation] = [
        .init(z: -1.74, width: 0.78, shoulder: 0.663, crown: 0.753),
        .init(z: -1.56, width: 0.86, shoulder: 0.687, crown: 0.769),
        .init(z: -1.32, width: 0.91, shoulder: 0.728, crown: 0.776),
        .init(z: -1.04, width: 0.927, shoulder: 0.757, crown: 0.786),
        .init(z: -0.77, width: 0.901, shoulder: 0.733, crown: 0.787),
        .init(z: -0.49, width: 0.866, shoulder: 0.702, crown: 0.774),
        .init(z: -0.19, width: 0.850, shoulder: 0.690, crown: 0.756),
        .init(z: 0.19, width: 0.850, shoulder: 0.696, crown: 0.755),
        .init(z: 0.46, width: 0.881, shoulder: 0.723, crown: 0.779),
        .init(z: 0.76, width: 0.922, shoulder: 0.765, crown: 0.810),
        .init(z: 1.06, width: 0.937, shoulder: 0.787, crown: 0.817),
        .init(z: 1.32, width: 0.914, shoulder: 0.754, crown: 0.785),
        .init(z: 1.55, width: 0.869, shoulder: 0.699, crown: 0.750),
        .init(z: 1.74, width: 0.790, shoulder: 0.639, crown: 0.683),
    ]
}
