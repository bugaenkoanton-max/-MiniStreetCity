import CoreGraphics
import Foundation
import GameCore
import RealityKit
import simd

@MainActor
final class CityScene {
    private let root = AnchorEntity(world: SIMD3<Float>.zero)
    private let camera = PerspectiveCamera()
    private let actor = Figure(kind: .player)
    private let car = Entity()
    private let patrol: PolicePatrol
    private var vehicles: [VehicleID: Entity] = [:]
    private var companions: [CompanionID: Figure] = [:]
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
        patrol = PolicePatrol(layout: layout)
        view.environment.background = .color(CityArt.color(0x9EBAD0))
        view.renderOptions = [.disableMotionBlur, .disableDepthOfField]

        // One shadow-casting sun and weaker fill lights retain contrast without
        // multiplying the cost of shadow rendering on mobile devices.
        addDaylight(from: [-9, 13, 7], intensity: 4200, tint: 0xFFF1DB, castsShadows: true)
        addDaylight(from: [5, 7, -6], intensity: 950, tint: 0xD9E8FF)
        addDaylight(from: [3, 2, 7], intensity: 400, tint: 0xE9EEF5)

        root.addChild(CityArt.city(layout))
        root.addChild(CityLandmarks.make())
        root.addChild(actor.root)
        buildCar()
        vehicles = [
            .cityCar: car,
            .ferrari: FerrariArt.makeCar(),
            .gelandewagen: StreetCarArt.gelandewagen(),
            .lada: StreetCarArt.lada(),
            .zhiguli: StreetCarArt.zhiguli(),
            .bentley: BentleyArt.makeCar(),
        ]
        for (id, entity) in vehicles {
            if id == .gelandewagen || id == .lada || id == .zhiguli {
                let shadow = CityArt.groundMarker(radius: 1, color: 0x53636B)
                shadow.scale = [1.03, 0.017, 1.72]
                shadow.position.y = 0.028
                entity.addChild(shadow)
            }
            root.addChild(entity)
        }
        for id in CompanionID.allCases {
            let companion = Figure(kind: .companion(id))
            companions[id] = companion
            root.addChild(companion.root)
        }
        root.addChild(patrol.root)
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
        for (id, entity) in vehicles {
            let vehicle = game.vehicle(id)
            entity.position = world(vehicle.position)
            entity.orientation = orientation(vehicle.yaw)
        }
        patrol.update(
            delta: delta, heroPosition: game.player.position,
            parkedCars: VehicleID.allCases.map { game.vehicle($0).position }
        )
        for companion in game.companions {
            guard let figure = companions[companion.id] else { continue }
            figure.root.position = world(companion.position)
            figure.root.orientation = orientation(companion.yaw)
            let phase = time * 11 + (companion.id == .tolik ? 0 : 1.7)
            figure.pose(phase: phase, stride: companion.isMoving ? 0.61 : 0, lift: 0)
        }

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

        moveCamera(focus: game.player.position,
                   yaw: yaw, pitch: pitch, driving: game.isDriving, delta: delta)
    }

    func marker(for id: CompanionID, in view: ARView) -> CGPoint? {
        guard !view.bounds.isEmpty, let figure = companions[id] else { return nil }
        let head = figure.root.position + SIMD3(0, 1.93 + figure.bobHeight, 0)
        let cameraForward = camera.orientation.act([0, 0, -1])
        guard simd_dot(head - camera.position, cameraForward) > 0.25 else { return nil }
        let offset: SIMD2<Float> = [head.x - camera.position.x, head.z - camera.position.z]
        let distance = simd_length(offset)
        let eye: SIMD2<Float> = [camera.position.x, camera.position.z]
        guard distance <= 48,
              layout.clearDistance(from: eye, direction: offset, maximum: distance) >= distance - 0.12 else {
            return nil
        }
        return view.project(head)
    }

    private func addDaylight(
        from source: SIMD3<Float>, intensity: Float, tint: UInt32, castsShadows: Bool = false
    ) {
        let light = DirectionalLight()
        light.light.color = CityArt.color(tint)
        light.light.intensity = intensity
        if castsShadows {
            light.components.set(DirectionalLightComponent.Shadow(maximumDistance: 40, depthBias: 1))
        } else {
            light.components.remove(DirectionalLightComponent.Shadow.self)
        }
        light.look(at: .zero, from: source, relativeTo: nil)
        root.addChild(light)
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
        patrol.reset()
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
        let distance: Float = driving ? 8.1 : 6.4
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
        let figure = Figure(kind: .robot)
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
        let underglow = CityArt.groundMarker(radius: 1, color: 0x53636B)
        underglow.scale = [1.24, 0.016, 1.90]
        underglow.position.y = 0.022
        car.addChild(underglow)

        car.addChild(CityArt.roundedBox([1.83, 0.46, 3.45], at: [0, 0.58, 0], color: 0xDC874F, radius: 0.17))
        car.addChild(CityArt.box([1.72, 0.17, 3.50], at: [0, 0.32, 0], color: 0x263348))
        car.addChild(CityArt.roundedBox([1.39, 0.49, 1.78], at: [0, 1.01, 0.27], color: 0x395A72, radius: 0.13))
        car.addChild(CityArt.roundedBox([1.46, 0.12, 1.55], at: [0, 1.25, 0.32], color: 0xEB9660, radius: 0.055))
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
    enum Kind {
        case player
        case companion(CompanionID)
        case robot
    }

    let root = Entity()
    var bobHeight: Float { torso.position.y }
    private let torso = Entity()
    private var legs: [Entity] = []
    private var arms: [Entity] = []

    init(kind: Kind) {
        let shadow = CityArt.groundMarker(radius: 0.39, color: 0x53636B)
        shadow.position.y = 0.023
        root.addChild(shadow)
        root.addChild(torso)

        switch kind {
        case .player:
            addHuman(jacket: 0x198D7D, shirt: 0xDDFFF0, trousers: 0x304A64, skin: 0xE4B18F, hair: 0x806044, customHead: true)
        case .companion(.tolik):
            addHuman(jacket: 0xED9635, shirt: 0xFFF4D7, trousers: 0x4E596C, skin: 0xD4916D, hair: 0x4B302A)
        case .companion(.roma):
            addHuman(jacket: 0x528ED4, shirt: 0xDDEEFF, trousers: 0x304459, skin: 0xBA805D, hair: 0x2B262B)
        case .robot:
            addRobot()
        }
    }

    func pose(phase: Float, stride: Float, lift: Float) {
        let step = sin(phase) * stride
        torso.position.y = lift + abs(step) * 0.12
        legs[0].orientation = simd_quatf(angle: step, axis: [1, 0, 0])
        legs[1].orientation = simd_quatf(angle: -step, axis: [1, 0, 0])
        arms[0].orientation = simd_quatf(angle: -step * 0.75 - 0.08, axis: [1, 0, 0])
        arms[1].orientation = simd_quatf(angle: step * 0.75 - 0.08, axis: [1, 0, 0])
    }

    private func addHuman(jacket: UInt32, shirt: UInt32, trousers: UInt32, skin: UInt32, hair: UInt32, customHead: Bool = false) {
        part(torso, [0.44, 0.54, 0.27], [0, 1.12, 0], jacket, 0.13)
        part(torso, [0.36, 0.19, 0.26], [0, 0.88, 0], trousers, 0.09)
        part(torso, [0.18, 0.12, 0.06], [0, 1.32, -0.12], shirt, 0.028)
        part(torso, [0.14, 0.18, 0.14], [0, 1.43, 0], skin, 0.065)

        if customHead {
            addPlayerHead(skin: skin, hair: hair)
        } else {
            let head = CityArt.sphere(radius: 0.20, color: skin)
            head.position = [0, 1.61, 0]
            head.scale = [0.87, 1.09, 0.92]
            torso.addChild(head)
            let cap = CityArt.sphere(radius: 0.20, color: hair)
            cap.position = [0, 1.73, 0.035]
            cap.scale = [0.88, 0.48, 0.79]
            torso.addChild(cap)
        }

        for side: Float in [-1, 1] {
            if !customHead {
                part(torso, [0.033, 0.033, 0.023], [side * 0.072, 1.65, -0.164], 0x302D31, 0.01)
            }
            let arm = limb(at: [side * 0.23, 1.32, 0])
            arms.append(arm)
            part(arm, [0.145, 0.29, 0.16], [side * 0.048, -0.09, 0], jacket, 0.07)
            part(arm, [0.12, 0.22, 0.13], [side * 0.066, -0.285, -0.015], jacket, 0.059)
            part(arm, [0.11, 0.13, 0.11], [side * 0.068, -0.405, -0.032], skin, 0.05)

            let leg = limb(at: [side * 0.112, 0.88, 0])
            legs.append(leg)
            part(leg, [0.193, 0.47, 0.22], [0, -0.235, 0], trousers, 0.089)
            part(leg, [0.16, 0.38, 0.185], [0, -0.60, 0.012], trousers, 0.078)
            part(leg, [0.17, 0.12, 0.28], [0, -0.802, -0.048], 0xE7EFEC, 0.05)
        }
    }

    // Original stylized geometry for the main character only. Front is -Z.
    private func addPlayerHead(skin: UInt32, hair: UInt32) {
        func oval(_ center: SIMD3<Float>, _ halfSize: SIMD3<Float>, _ tint: UInt32,
                  tilt: Float = 0) {
            let entity = CityArt.sphere(radius: 0.20, color: tint)
            entity.position = center
            entity.scale = halfSize / 0.20
            entity.orientation = simd_quatf(angle: tilt, axis: [0, 0, 1])
            torso.addChild(entity)
        }

        oval([0, 1.616, 0], [0.153, 0.207, 0.171], skin)
        oval([0, 1.51, -0.022], [0.113, 0.094, 0.135], skin)
        oval([0, 1.605, -0.166], [0.027, 0.049, 0.036], skin)
        oval([0, 1.548, -0.164], [0.045, 0.008, 0.009], 0xA76D61)
        for side: Float in [-1, 1] {
            oval([side * 0.151, 1.61, 0.008], [0.028, 0.054, 0.035], skin)
            oval([side * 0.169, 1.613, -0.014], [0.010, 0.029, 0.014], 0xC98C76)
            oval([side * 0.063, 1.650, -0.151], [0.036, 0.022, 0.018], 0xF6F1E6)
            oval([side * 0.063, 1.650, -0.168], [0.016, 0.017, 0.006], 0x637E76)
            oval([side * 0.063, 1.650, -0.173], [0.007, 0.010, 0.004], 0x292A2D)
            oval([side * 0.060, 1.655, -0.177], [0.003, 0.003, 0.002], 0xF6F1E6)
            oval([side * 0.063, 1.694, -0.148], [0.043, 0.009, 0.012], 0x76523D,
                 tilt: side * 0.07)

            let x = side * 0.069
            let frame: UInt32 = 0x222326
            // Open black frames: eyes stay visible.
            part(torso, [0.105, 0.012, 0.018], [x, 1.684, -0.180], frame, 0.005)
            part(torso, [0.093, 0.011, 0.018], [x, 1.615, -0.180], frame, 0.005)
            for edge: Float in [-1, 1] {
                let rim = CityArt.roundedBox([0.012, 0.071, 0.018],
                    at: [x + edge * 0.048, 1.649, -0.180], color: frame, radius: 0.005)
                rim.orientation = simd_quatf(angle: -edge * 0.10, axis: [0, 0, 1])
                torso.addChild(rim)
            }
            part(torso, [0.013, 0.013, 0.174], [side * 0.132, 1.671, -0.079], frame, 0.005)
        }
        part(torso, [0.035, 0.011, 0.018], [0, 1.664, -0.183], 0x222326, 0.005)

        // Short sides and asymmetric layered swept hair.
        oval([0, 1.745, 0.045], [0.154, 0.096, 0.137], hair)
        oval([-0.132, 1.715, 0.022], [0.032, 0.069, 0.095], 0x74543B)
        oval([0.132, 1.715, 0.025], [0.032, 0.069, 0.095], 0x74543B)
        oval([0, 1.670, 0.115], [0.137, 0.101, 0.058], 0x74543B)
        oval([-0.038, 1.793, -0.035], [0.123, 0.059, 0.130], 0x987454, tilt: -0.23)
        oval([-0.062, 1.777, -0.079], [0.105, 0.041, 0.086], 0x8A6647, tilt: 0.31)
        oval([-0.025, 1.808, -0.060], [0.106, 0.031, 0.076], 0xA07B56, tilt: -0.16)
        oval([0.041, 1.782, -0.069], [0.094, 0.047, 0.087], 0x8C6847, tilt: -0.40)
        oval([0.087, 1.758, -0.070], [0.055, 0.051, 0.081], hair, tilt: 0.31)
    }

    private func addRobot() {
        part(torso, [0.60, 0.58, 0.35], [0, 1.11, 0], 0xB85263, 0.085)
        part(torso, [0.43, 0.39, 0.40], [0, 1.62, 0], 0x81667B, 0.063)
        torso.addChild(CityArt.box([0.36, 0.084, 0.022], at: [0, 1.635, -0.205], color: 0xF98969, glow: true))
        torso.addChild(CityArt.box([0.33, 0.073, 0.03], at: [0, 1.2, 0.18], color: 0xF98969, glow: true))
        for side: Float in [-1, 1] {
            let arm = limb(at: [side * 0.39, 1.34, -0.02])
            arms.append(arm)
            part(arm, [0.19, 0.43, 0.24], [0, -0.20, 0], 0xB85263, 0.032)
            part(arm, [0.17, 0.16, 0.18], [0, -0.51, -0.04], 0x3A3047, 0.025)
            let leg = limb(at: [side * 0.16, 0.86, 0])
            legs.append(leg)
            part(leg, [0.24, 0.63, 0.26], [0, -0.35, 0], 0x3A3047, 0.032)
            part(leg, [0.25, 0.16, 0.38], [0, -0.72, -0.075], 0xB85263, 0.025)
        }
    }

    private func part(
        _ parent: Entity, _ size: SIMD3<Float>, _ position: SIMD3<Float>, _ tint: UInt32, _ radius: Float
    ) {
        parent.addChild(CityArt.roundedBox(size, at: position, color: tint, radius: radius))
    }

    private func limb(at position: SIMD3<Float>) -> Entity {
        let entity = Entity()
        entity.position = position
        torso.addChild(entity)
        return entity
    }
}
