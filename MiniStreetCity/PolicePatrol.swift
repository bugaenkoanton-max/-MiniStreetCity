import Foundation
import GameCore
import RealityKit
import simd

@MainActor
final class PolicePatrol {
    let root = Entity()

    private struct Route {
        let start: SIMD2<Float>
        let direction: SIMD2<Float>
        let length: Float

        func position(at distance: Float) -> SIMD2<Float> {
            start + direction * distance
        }

        func offset(to point: SIMD2<Float>, from distance: Float) -> (ahead: Float, sideways: Float) {
            let offset = point - position(at: distance)
            let right = SIMD2(-direction.y, direction.x)
            return (simd_dot(offset, direction), abs(simd_dot(offset, right)))
        }
    }

    private let routes: [Route]
    private let blueLight = CityArt.box([0.44, 0.09, 0.23], at: [-0.29, 1.51, 0], color: 0x51B9FF, glow: true)
    private let redLight = CityArt.box([0.44, 0.09, 0.23], at: [0.29, 1.51, 0], color: 0xFF4568, glow: true)
    private var nextRoute = 0
    private var activeRoute: Route?
    private var distance: Float = 0
    private var speed: Float = 0
    private var wait: Float = 1.8
    private var flashClock: Float = 0
    private var stalledFor: Float = 0
    private static let wheelRadius: Float = 0.36
    private var wheelRoll: Float = 0
    private var wheelPivots: [Entity] = []

    init(layout: CityLayout = .downtown) {
        let extent = layout.halfExtent - 2.3
        let lane = layout.roadWidth * 0.27
        routes = layout.roadCenters.sorted { abs($0) < abs($1) }.flatMap { center -> [Route] in
            let vertical = SIMD2<Float>(center, 0)
            let horizontal = SIMD2<Float>(0, center)
            let paths: [(center: SIMD2<Float>, direction: SIMD2<Float>)] = [
                (vertical, [0, 1]), (horizontal, [1, 0]),
                (vertical, [0, -1]), (horizontal, [-1, 0]),
            ]
            return paths.map { path in
                let right = SIMD2(-path.direction.y, path.direction.x)
                let start = path.center + right * lane - path.direction * extent
                return Route(start: start, direction: path.direction, length: 2 * extent)
            }
        }
        makeCar()
        root.name = "Police patrol"
        reset()
    }

    func reset() {
        nextRoute = 0
        activeRoute = nil
        distance = 0
        speed = 0
        wait = 1.8
        flashClock = 0
        stalledFor = 0
        resetWheels()
        root.isEnabled = false
    }

    func update(delta: Float, heroPosition: SIMD2<Float>, parkedCars: [SIMD2<Float>]) {
        guard delta.isFinite, delta > 0 else { return }
        let step = min(delta, 0.10)
        guard let route = activeRoute else {
            wait -= step
            if wait <= 0 {
                beginPass(heroPosition: heroPosition, parkedCars: parkedCars)
            }
            return
        }

        let hero = route.offset(to: heroPosition, from: distance)
        var clearance = route.length - distance
        if hero.sideways < 1.55, hero.ahead > -1.7 {
            clearance = min(clearance, hero.ahead - 2.7)
        }
        for car in parkedCars {
            let offset = route.offset(to: car, from: distance)
            if offset.sideways < 2.75, offset.ahead > -2.1 {
                clearance = min(clearance, offset.ahead - 4.4)
            }
        }

        let available = max(0, clearance)
        let targetSpeed = min(11.2, available * 2.8)
        let speedChange = max(-19 * step, min(targetSpeed - speed, 8 * step))
        speed += speedChange
        let previousDistance = distance
        distance += min(available, speed * step)
        rollWheels(by: distance - previousDistance)
        place(at: route.position(at: distance))
        stalledFor = available < 0.4 && speed < 0.9 ? stalledFor + step : 0

        flashClock = (flashClock + step).truncatingRemainder(dividingBy: 0.76)
        let blueIsOn = flashClock < 0.24
        let redIsOn = flashClock >= 0.38 && flashClock < 0.62
        if blueLight.isEnabled != blueIsOn { blueLight.isEnabled = blueIsOn }
        if redLight.isEnabled != redIsOn { redLight.isEnabled = redIsOn }

        if route.length - distance <= 0.10 || stalledFor >= 8 {
            root.isEnabled = false
            activeRoute = nil
            wait = 9
        }
    }

    private func beginPass(heroPosition: SIMD2<Float>, parkedCars: [SIMD2<Float>]) {
        for offset in routes.indices {
            let index = (nextRoute + offset) % routes.count
            let candidate = routes[index]
            guard simd_distance(heroPosition, candidate.start) > 8 else { continue }
            let routeBlocked = parkedCars.contains { position in
                let car = candidate.offset(to: position, from: 0)
                return car.sideways < 2.75 && car.ahead > -4.4 && car.ahead < candidate.length + 4.4
            }
            guard !routeBlocked else { continue }

            nextRoute = (index + 1) % routes.count
            activeRoute = candidate
            distance = 0
            speed = 0
            flashClock = 0
            stalledFor = 0
            resetWheels()
            blueLight.isEnabled = true
            redLight.isEnabled = false
            let yaw = atan2(candidate.direction.x, -candidate.direction.y)
            root.orientation = simd_quatf(angle: -yaw, axis: [0, 1, 0])
            place(at: candidate.start)
            root.isEnabled = true
            return
        }
        wait = 2
    }

    private func place(at position: SIMD2<Float>) {
        root.position = [position.x, 0, position.y]
    }

    private func rollWheels(by travel: Float) {
        guard travel != 0 else { return }
        wheelRoll = (wheelRoll - travel / Self.wheelRadius).truncatingRemainder(dividingBy: 2 * .pi)
        let rotation = simd_quatf(angle: wheelRoll, axis: [1, 0, 0])
        for pivot in wheelPivots { pivot.orientation = rotation }
    }

    private func resetWheels() {
        guard wheelRoll != 0 else { return }
        wheelRoll = 0
        let rotation = simd_quatf(angle: 0, axis: [1, 0, 0])
        for pivot in wheelPivots { pivot.orientation = rotation }
    }

    private func makeCar() {
        let white: UInt32 = 0xDCEAFB
        let blue: UInt32 = 0x184880
        let glass: UInt32 = 0x203B56
        let dark: UInt32 = 0x19273A

        let shadow = CityArt.groundMarker(radius: 1, color: 0x142134)
        shadow.scale = [1.16, 0.014, 1.88]
        shadow.position.y = 0.024
        root.addChild(shadow)
        root.addChild(CityArt.roundedBox([1.84, 0.49, 3.58], at: [0, 0.59, 0], color: white, radius: 0.15))
        root.addChild(CityArt.roundedBox([1.79, 0.18, 3.64], at: [0, 0.35, 0], color: dark, radius: 0.065))
        root.addChild(CityArt.roundedBox([1.43, 0.51, 1.73], at: [0, 1.02, 0.17], color: glass, radius: 0.19))
        root.addChild(CityArt.roundedBox([1.49, 0.13, 1.57], at: [0, 1.31, 0.19], color: white, radius: 0.06))
        root.addChild(CityArt.roundedBox([1.60, 0.045, 0.87], at: [0, 0.82, -1.20], color: blue, radius: 0.02))
        root.addChild(CityArt.box([1.14, 0.085, 0.30], at: [0, 1.405, 0], color: dark))
        root.addChild(CityArt.box([0.44, 0.075, 0.23], at: [-0.29, 1.465, 0], color: 0x255186))
        root.addChild(CityArt.box([0.44, 0.075, 0.23], at: [0.29, 1.465, 0], color: 0x9B294A))
        root.addChild(blueLight)
        root.addChild(redLight)

        let wheelTemplate = VehicleMesh.wheel(radius: Self.wheelRadius, rimColor: 0x8FADC9, tireColor: dark)
        for side: Float in [-1, 1] {
            root.addChild(CityArt.box([0.034, 0.22, 2.35], at: [side * 0.928, 0.65, 0.12], color: blue))
            root.addChild(CityArt.box([0.039, 0.043, 1.64], at: [side * 0.938, 0.61, 0.12], color: white))
            root.addChild(CityArt.box([0.36, 0.14, 0.06], at: [side * 0.58, 0.65, -1.81], color: 0xEAF6FF, glow: true))
            root.addChild(CityArt.box([0.35, 0.14, 0.06], at: [side * 0.58, 0.62, 1.81], color: 0xED4157, glow: true))
            for axle: Float in [-1.11, 1.12] {
                let pivot = Entity()
                pivot.position = [side * 0.87, 0.34, axle]
                let wheel = wheelTemplate.clone(recursive: true)
                wheel.scale.x = 1.55
                if side < 0 { wheel.orientation = simd_quatf(angle: .pi, axis: [0, 1, 0]) }
                pivot.addChild(wheel)
                root.addChild(pivot)
                wheelPivots.append(pivot)
            }
        }
    }
}
