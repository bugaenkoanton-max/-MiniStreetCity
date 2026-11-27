import Foundation
import GameCore
import RealityKit
import simd

@MainActor
final class CityScene {
    private let root = AnchorEntity(world: SIMD3<Float>.zero)
    private let camera = PerspectiveCamera()
    private let actor = Figure(robot: false)
    private let car = Entity()
    private let layout: CityLayout
    private var robots: [Int: Figure] = [:]
    private var money: [Int: Entity] = [:]
    private var effects: [ShotEffect] = []
    private var time: Float = 0
    private var walkPhase: Float = 0
    private var lastPlayerPosition: SIMD2<Float>?
    private var cameraFocus: SIMD2<Float>?

    private struct ShotEffect {
        let entity: Entity
        var remaining: Float
    }

    init(view: ARView, layout: CityLayout) {
        self.layout = layout
        view.environment.background = .color(CityArt.color(0x192B46))
        view.renderOptions = [.disableMotionBlur, .disableDepthOfField]

        let light = DirectionalLight()
        light.light.intensity = 2800
        light.look(at: [0, 0, 0], from: [5, 9, 3], relativeTo: nil)
        root.addChild(light)
        let fill = DirectionalLight()
        fill.light.intensity = 900
        fill.look(at: [0, 0, 0], from: [-5, 3, -4], relativeTo: nil)
        root.addChild(fill)

        root.addChild(CityArt.city(layout))
        root.addChild(actor.root)
        buildCar()
        root.addChild(car)
        root.addChild(camera)
        view.scene.addAnchor(root)
    }

    func draw(_ game: GameState, yaw: Float, pitch: Float, delta: Float) {
        time += delta
        let traveled = lastPlayerPosition.map { simd_length(game.player.position - $0) } ?? 0
        walkPhase += traveled * 8
        lastPlayerPosition = game.player.position
        let walking = traveled > 0.001
        actor.pose(phase: walkPhase, stride: walking ? 0.52 : 0, lift: 0)
        actor.root.isEnabled = !game.isDriving
        actor.root.position = world(game.player.position)
        actor.root.orientation = orientation(game.player.yaw)
        car.position = world(game.car.position)
        car.orientation = orientation(game.car.yaw)

        let surviving = Set(game.enemies.map(\.id))
        for id in robots.keys.filter({ !surviving.contains($0) }) {
            robots.removeValue(forKey: id)?.root.removeFromParent()
        }
        for enemy in game.enemies {
            let figure = robots[enemy.id] ?? addRobot(id: enemy.id)
            let phase = time * 5 + Float(enemy.id) * 1.28
            figure.root.position = world(enemy.position)
            figure.root.orientation = orientation(enemy.yaw)
            figure.pose(phase: phase, stride: 0.23, lift: sin(phase * 0.7) * 0.045)
        }

        let available = Set(game.pickups.map(\.id))
        for id in money.keys.filter({ !available.contains($0) }) {
            money.removeValue(forKey: id)?.removeFromParent()
        }
        for pickup in game.pickups {
            let entity = money[pickup.id] ?? addMoney(id: pickup.id)
            entity.position = world(pickup.position, y: 0.82 + sin(time * 3 + Float(pickup.id)) * 0.20)
            entity.orientation = orientation(time * 1.9 + Float(pickup.id))
        }

        for index in effects.indices {
            effects[index].remaining -= delta
        }
        effects.removeAll { effect in
            guard effect.remaining <= 0 else { return false }
            effect.entity.removeFromParent()
            return true
        }

        moveCamera(focus: game.isDriving ? game.car.position : game.player.position,
                   yaw: yaw, pitch: pitch, driving: game.isDriving, delta: delta)
    }

    func show(_ events: [GameEvent]) {
        for event in events {
            guard case let .shot(origin, end, hitEnemy) = event else { continue }
            let start = world(origin, y: 1.32)
            let finish = world(end, y: 1.32)
            let length = simd_length(finish - start)
            if length > 0.03 {
                let beam = CityArt.box([0.038, 0.038, length], at: .zero,
                                       color: hitEnemy ? 0xFFCF81 : 0x76F9D8, glow: true)
                beam.look(at: finish, from: (start + finish) * 0.5, relativeTo: root)
                addEffect(beam, for: 0.085)
            }
            let muzzle = CityArt.box([0.14, 0.14, 0.14], at: start, color: 0xE1FFF2, glow: true)
            addEffect(muzzle, for: 0.095)
            if hitEnemy {
                let impact = CityArt.box([0.33, 0.33, 0.33], at: finish, color: 0xFFC47C, glow: true)
                impact.orientation = orientation(time * 7)
                addEffect(impact, for: 0.15)
            }
        }
    }

    func reset() {
        robots.values.forEach { $0.root.removeFromParent() }
        money.values.forEach { $0.removeFromParent() }
        effects.forEach { $0.entity.removeFromParent() }
        robots.removeAll()
        money.removeAll()
        effects.removeAll()
        lastPlayerPosition = nil
        cameraFocus = nil
        walkPhase = 0
        time = 0
    }

    private func moveCamera(focus: SIMD2<Float>, yaw: Float, pitch: Float, driving: Bool, delta: Float) {
        let smoothed = cameraFocus.map { $0 + (focus - $0) * min(1, delta * 12) } ?? focus
        cameraFocus = smoothed
        let back = SIMD2<Float>(-sin(yaw), cos(yaw))
        let distance: Float = driving ? 8.1 : 5.5
        let horizontalDistance = distance * cos(pitch)
        let clear = layout.clearDistance(from: smoothed, direction: back, maximum: horizontalDistance, padding: 0.24)
        let height: Float = driving ? 1.25 : 1.42
        let raised = height + distance * sin(pitch)
        let eye = world(smoothed + back * clear, y: raised)
        let target = world(smoothed - back * (driving ? 3 : 6), y: driving ? 0.85 : 0.30)
        camera.look(at: target, from: eye, relativeTo: root)
    }

    private func addEffect(_ entity: Entity, for duration: Float) {
        root.addChild(entity)
        effects.append(ShotEffect(entity: entity, remaining: duration))
    }

    private func addRobot(id: Int) -> Figure {
        let figure = Figure(robot: true)
        robots[id] = figure
        root.addChild(figure.root)
        return figure
    }

    private func addMoney(id: Int) -> Entity {
        let token = Entity()
        let panel = CityArt.box([0.72, 0.38, 0.115], at: .zero, color: 0x45CBA3, glow: true)
        token.addChild(panel)
        let inset = CityArt.box([0.58, 0.26, 0.119], at: .zero, color: 0x185054, glow: true)
        token.addChild(inset)
        let stripe = CityArt.box([0.15, 0.22, 0.132], at: .zero, color: 0xC2FFAE, glow: true)
        token.addChild(stripe)
        money[id] = token
        root.addChild(token)
        return token
    }

    private func buildCar() {
        let underglow = CityArt.groundMarker(radius: 1, color: 0x25394C)
        underglow.scale = [1.24, 0.016, 1.90]
        underglow.position.y = 0.022
        car.addChild(underglow)

        car.addChild(CityArt.box([1.83, 0.46, 3.45], at: [0, 0.58, 0], color: 0xDC724F))
        car.addChild(CityArt.box([1.72, 0.17, 3.50], at: [0, 0.32, 0], color: 0x263348))
        car.addChild(CityArt.box([1.39, 0.49, 1.78], at: [0, 1.01, 0.27], color: 0x263D57))
        car.addChild(CityArt.box([1.46, 0.12, 1.55], at: [0, 1.29, 0.32], color: 0xEB8660))
        car.addChild(CityArt.box([0.20, 0.013, 0.94], at: [0, 0.819, -1.15], color: 0xF6CC94, glow: true))
        for side: Float in [-1, 1] {
            car.addChild(CityArt.box([0.32, 0.15, 0.06], at: [side * 0.59, 0.64, -1.746], color: 0xFAE7BC, glow: true))
            car.addChild(CityArt.box([0.35, 0.13, 0.06], at: [side * 0.57, 0.57, 1.746], color: 0xFF6470, glow: true))
            car.addChild(CityArt.box([0.035, 0.07, 1.4], at: [side * 0.921, 0.57, -0.05], color: 0xF3B783, glow: true))
            for axle: Float in [-1.05, 1.03] {
                let tire = CityArt.sphere(radius: 0.39, color: 0x111827)
                tire.position = [side * 0.86, 0.37, axle]
                tire.scale.x = 0.56
                car.addChild(tire)
                let hub = CityArt.sphere(radius: 0.20, color: 0xA5BAC6)
                hub.position = [side * 1.05, 0.37, axle]
                hub.scale.x = 0.25
                car.addChild(hub)
            }
        }
    }

    private func orientation(_ yaw: Float) -> simd_quatf {
        simd_quatf(angle: -yaw, axis: [0, 1, 0])
    }

    private func world(_ p: SIMD2<Float>, y: Float = 0) -> SIMD3<Float> {
        [p.x, y, p.y]
    }
}

@MainActor
private final class Figure {
    let root = Entity()
    private let torso = Entity()
    private var legs: [Entity] = []

    init(robot: Bool) {
        let jacket: UInt32 = robot ? 0xB85263 : 0x398B96
        let detail: UInt32 = robot ? 0xF98969 : 0xA0FFD7
        let dark: UInt32 = robot ? 0x3A3047 : 0x263851
        let shadow = CityArt.groundMarker(radius: 0.48, color: 0x0F1C2D)
        shadow.position.y = 0.022
        root.addChild(shadow)
        root.addChild(torso)

        torso.addChild(CityArt.box([0.60, 0.61, 0.35], at: [0, 1.11, 0], color: jacket))
        torso.addChild(CityArt.box([0.33, 0.073, 0.03], at: [0, 1.20, 0.19], color: detail, glow: true))
        torso.addChild(CityArt.box([0.43, 0.39, 0.40], at: [0, 1.62, 0], color: robot ? 0x81667B : 0x30445D))
        torso.addChild(CityArt.box([0.36, 0.086, 0.018], at: [0, 1.635, -0.206], color: detail, glow: true))
        torso.addChild(CityArt.box([0.37, 0.115, 0.24], at: [0, 1.31, 0.23], color: dark))

        for side: Float in [-1, 1] {
            torso.addChild(CityArt.box([0.19, 0.44, 0.24], at: [side * 0.39, 1.12, -0.02], color: jacket))
            let hand = CityArt.box([0.17, 0.16, 0.18], at: [side * 0.39, 0.83, -0.06], color: dark)
            torso.addChild(hand)
            let leg = Entity()
            leg.position = [side * 0.16, 0.86, 0]
            leg.addChild(CityArt.box([0.24, 0.63, 0.26], at: [0, -0.35, 0], color: dark))
            leg.addChild(CityArt.box([0.25, 0.16, 0.38], at: [0, -0.72, -0.075], color: jacket))
            torso.addChild(leg)
            legs.append(leg)
        }
    }

    func pose(phase: Float, stride: Float, lift: Float) {
        let step = sin(phase) * stride
        torso.position.y = lift + abs(step) * 0.12
        legs[0].orientation = simd_quatf(angle: step, axis: [1, 0, 0])
        legs[1].orientation = simd_quatf(angle: -step, axis: [1, 0, 0])
    }
}
