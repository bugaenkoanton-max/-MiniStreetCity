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
    private(set) var primaryVehicleName = "Городская машина"
    private var primaryVehicleAsset = "procedural"
    private var usesHDRLighting = false
    private var usesClearSky = false
    private var seatAnchors: [VehicleSeat: Entity] = [:]
    private var carWheels: [(pivot: VehiclePivot, front: Bool)] = []
    private var leftDoor: VehiclePivot? { didSet { lastLeftOpenness = nil } }
    private var rightDoor: VehiclePivot? { didSet { lastRightOpenness = nil } }
    private var lastLeftOpenness: Float?
    private var lastRightOpenness: Float?
    private var wheelRadius: Float = 0.331
    private var wheelRoll: Float = 0
    private var lastCarPosition: SIMD2<Float>?
    private var lastCarSteering: Float?
    private let patrol: PolicePatrol
    private var vehicles: [VehicleID: Entity] = [:]
    private struct StreetWheel {
        let steering: Entity
        let spin: Entity
        let front: Bool
    }
    private var streetWheels: [VehicleID: [StreetWheel]] = [:]
    private var streetWheelState: [VehicleID: (roll: Float, steering: Float)] = [:]
    private var streetPreviousPose: [VehicleID: CarState] = [:]
    private var renderedVehiclePose: [VehicleID: CarState] = [:]
    private var streetWheelRadii: [VehicleID: Float] = [.gelandewagen: 0.37, .lada: 0.33, .zhiguli: 0.31, .monsterJeep: 0.76, .bentley: 0.315, .ferrari: 0.31]
    private var companions: [CompanionID: Figure] = [:]
    private struct CompanionMotion {
        var position: SIMD2<Float>
        var recent: Float = 0
        var speed: Float = 0
        var stationary: Float = 0

        mutating func sample(_ next: SIMD2<Float>, delta: Float, leaderMoving: Bool) -> Float {
            let distance = simd_distance(position, next)
            position = next
            stationary = distance == 0 ? stationary + delta : 0
            guard delta > 0, stationary < 0.1, distance > 0 || leaderMoving else {
                recent = 0
                speed = 0
                return 0
            }
            // The last substep can be idle even on a moving frame. Two 40 ms
            // filters smooth the bursts of travel between formation corrections.
            let blend = delta / (0.04 + delta)
            recent += (distance / delta - recent) * blend
            speed += (recent - speed) * blend
            return speed
        }
    }
    private var companionMotion: [CompanionID: CompanionMotion] = [:]
    private var layout: CityLayout
    private lazy var bossRig = BossRig()
    private var boss: Entity { bossRig.root }
    private var bossGait = BossVisualMotion.Gait()
    private var previousBossPosition: SIMD2<Float>?
    private var renderedBossYaw: Float?
    private var buildingEntities: [Int: Entity] = [:]
    private struct BuildingDetail {
        let coastalModel: Bool
        let lot: BuildingLot
        let near: Entity
        let far: Entity
    }
    private var buildingDetails: [BuildingDetail] = []
    private var lastDetailFocus: SIMD3<Float>?
    private var previousBuildingHealth: [Int] = []
    private var pedestrianRenderPose: [Int: (yaw: Float, phase: Float)] = [:]
    private lazy var vegetation = CityVegetation()
    private let destructionArt = BuildingDestructionArt()
    private let bossBreath = BossBreathArt()
    private lazy var threatenedFacade = BossEffectArt.card(.warning)
    private var bossAttackPulse: Float = 0
    private var bossVisualAttack: BossMission.Attack?
    private var bossDefeatProgress: Float = 0
    private var lastBossPlayerStrike = 0
    private let bossWarning = CityArt.groundMarker(radius: 3, color: 0xF28B38)
    private var robots: [Int: Figure] = [:]
    private var money: [Int: Entity] = [:]
    private var effects: [ShotEffect] = []
    private struct DamageSmoke {
        let entity: ModelEntity
        var age: Float
        let origin: SIMD3<Float>
        let drift: Float
    }
    private var damageSmoke: [DamageSmoke] = []
    private var nextVehicleSmoke: [VehicleID: Float] = [:]
    private var lastVehicleDamage: [VehicleID: (condition: Int, panels: VehicleDamage.Panels)] = [:]
    private var vehicleDamageArt: [VehicleID: VehicleDamageArt] = [:]
    private var time: Float = 0
    private lazy var rex = CityExtras.rex()
    private var legacyRexAttached = false
    private(set) var startupProfile = ""
    private var walkers: [Figure] = []
    private var lastPedestrianCount = 0
    private var recoil: Float = 0
    private var trackTravel: Float = 0
    private var renderedTrackTravel: Float?
    private var tankTracks: [[Entity]] = []
    private var tankTrackPath: VehicleVisualMotion.TrackPath?
    private var tankTurret: Entity?
    private var tankBarrel: Entity?
    private var tankBarrelRestPosition: SIMD3<Float> = .zero
    private var helicopterRotor: Entity?
    private var helicopterTailRotor: Entity?
    private var renderedRotorAngle: Float?
    private var rotorAngle: Float = 0
    private var rotorSpeed: Float = 0
    private var flightPitch: Float = 0
    private var tankKick: Float = 0
    private var tankYaw: Float = 0
    private var activeVisualVehicle: VehicleID?
    private var walkPhase: Float = 0
    private var lastPlayerPosition: SIMD2<Float>?
    private var cameraFocus: SIMD2<Float>?
    private var cameraDriveProgress: Float?
    private var cameraClearFraction: Float?
    private var cameraLastAltitude: Float?

    private struct VehiclePivot {
        let entity: Entity
        let restOrientation: simd_quatf

        @MainActor init(_ entity: Entity, relativeTo car: Entity) {
            self.entity = entity
            restOrientation = entity.orientation(relativeTo: car)
        }

        @MainActor func rotate(_ rotation: simd_quatf, relativeTo car: Entity) {
            entity.setOrientation(rotation * restOrientation, relativeTo: car)
        }
    }

    private struct ShotEffect {
        let entity: Entity
        var remaining: Float
    }

    init(view: ARView, layout: CityLayout) {
        let start = ProcessInfo.processInfo.systemUptime
        var checkpoint = start
        var timings: [String] = []
#if DEBUG && targetEnvironment(simulator)
        let logsCaptureStartup = ProcessInfo.processInfo.environment["MINISTREET_CAPTURE"] != nil
#endif
        func mark(_ name: String) {
            let now = ProcessInfo.processInfo.systemUptime
            let timing = "\(name)=\(Int((now-checkpoint)*1000))ms"
            timings.append(timing)
#if DEBUG && targetEnvironment(simulator)
            if logsCaptureStartup {
                recordSimulatorCaptureCheckpoint("scene-" + name)
                NSLog("MiniStreetCity capture setup: %@", timing)
            }
#endif
            checkpoint = now
        }
        self.layout = layout
        patrol = PolicePatrol(layout: layout)
        // Keep the photographic HDR for reflections, not for the overcast visible sky.
        view.environment.background = .color(CityArt.color(0x79C3F2))
        usesClearSky = true
        view.renderOptions = [.disableMotionBlur, .disableDepthOfField]

        if let daylight = try? EnvironmentResource.load(named: "DowntownDaylight") {
            view.environment.lighting.resource = daylight
            usesHDRLighting = true
            view.environment.lighting.intensityExponent = -0.65
        }
        // Cool skylight fill and one warm directional sun. Only the sun casts shadows.
        addDaylight(from: [5, 8, -6], intensity: usesHDRLighting ? 340 : 780, tint: 0xDCEEFF)
        addDaylight(from: [-12, 17, 8], intensity: 3900, tint: 0xFFF1D9, castsShadows: true)

        CityCloudArt.install(under: root)
        mark("lighting")
        let cityRoot = CityArt.city(layout, vegetation: vegetation)
        root.addChild(cityRoot)
        let landmarkRoot = CityLandmarks.make()
        root.addChild(landmarkRoot)
        // Both builders attach mission buildings directly under their roots.
        // Index them once instead of recursively walking all meshes per lot.
        var cityBuildings: [String: Entity] = [:]
        for buildingRoot in [cityRoot, landmarkRoot] {
            for child in buildingRoot.children where child.name.hasPrefix("mission-building-") {
                if cityBuildings[child.name] == nil { cityBuildings[child.name] = child }
            }
        }
        for index in layout.buildings.indices {
            buildingEntities[index] = cityBuildings["mission-building-\(index)"]
            if let building = buildingEntities[index],
               let near = building.findEntity(named: "city-near-\(index)"),
               let far = building.findEntity(named: "city-far-\(index)") {
                let coastal = near.findEntity(named: "coastal-section-2") != nil &&
                    far.findEntity(named: "coastal-distant") != nil
                buildingDetails.append(BuildingDetail(coastalModel: coastal, lot: layout.buildings[index], near: near, far: far))
            }
        }
        mark("city")
        root.addChild(boss)
        mark("bossArt")
        root.addChild(bossWarning)
        bossWarning.isEnabled = false
        boss.isEnabled = false
        root.addChild(actor.root)
        buildCar()
        mark("primaryCar")
        let tankArt = CityExtras.tank()
        tankTrackPath = tankArt.trackPath
        let importedFerrari = FerrariArt.importedDamageModel()
        vehicles = [
            .cityCar: car,
            .ferrari: importedFerrari ?? FerrariArt.makeCar(),
            .gelandewagen: StreetCarArt.gelandewagen(),
            .lada: StreetCarArt.lada(),
            .zhiguli: StreetCarArt.zhiguli(),
            .bentley: BentleyArt.makeCar(),
            .monsterJeep: CityExtras.jeep(),
            .tank: tankArt.root,
            .helicopter: CityExtras.helicopter(),
        ]
        if let tank = vehicles[.tank] {
            tankTracks = ["tank-track-left", "tank-track-right"].compactMap { name in
                tank.findEntity(named:name).map { Array($0.children) }
            }
            tankTurret = tank.findEntity(named:"tank-turret")
            tankBarrel = tank.findEntity(named:"tank-barrel")
            tankBarrelRestPosition = tankBarrel?.position ?? .zero
        }
        helicopterRotor = vehicles[.helicopter]?.findEntity(named:"rotor")
        helicopterTailRotor = vehicles[.helicopter]?.findEntity(named:"tail-rotor")
        for (id, entity) in vehicles {
            if streetWheelRadii[id] != nil {
                var wheels: [StreetWheel] = []
                for side in 0..<2 {
                    for axle in 0..<2 {
                        // The Ferrari USD uses underscore-safe names and an
                        // aligned static parent above the animated pivots.
                        let steering = entity.findEntity(named: "street-wheel-\(side)-\(axle)") ??
                            (id == .ferrari ? entity.findEntity(named: "ferrari_steering_\(side)_\(axle)") : nil)
                        if let steering,
                           let spin = steering.findEntity(named: "street-wheel-spin") ??
                            (id == .ferrari ? steering.findEntity(named: "ferrari_wheel_spin") : nil) {
                            wheels.append(StreetWheel(steering: steering, spin: spin, front: axle == 0))
                        }
                    }
                }
                streetWheels[id] = wheels
                if id == .ferrari, importedFerrari != nil, wheels.count == 4 {
                    // Verified original tire diameter 0.736519 m, preserving
                    // the existing uniform wrapper scale.
                    let radius = 0.3682597 * entity.scale.y
                    if radius.isFinite && radius > 0 { streetWheelRadii[id] = radius }
                }
            }
            if id == .gelandewagen || id == .lada || id == .zhiguli {
                let shadow = CityArt.groundMarker(radius: 1, color: 0x53636B)
                shadow.scale = [1.03, 0.017, 1.72]
                shadow.position.y = 0.028
                entity.addChild(shadow)
            }
            let redMustang = id == .cityCar && primaryVehicleAsset == "mustang-gt-convertible"
            vehicleDamageArt[id] = VehicleDamageArt(root: entity,
                paintOverride: redMustang ? CityArt.color(0xBC172B) : nil, isMustang: redMustang,
                localizeImportedLampEnds: id == .lada || id == .gelandewagen || id == .zhiguli || id == .monsterJeep)
            root.addChild(entity)
        }
        mark("fleet")
        for id in CompanionID.allCases {
            let companion = Figure(kind: .companion(id))
            companions[id] = companion
            root.addChild(companion.root)
        }
        mark("companions")
        root.addChild(patrol.root)
        for i in 0..<20 {
            let walker = Figure(kind: .pedestrian(i))
            walkers.append(walker); root.addChild(walker.root)
        }
        let shop = CityArt.roundedBox([2.2, 2.4, 1.5], at: world(GameState.weaponShopPosition, y: 1.2), color: 0x344759, radius: 0.12)
        root.addChild(shop)
        root.addChild(CityArt.box([1.8, 0.36, 0.12], at: world(GameState.weaponShopPosition + SIMD2(0, 0.8), y: 2.1), color: 0xE8C069))
        root.addChild(camera)
        view.scene.addAnchor(root)
        mark("pedestriansAndAttach")
        startupProfile = timings.joined(separator:",")
    }

    func draw(_ game: GameState, yaw: Float, pitch: Float, delta: Float) {
        time += delta
        recoil = max(0, recoil - delta * 8)
        layout = game.layout
        // Turning in place and clearing a wall can move the eye without moving the player.
        moveCamera(focus: game.player.position,
                   yaw: yaw, pitch: pitch, driving: game.isDriving, altitude: game.activeCar?.altitude ?? 0, delta: delta)
        let viewpoint = camera.position(relativeTo: root)
        updateBuildingDetail(viewpoint: viewpoint)
        if let mission = game.bossMission {
            if legacyRexAttached { rex.isEnabled = false }
            drawBoss(mission, delta: delta)
        } else {
            boss.isEnabled = false
            if !legacyRexAttached {
                root.addChild(rex)
                legacyRexAttached = true
            }
            rex.isEnabled = true
            CityExtras.animateRex(rex, time: time)
        }
        let people = game.pedestrians
        lastPedestrianCount = people.count
        var nextPedestrian = people.startIndex
        for (i, figure) in walkers.enumerated() {
            guard let person = CityVisualPolicy.nextPedestrian(in: people, for: i, cursor: &nextPedestrian) else {
                if figure.root.isEnabled { figure.root.isEnabled = false }
                continue
            }
            let visible = simd_length_squared(person.position - game.player.position) < 60 * 60
            if figure.root.isEnabled != visible { figure.root.isEnabled = visible }
            guard visible else { continue }
            figure.root.position = world(person.position)
            let lean: Float = person.activity == .fleeing ? 0.14 : 0
            let previous = pedestrianRenderPose[i]
            let oldYaw = previous?.yaw ?? person.yaw
            let turn = (person.yaw-oldYaw).remainder(dividingBy:2 * .pi)
            let visualYaw = oldYaw + turn * min(1,delta*12)
            // Keep each walker's phase continuous when the escape alarm changes cadence.
            let cadence: Float = person.speed == 0 ? 0 : (person.activity == .fleeing ? 10 : 5)
            let phase = ((previous?.phase ?? Float(i)) + delta * cadence).truncatingRemainder(dividingBy: 2 * .pi)
            pedestrianRenderPose[i] = (visualYaw, phase)
            figure.root.orientation = orientation(visualYaw) * simd_quatf(angle:lean,axis:[1,0,0])
            let stride = min(0.64,person.speed*0.20)
            figure.posePedestrian(phase: phase,
                                  stride: stride, shielding: person.shielding,
                                  contact: person.contactPose(fraction: game.pedestrianTickFraction),
                                  rightKneeDown: i.isMultiple(of: 2))
        }
        activeVisualVehicle = game.drivenVehicle
        for (id, entity) in vehicles {
            let vehicle = game.vehicle(id)
            let previous = renderedVehiclePose[id]
            let moved = previous?.position != vehicle.position || previous?.altitude != vehicle.altitude
            let turned = previous?.yaw != vehicle.yaw
            if moved { entity.position = world(vehicle.position, y: vehicle.altitude) }
            // Damage offsets use yaw only, even if the preceding frame was pitched.
            if turned || (id == .helicopter && flightPitch != 0) { entity.orientation = orientation(vehicle.yaw) }
            if moved || turned { renderedVehiclePose[id] = vehicle }
            updateVehicleDamage(id: id, vehicle: vehicle, entity: entity, focus: game.player.position, delta: delta)
            if let radius = streetWheelRadii[id], let wheels = streetWheels[id] {
                let prior = streetPreviousPose[id]
                let applied = streetWheelState[id]
                let motion = VehicleVisualMotion.wheelMotion(previous: prior, current: vehicle,
                    radius: radius, previousRoll: applied?.roll ?? 0,
                    usesDriverSteering: game.drivenVehicle == id)
                streetPreviousPose[id] = vehicle
                // Compare the actual steering and roll that were rendered. Exiting a
                // parked car changes steering ownership even when its pose is identical.
                if applied?.roll != motion.roll || applied?.steering != motion.steering {
                    streetWheelState[id] = motion
                    for wheel in wheels {
                        wheel.steering.orientation = orientation(wheel.front ? motion.steering : 0)
                        wheel.spin.orientation = simd_quatf(angle: motion.roll, axis: [1,0,0])
                    }
                }
            }
            if id == .tank {
                let nextTravel = trackTravel + vehicle.speed * delta
                trackTravel = tankTrackPath?.wrappedTravel(nextTravel) ?? VehicleVisualMotion.wrappedTrackTravel(nextTravel)
                tankKick = max(0, tankKick - delta * 5)
                tankYaw = vehicle.yaw
                let relativeYaw = game.drivenVehicle == .tank ? yaw - vehicle.yaw : 0
                tankTurret?.orientation = orientation(relativeYaw)
                tankBarrel?.position = tankBarrelRestPosition + [0, 0, tankKick * 0.19]
                if renderedTrackTravel != trackTravel {
                    renderedTrackTravel = trackTravel
                    // The parents supply the lateral offset. Matching links share a local pose.
                    func placeLinks(_ track: [Entity], paired: [Entity]? = nil) {
                        for (index, tread) in track.enumerated() {
                            let pose = tankTrackPath?.pose(travel: trackTravel, index: index, count: track.count) ??
                                VehicleVisualMotion.trackPose(travel: trackTravel, index: index, count: track.count)
                            let position = SIMD3<Float>(0, pose.y, pose.z)
                            let rotation = simd_quatf(angle: pose.pitch, axis: [1, 0, 0])
                            tread.position = position
                            tread.orientation = rotation
                            paired?[index].position = position
                            paired?[index].orientation = rotation
                        }
                    }
                    if tankTracks.count == 2, tankTracks[0].count == tankTracks[1].count {
                        placeLinks(tankTracks[0], paired: tankTracks[1])
                    } else {
                        for track in tankTracks { placeLinks(track) }
                    }
                }
            } else if id == .helicopter {
                let running = game.drivenVehicle == .helicopter || vehicle.altitude > 0.05
                let desiredPitch = vehicle.altitude > 0.25 ? max(-0.15, min(0.15, vehicle.speed / 150)) : 0
                flightPitch += (desiredPitch - flightPitch) * min(1, delta * 4)
                if flightPitch != 0 {
                    entity.orientation = orientation(vehicle.yaw) * simd_quatf(angle: -flightPitch, axis: [1,0,0])
                }
                rotorSpeed = VehicleVisualMotion.rotorSpeed(previous: rotorSpeed, running: running, delta: delta)
                rotorAngle = (rotorAngle + rotorSpeed * delta).truncatingRemainder(dividingBy: 2 * .pi)
                if renderedRotorAngle != rotorAngle {
                    renderedRotorAngle = rotorAngle
                    helicopterRotor?.orientation = simd_quatf(angle:rotorAngle,axis:[0,1,0])
                    helicopterTailRotor?.orientation = simd_quatf(angle:rotorAngle*3,axis:[1,0,0])
                }
            }
        }
        let primaryCar = game.vehicle(.cityCar)
        updateCarWheels(primaryCar)
        let canAnimateDoors = leftDoor != nil && rightDoor != nil && abs(primaryCar.speed) < 1.6
        let vehicleFacing = car.orientation(relativeTo: root)

        // Only consecutive on-foot positions measure a stride. Exiting places the player at the door.
        let traveled: Float
        if game.isDriving {
            lastPlayerPosition = nil
            traveled = 0
        } else {
            traveled = lastPlayerPosition.map { simd_length(game.player.position - $0) } ?? 0
            lastPlayerPosition = game.player.position
        }
        let playerSpeed = delta > 0 ? traveled / delta : 0
        walkPhase += min(traveled, delta * 5.3) * 8
        let occupiedSeats = game.occupiedSeats
        actor.updateHuman(
            at: world(game.player.position), orientation: orientation(game.player.yaw),
            walkingSpeed: playerSpeed, hiddenInOtherVehicle: game.isDriving,
            seat: occupiedSeats[.driver] == .danya ? seatAnchors[.driver] : nil,
            relativeTo: root, vehicleFacing: vehicleFacing,
            allowsBoardingAnimation: canAnimateDoors, delta: delta, phase: walkPhase
        )
        actor.aim(recoil: recoil)
        patrol.update(
            delta: delta, heroPosition: game.player.position,
            parkedCars: VehicleID.allCases.map { game.vehicle($0).position }
        )
        for companion in game.companions {
            guard let figure = companions[companion.id] else { continue }
            let anchor = companion.seat.flatMap { seatAnchors[$0] }
            let speed: Float
            if game.isDriving {
                companionMotion[companion.id] = nil
                speed = 0
            } else {
                speed = companionMotion[companion.id, default: CompanionMotion(position: companion.position)]
                    .sample(companion.position, delta: delta, leaderMoving: playerSpeed > 0)
            }
            figure.updateHuman(
                at: world(companion.position), orientation: orientation(companion.yaw),
                walkingSpeed: speed, hiddenInOtherVehicle: game.isDriving,
                seat: anchor, relativeTo: root, vehicleFacing: vehicleFacing,
                allowsBoardingAnimation: canAnimateDoors, delta: delta,
                phase: time * 11 + (companion.id == .tolik ? 0 : 1.7)
            )
        }

        // The long front doors need their full swing to clear the actor's step.
        let maximumDoorSwing: Float = 1.27
        // Both hinges inherit the car's motion. Only their individual swings change relative to it.
        let left = actor.doorOpenness
        if let leftDoor, left != lastLeftOpenness {
            leftDoor.rotate(simd_quatf(angle: -left * maximumDoorSwing, axis: [0, 1, 0]), relativeTo: car)
            lastLeftOpenness = left
        }
        let right = companions[.tolik]?.doorOpenness ?? 0
        if let rightDoor, right != lastRightOpenness {
            rightDoor.rotate(simd_quatf(angle: right * maximumDoorSwing, axis: [0, 1, 0]), relativeTo: car)
            lastRightOpenness = right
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

        destructionArt.step(delta: delta, camera: viewpoint, root: root)
        for index in damageSmoke.indices {
            damageSmoke[index].age += delta
            let age = damageSmoke[index].age
            damageSmoke[index].entity.position = damageSmoke[index].origin + [age * damageSmoke[index].drift, age * 0.85, age * 0.16]
            damageSmoke[index].entity.scale = SIMD3<Float>(repeating: 0.65 + age * 1.1)
        }
        damageSmoke.removeAll { particle in
            guard particle.age >= 1.35 else { return false }
            particle.entity.removeFromParent()
            return true
        }
        for index in effects.indices {
            effects[index].remaining -= delta
        }
        effects.removeAll { effect in
            guard effect.remaining <= 0 else { return false }
            effect.entity.removeFromParent()
            return true
        }
    }

    func marker(for id: CompanionID, in view: ARView) -> CGPoint? {
        guard !view.bounds.isEmpty, let figure = companions[id], figure.root.isEnabled else { return nil }
        let head = figure.root.position + SIMD3(0, figure.markerHeight, 0)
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

#if DEBUG && targetEnvironment(simulator)
    var captureDriverStrideTransfers: Int { actor.movingStrideTransfers }
    var captureDriverDoorOpenness: Float { actor.doorOpenness }
    var captureDriverBoardingProgress: Float { actor.boardingProgress }
    var captureSeatedRigCount: Int {
        ([actor] + Array(companions.values)).filter(\.isRenderedSeated).count
    }

    var captureAssetReport: String {
        let models = [actor] + Array(companions.values)
        let riggedCount = models.filter(\.isRigged).count
        let seatedCount = models.filter(\.isRenderedSeated).count
        let previewCount = models.filter(\.usesCandidateFit).count
        let nearCount = buildingDetails.filter { $0.near.isEnabled }.count
        let farCount = buildingDetails.filter { $0.far.isEnabled }.count
        let lodOK = nearCount > 0 && farCount > 0 &&
            buildingDetails.allSatisfy { $0.near.isEnabled != $0.far.isEnabled }
        let authoredBuildings = buildingDetails.filter(\.coastalModel).count
        let landscapeCount = root.findEntity(named: "city-landscaping")?.children.count ?? 0
        let greeneryOK = landscapeCount == CityPlanting.sites(in: CityLayout.downtown).count && vegetation.allBedsRendered
        let requiredStreetWheels = streetWheels.filter { $0.key != .bentley && $0.key != .ferrari }
        let streetWheelCount = requiredStreetWheels.values.reduce(0) { $0 + $1.count }
        let bossRigOK = bossRig.requiredJoints == 16 && bossRig.dorsalSlotCount > 0
        let bossAsset = bossRig.assetLoaded ? BossRig.assetName : "fallback"
        let damageParts = vehicleDamageArt[.cityCar]?.partCount ?? 0
        let redPaintParts = vehicleDamageArt[.cityCar]?.recoloredPaintCount ?? 0
        let damageInventory = damageParts == 0 ? (vehicleDamageArt[.cityCar]?.diagnosticPaths ?? "missing") : "matched"
        let damageGroups = vehicleDamageArt.values.filter { $0.hasPaint && $0.hasGlass && $0.hasLight }.count
        func streetAssetReport(_ id: VehicleID, label: String) -> String {
            let name = vehicles[id]?.name ?? "missing"
            let art = vehicleDamageArt[id]
            let bindings = art?.hasPaint == true && art?.hasGlass == true && art?.hasLight == true
            return "\(label)Asset=\(name) \(label)Materials=\(bindings)"
        }
        let gClassReport = streetAssetReport(.gelandewagen, label: "gClass")
        let ladaReport = streetAssetReport(.lada, label: "lada")
        let zhiguliReport = streetAssetReport(.zhiguli, label: "zhiguli")
        let jeepReport = streetAssetReport(.monsterJeep, label: "monsterJeep")
        let streetWheelOK = requiredStreetWheels.count == 4 && requiredStreetWheels.values.allSatisfy { $0.count == 4 }
        let ferrariImported = vehicles[.ferrari]?.findEntity(named: "ferrari_steering_0_0") != nil
        func hasCivilianMaterials(_ id: VehicleID) -> Bool {
            guard let art = vehicleDamageArt[id] else { return false }
            return art.hasPaint && art.hasGlass && art.hasLight
        }
        let tank = vehicles[.tank]
        let heli = vehicles[.helicopter]
        let tankAsset = tank?.name ?? "missing"
        let tankTrackLinks = tankTracks.reduce(0) { $0 + $1.count }
        let helicopterAsset = heli?.name ?? "missing"
        let linksPerTrack = tankTrackPath == nil ? 24 : CityExtras.tankTreadsPerSide
        let vehicleArtOK = tankTracks.count == 2 && tankTracks.allSatisfy { $0.count == linksPerTrack } &&
            tankTurret != nil && tankBarrel != nil && tank?.findEntity(named: "tank-muzzle") != nil &&
            heli?.findEntity(named: "rotor") != nil && heli?.findEntity(named: "tail-rotor") != nil
        return "car=\(primaryVehicleAsset) wheels=\(carWheels.count) anchors=\(seatAnchors.count) rigs=\(riggedCount) hdr=\(usesHDRLighting) seatedRigs=\(seatedCount) candidateRigs=\(previewCount) cityLOD=\(lodOK) coastalBuildings=\(authoredBuildings) cityNear=\(nearCount) cityFar=\(farCount) cityGreenery=\(greeneryOK) landscapeGroups=\(landscapeCount) nearPlantBeds=\(vegetation.nearCount) clearSky=\(usesClearSky) facadeTextures=\(CityArt.texturedFacadePaletteCount) vehicleArt=\(vehicleArtOK) helicopterAsset=\(helicopterAsset) tankAsset=\(tankAsset) tankTrackLinks=\(tankTrackLinks) \(gClassReport) \(ladaReport) \(zhiguliReport) \(jeepReport) streetWheels=\(streetWheelOK) streetWheelCount=\(streetWheelCount) bentleyWheelCount=\(streetWheels[.bentley]?.count ?? 0) ferrariWheelCount=\(streetWheels[.ferrari]?.count ?? 0) ferrariImported=\(ferrariImported) ferrariMaterials=\(hasCivilianMaterials(.ferrari)) bentleyMaterials=\(hasCivilianMaterials(.bentley)) pedestrians=\(lastPedestrianCount) damageParts=\(damageParts) redPaintParts=\(redPaintParts) damageInventory=\(damageInventory) damageGroups=\(damageGroups) bossRig=\(bossRigOK) bossAsset=\(bossAsset) bossImport=\(bossRig.importStatus) bossDorsalSlots=\(bossRig.dorsalSlotCount) damagedBuildings=\(destructionArt.damagedCount) rubble=\(destructionArt.rubbleCount)"
    }

    // Capture-only rendering check; never modifies the game economy or health.
    func inspectDamagePreview() -> Bool {
        guard let art = vehicleDamageArt[.cityCar], art.hasPaint, art.hasGlass, art.hasLight else { return false }
        art.apply(condition: 20)
        return art.level == .severe
    }

    func captureCollapseComplete(index: Int) -> Bool {
        guard let building = buildingEntities[index] else { return false }
        return !building.isEnabled && destructionArt.hasFinishedCollapse(index: index)
    }

    func inspectCollapse(index: Int) {
        guard CityLayout.downtown.buildings.indices.contains(index) else { return }
        let lot = CityLayout.downtown.buildings[index]
        let target = world(lot.position,y:1)
        camera.look(at:target,from:target+[18,16,20],relativeTo:root)
    }

    func inspectBoss() {
        let target=boss.position+[0,bossRig.height * 0.52,0]
        let facing=boss.orientation.act(SIMD3<Float>(0,0,-1))
        let side=SIMD3<Float>(-facing.z,0,facing.x)
        // Prefer a clear three-quarter view. Search a fixed set of alternatives
        // only in the debug capture, not during ordinary gameplay.
        let frontOffset: SIMD3<Float> = facing * 24
        let sideOffset: SIMD3<Float> = side * 12
        let lowRise = SIMD3<Float>(0,8,0)
        let mediumRise = SIMD3<Float>(0,15,0)
        let highRise = SIMD3<Float>(0,25,0)
        let offsets: [SIMD3<Float>] = [
            (frontOffset + sideOffset) + lowRise,
            (frontOffset - sideOffset) + lowRise,
            (side * 25) + mediumRise,
            (side * (-25)) + mediumRise,
            (facing * 18) + highRise,
            (facing * (-18)) + highRise
        ]
        var eye = target + SIMD3<Float>(0,30,18)
        for offset in offsets {
            let candidate = target + offset
            if CameraClearance.fraction(from:target,to:candidate,layout:layout,padding:0.4) >= 0.999 {
                eye = candidate
                break
            }
        }
        camera.look(at:target,from:eye,relativeTo:root)
    }

    func captureWheelsRolling(_ id: VehicleID, asset: String) -> Bool {
        guard vehicles[id]?.name == asset,
              let wheels = streetWheels[id], wheels.count == 4 else { return false }
        return wheels.allSatisfy { abs($0.spin.orientation.imag.x) > 0.1 }
    }

    /// Simulator fixture: exercise the imported cosmetic hierarchy and restore
    /// the current condition before the next frame is displayed.
    func captureStreetDamageCycle(_ id: VehicleID, condition: Int, panels: VehicleDamage.Panels) -> Bool {
        guard let car = vehicles[id], let art = vehicleDamageArt[id],
              let scuffs = car.findEntity(named: "damage-scuffs"),
              let cracks = car.findEntity(named: "damage-cracks"),
              let front = car.findEntity(named: "damage-bumper-front"),
              let rear = car.findEntity(named: "damage-bumper-rear") else { return false }
        defer { art.apply(condition: condition, panels: panels) }
        art.apply(condition: 100)
        let frontRest = front.position
        let rearRest = rear.position
        guard !scuffs.isEnabled && !cracks.isEnabled else { return false }
        art.apply(condition: 75)
        guard scuffs.isEnabled && !cracks.isEnabled else { return false }
        art.apply(condition: 20)
        guard scuffs.isEnabled && cracks.isEnabled,
              front.position.z > frontRest.z, rear.position.z < rearRest.z else { return false }
        var frontOnly = VehicleDamage.Panels()
        frontOnly.record(70, toward: [0,-1], yaw: 0)
        art.apply(condition: 20, panels: frontOnly)
        let splitExpected = id == .gelandewagen || id == .lada || id == .zhiguli || id == .monsterJeep
        guard cracks.isEnabled, (!splitExpected || !scuffs.isEnabled),
              front.position.z > frontRest.z, rear.position == rearRest else { return false }
        var rearOnly = VehicleDamage.Panels()
        rearOnly.record(70, toward: [0,1], yaw: 0)
        art.apply(condition: 20, panels: rearOnly)
        guard !cracks.isEnabled, (!splitExpected || !scuffs.isEnabled),
              front.position == frontRest, rear.position.z < rearRest.z else { return false }
        if splitExpected {
            guard let left = scuffs.findEntity(named: "damage-scuffs-left"),
                  let right = scuffs.findEntity(named: "damage-scuffs-right") else { return false }
            var sideOnly = VehicleDamage.Panels()
            sideOnly.record(70, toward: [-1,0], yaw: 0)
            art.apply(condition: 20, panels: sideOnly)
            guard scuffs.isEnabled, left.isEnabled, !right.isEnabled, !cracks.isEnabled else { return false }
        }
        art.apply(condition: 100)
        return !scuffs.isEnabled && !cracks.isEnabled && front.position == frontRest &&
            rear.position == rearRest && captureSplitScuffCycle()
    }

    private func captureSplitScuffCycle() -> Bool {
        let car = Entity()
        VehicleDamageArt.addScuffs(to: car, x: 0.8, y: 0.6)
        guard let group = car.findEntity(named: "damage-scuffs"),
              let left = group.findEntity(named: "damage-scuffs-left"),
              let right = group.findEntity(named: "damage-scuffs-right"),
              left.children.count == 5, right.children.count == 5 else { return false }
        let art = VehicleDamageArt(root: car)
        art.apply(condition: 75)
        guard group.isEnabled && left.isEnabled && right.isEnabled else { return false }
        var frontOnly = VehicleDamage.Panels()
        frontOnly.record(25, toward: [0,-1], yaw: 0)
        art.apply(condition: 75, panels: frontOnly)
        guard !group.isEnabled && !left.isEnabled && !right.isEnabled else { return false }
        var leftOnly = VehicleDamage.Panels()
        leftOnly.record(25, toward: [-1,0], yaw: 0)
        art.apply(condition: 75, panels: leftOnly)
        guard group.isEnabled && left.isEnabled && !right.isEnabled else { return false }
        var rightOnly = VehicleDamage.Panels()
        rightOnly.record(25, toward: [1,0], yaw: 0)
        art.apply(condition: 75, panels: rightOnly)
        guard group.isEnabled && !left.isEnabled && right.isEnabled else { return false }
        art.apply(condition: 100, panels: .init())
        return !group.isEnabled && !left.isEnabled && !right.isEnabled
    }

    func inspectCar(_ id: VehicleID, yaw: Float, pitch: Float) {
        guard let subject = vehicles[id] else { return }
        let target = subject.position + [0, id == .monsterJeep ? 1.16 : 0.77, 0]
        let distance: Float = id == .monsterJeep ? 7.2 : 5.8
        let eye = target + SIMD3(-sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * distance
        camera.look(at: target, from: eye, relativeTo: root)
    }
#endif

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

    // Bounded, deliberately lightweight visual placeholders; no permanent mesh edits.
    private func updateVehicleDamage(id: VehicleID, vehicle: CarState, entity: Entity,
                                     focus: SIMD2<Float>, delta: Float) {
        let previous = lastVehicleDamage[id] ?? (condition: 100, panels: VehicleDamage.Panels())
        lastVehicleDamage[id] = (vehicle.condition, vehicle.damagePanels)
        vehicleDamageArt[id]?.apply(condition: vehicle.condition, panels: vehicle.damagePanels)
        guard simd_length_squared(vehicle.position - focus) < 55 * 55 else { return }
        // An intact panel can still take a hit after overall condition reaches zero.
        let panel = vehicle.damagePanels == previous.panels ? nil
            : vehicle.damagePanels.impactEffectPanel(since: previous.panels)
        if effects.count < 28, vehicle.condition < previous.condition || panel != nil {
            let width: Float = id == .monsterJeep ? 1.50 : 1.0
            let local = VehicleDamage.impactEffectOffset(panel, halfWidth: width, halfLength: 1.65,
                                                         height: id == .monsterJeep && panel != nil ? 1.40 : 0.62)
            let horizontal = entity.orientation.act(SIMD3<Float>(local.x, 0, local.z))
            let puff = CityArt.sphere(radius: 0.16, color: 0x9C9589)
            puff.position = entity.position + horizontal + [0,local.y,0]
            addEffect(puff, for: 0.16)
        }
        guard let interval = VehicleDamage.smokeInterval(condition: vehicle.condition),
              damageSmoke.count < 20, delta > 0 else { return }
        let remaining = (nextVehicleSmoke[id] ?? 0) - delta
        nextVehicleSmoke[id] = remaining
        guard remaining <= 0 else { return }
        nextVehicleSmoke[id] = interval
        let smoke = CityArt.sphere(radius: 0.16, color: vehicle.condition <= 20 ? 0x686D70 : 0x9DA4A5)
        let local = SIMD3<Float>(0, id == .helicopter ? 1.65 : 1.05, id == .helicopter ? 0.25 : -0.9)
        let origin = entity.position + entity.orientation.act(local)
        smoke.position = origin
        root.addChild(smoke)
        damageSmoke.append(DamageSmoke(entity: smoke, age: 0, origin: origin, drift: sin(time * 3) * 0.25))
    }

    func show(_ events: [GameEvent]) {
        for event in events {
            guard case let .shot(origin, end, hitEnemy) = event else { continue }
            recoil = 1
            let direction = end - origin
            let unit = direction / max(0.001, simd_length(direction))
            var muzzle = world(origin + unit * 0.64, y: 1.32)
            var vehicleEffect = false
            if activeVisualVehicle == .tank, let tank = vehicles[.tank] {
                let actualYaw = atan2(unit.x, -unit.y)
                tank.findEntity(named: "tank-turret")?.orientation = orientation(actualYaw - tankYaw)
                if let anchor = tank.findEntity(named: "tank-muzzle") {
                    muzzle = anchor.position(relativeTo: root)
                    tankKick = 1
                    vehicleEffect = true
                }
            } else if activeVisualVehicle == .helicopter,
                      let anchor = vehicles[.helicopter]?.findEntity(named: "helicopter-muzzle") {
                muzzle = anchor.position(relativeTo: root)
                vehicleEffect = true
            }
            let flashSize: SIMD3<Float> = vehicleEffect ? [0.34,0.29,0.42] : [0.13,0.11,0.16]
            let flash = CityArt.box(flashSize, at: muzzle, color: 0xFFD18A, glow: true)
            addEffect(flash, for: vehicleEffect ? 0.08 : 0.045)
            let smoke = CityArt.sphere(radius: vehicleEffect ? 0.18 : 0.075, color: 0xA8A4A1)
            smoke.position = muzzle + SIMD3(0,0.08,0)
            addEffect(smoke, for: 0.17)
            if hitEnemy {
                let impact = CityArt.sphere(radius: 0.08, color: 0xCBB49A)
                impact.position = world(end, y: 1.1)
                addEffect(impact, for: 0.10)
            }
        }
    }

    // Update only after moving several metres; hysteresis avoids visible
    // oscillation near the threshold. Parent destruction state controls both LODs.
    private func updateBuildingDetail(viewpoint: SIMD3<Float>) {
        guard CityVisualPolicy.shouldRefresh(previous: lastDetailFocus, current: viewpoint) else { return }
        // On restart, use the same initially-near state as a freshly built city.
        let firstDetailUpdate = lastDetailFocus == nil
        lastDetailFocus = viewpoint
        vegetation.update(viewpoint: viewpoint, resetDetail: firstDetailUpdate)
        destructionArt.updateDetail(viewpoint: viewpoint)
        for building in buildingDetails {
            let detailed = CityVisualPolicy.useNearDetail(for: building.lot, viewpoint: viewpoint,
                                                          wasNear: firstDetailUpdate || building.near.isEnabled, coastalModel: building.coastalModel)
            if building.near.isEnabled != detailed { building.near.isEnabled = detailed }
            if building.far.isEnabled == detailed { building.far.isEnabled = !detailed }
        }
    }

    func reset() {
        lastDetailFocus = nil
        previousBuildingHealth.removeAll()
        pedestrianRenderPose.removeAll()
        companionMotion.removeAll()
        destructionArt.reset()
        bossBreath.reset()
        threatenedFacade?.isEnabled = false
        bossAttackPulse = 0
        bossVisualAttack = nil
        bossRig.setChargeBand(0)
        bossDefeatProgress = 0
        bossGait = BossVisualMotion.Gait()
        previousBossPosition = nil
        renderedBossYaw = nil
        lastBossPlayerStrike = 0
        bossWarning.isEnabled = false
        buildingEntities.values.forEach { $0.isEnabled = true }
        patrol.reset()
        robots.values.forEach { $0.root.removeFromParent() }
        money.values.forEach { $0.removeFromParent() }
        effects.forEach { $0.entity.removeFromParent() }
        robots.removeAll()
        money.removeAll()
        effects.removeAll()
        damageSmoke.forEach { $0.entity.removeFromParent() }
        damageSmoke.removeAll()
        nextVehicleSmoke.removeAll()
        lastVehicleDamage.removeAll()
        vehicleDamageArt.values.forEach { $0.apply(condition: 100) }
        lastPlayerPosition = nil
        lastCarPosition = nil
        lastCarSteering = nil
        wheelRoll = 0
        streetPreviousPose.removeAll()
        renderedVehiclePose.removeAll()
        streetWheelState.removeAll()
        trackTravel = 0
        renderedTrackTravel = nil
        renderedRotorAngle = nil
        rotorAngle = 0
        rotorSpeed = 0
        flightPitch = 0
        tankKick = 0
        activeVisualVehicle = nil
        recoil = 0
        actor.resetForMission()
        companions.values.forEach { $0.resetForMission() }
        lastLeftOpenness = nil
        lastRightOpenness = nil
        cameraFocus = nil
        cameraDriveProgress = nil
        cameraClearFraction = nil
        cameraLastAltitude = nil
        walkPhase = 0
        time = 0
    }

    // Mission state drives the presentation, including every damaging strike.
    private func drawBoss(_ mission: BossMission, delta: Float) {
        if mission.outcome == .won {
            bossDefeatProgress = min(1,bossDefeatProgress + delta * 0.65)
        } else {
            bossDefeatProgress = 0
        }
        boss.isEnabled = mission.health > 0 || mission.outcome == .won
        boss.position = world(mission.position, y: -bossDefeatProgress * 1.1)
        let travel = previousBossPosition.map { simd_distance(mission.position, $0) } ?? 0
        previousBossPosition = mission.position
        let yaw = renderedBossYaw ?? mission.yaw
        let yawError = (mission.yaw-yaw).remainder(dividingBy: 2 * .pi)
        let nextYaw = yaw + yawError * min(1, delta * 8)
        renderedBossYaw = nextYaw
        bossAttackPulse = max(0, bossAttackPulse - delta * 1.8)
        bossWarning.isEnabled = mission.outcome == .playing && mission.warningPosition != nil
        if let warning = mission.warningPosition {
            bossWarning.position = world(warning, y: 0.09)
        }
        let cue = mission.buildingWindup
        if cue?.attack != .fire { bossBreath.cancelPreparation() }
        if let cue, CityLayout.downtown.buildings.indices.contains(cue.target) {
            let surface = DestructionVisualPolicy.StrikeSurface(lot: CityLayout.downtown.buildings[cue.target],
                                                                attacker: mission.position)
            if cue.attack == .fire && cue.progress >= 0.75 {
                bossBreath.prepare(at: surface.point, progress: (cue.progress - 0.75) * 4, in: root)
            }
            if let marker = threatenedFacade {
                let size = min(2.8, surface.height * 0.7) * (1 - 0.45 * cue.progress)
                if marker.parent == nil { root.addChild(marker) }
                marker.isEnabled = true
                marker.position = surface.markCenter(size: size) + surface.normal * 0.04
                marker.orientation = simd_quatf(from: [0,0,1], to: surface.normal)
                marker.scale = [size, size, 1]
            }
        } else {
            threatenedFacade?.isEnabled = false
        }
        if mission.playerAttackSerial != lastBossPlayerStrike {
            lastBossPlayerStrike = mission.playerAttackSerial
            bossAttackPulse = 1
            bossVisualAttack = .shove
            if let target = mission.playerAttackPosition {
                let impact = CityArt.groundMarker(radius: 3, color: 0xDDB17A)
                impact.position = world(target, y: 0.12)
                addEffect(impact, for: 0.35)
            }
        }
        for (index, building) in mission.buildings.enumerated() {
            guard index >= previousBuildingHealth.count || previousBuildingHealth[index] != building.health,
                  CityLayout.downtown.buildings.indices.contains(index),
                  let entity = buildingEntities[index] else { continue }
            let lot = CityLayout.downtown.buildings[index]
            let surface = DestructionVisualPolicy.StrikeSurface(lot: lot, attacker: mission.position)
            let hit = index < previousBuildingHealth.count && previousBuildingHealth[index] > building.health
            let strike = hit ? building.lastStrike : nil
            destructionArt.update(index: index, lot: lot, health: building.health, maximum: building.maximumHealth,
                                  strike: strike, surface: surface, building: entity, root: root)
            if let strike {
                bossAttackPulse = 1
                bossVisualAttack = strike
                if strike == .fire { bossBreath.ignite(at: surface.point, in: root) }
            }
        }
        previousBuildingHealth = mission.buildings.map(\.health)
        let walking = mission.isMoving && mission.outcome == .playing &&
            mission.warningPosition == nil && bossAttackPulse < 0.12
        bossGait.advance(travel: travel, walking: walking, delta: delta)
        let pose = BossVisualMotion.pose(time: time, moving: mission.isMoving,
            warning: mission.warningPosition != nil, attack: bossVisualAttack, pulse: bossAttackPulse,
            healthPercent: mission.healthPercent, defeated: bossDefeatProgress, distanceWalked: bossGait.distance,
            windup: cue)
        boss.orientation = orientation(nextYaw) * simd_quatf(angle: pose.lean, axis: [1, 0, 0])
        bossRig.apply(pose, gait: bossGait, time: time)
        if bossDefeatProgress == 0 {
            bossRig.plantFeet(relativeTo: root)
        } else {
            // Keep the falling torso over the hips instead of sweeping the head
            // around a ground-level pivot and through the facade behind the boss.
            let hipHeight = bossRig.height * 0.56
            boss.position += orientation(nextYaw).act([0, 0, -hipHeight * sin(pose.fallPitch)])
        }
        bossRig.setChargeBand(BossVisualMotion.chargeBand(impending: cue?.attack,
            active: bossVisualAttack, pulse: bossAttackPulse, defeated: mission.outcome != .playing))
        if bossBreath.isActive {
            let origin = bossRig.breathOrigin(relativeTo: root) ?? world(mission.position, y: 12)
            bossBreath.step(origin: origin, delta: delta)
        }
    }

    private func moveCamera(focus: SIMD2<Float>, yaw: Float, pitch: Float, driving: Bool, altitude: Float, delta: Float) {
        // Blend the framing before clearance so walls can still retract the camera immediately.
        let previous = cameraDriveProgress ?? (driving ? 1 : 0)
        let step = max(0, delta) / 0.25
        let progress = driving ? min(1, previous + step) : max(0, previous - step)
        cameraDriveProgress = progress
        let blend = progress * progress * (3 - 2 * progress)
        func framing(_ walking: Float, _ seated: Float) -> Float {
            walking + (seated - walking) * blend
        }
        let height = framing(1.42, 1.25)
        let actual = world(focus,y:altitude+height)
        var smoothed = cameraFocus.map { $0 + (focus - $0) * min(1, delta * 12) } ?? focus
        if let previous = cameraFocus, simd_length_squared(focus-previous)>100 {
            smoothed=focus; cameraClearFraction=nil
        }
        if let previous = cameraLastAltitude, abs(previous-altitude)>5 { cameraClearFraction=nil }
        cameraLastAltitude=altitude
        // The anchor and the camera arm must use the same corner clearance.
        let anchor = CameraClearance.resolvedFocus(actual: actual,
            proposed: world(smoothed, y: altitude + height), layout: layout)
        smoothed = SIMD2(anchor.x, anchor.z)
        cameraFocus = smoothed
        let back = SIMD2<Float>(-sin(yaw), cos(yaw))
        let distance = framing(6.4, 8.1)
        let desired = anchor + world(back * (distance*cos(pitch)), y:distance*sin(pitch))
        let allowed = CameraClearance.fraction(from:anchor,to:desired,layout:layout)
        let fraction = CameraClearance.smoothedFraction(previous:cameraClearFraction,allowed:allowed,delta:delta)
        cameraClearFraction = fraction
        // When retracted, preserve height and aim toward the player rather than
        // looking through a wall toward the original distant composition point.
        let eye = anchor+(desired-anchor)*fraction+[0,0.12*(1-fraction),0]
        let target = world(smoothed - back * framing(6, 3) * fraction,
                           y: altitude + framing(0.30, 0.85))
        camera.look(at:target,from:eye,relativeTo:root)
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
        if loadPrimaryVehicle("mustang-gt-convertible") {
            primaryVehicleName = "Ford Mustang GT Convertible"
            return
        }
        if loadPrimaryVehicle("street-sedan") { return }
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

    private func loadPrimaryVehicle(_ name: String) -> Bool {
        guard let url = Bundle.main.url(forResource: name, withExtension: "usdz"),
              let model = try? Entity.load(contentsOf: url) else { return false }

        // Vehicle assets are authored in meters, Y up, nose -Z and ground at Y=0.
        let bounds = model.visualBounds(relativeTo: model)
        guard bounds.extents.z > bounds.extents.x,
              bounds.extents.x > bounds.extents.y,
              abs(bounds.min.y) < 0.04 else { return false }
        var anchors: [VehicleSeat: Entity] = [:]
        for seat in VehicleSeat.allCases {
            guard let anchor = model.findEntity(named: seat.rawValue) else { return false }
            anchors[seat] = anchor
        }
        let wheels: [(entity: Entity, front: Bool)] = ["front", "rear"].flatMap { axle in
            ["left", "right"].compactMap { side in
                guard let entity = model.findEntity(named: "wheel_\(axle)_\(side)") else { return nil }
                return (entity, axle == "front")
            }
        }
        guard wheels.count == 4 else { return false }
        car.addChild(model)
        primaryVehicleAsset = name
        if name == "mustang-gt-convertible" {
            seatAnchors = anchors
            leftDoor = model.findEntity(named: "door_left").map { VehiclePivot($0, relativeTo: car) }
            rightDoor = model.findEntity(named: "door_right").map { VehiclePivot($0, relativeTo: car) }
        }
        carWheels = wheels.map { (VehiclePivot($0.entity, relativeTo: car), $0.front) }
        let tireBounds = wheels[0].entity.visualBounds(relativeTo: model)
        wheelRadius = max(0.15, tireBounds.extents.y * 0.5)
        return true
    }

    private func updateCarWheels(_ state: CarState) {
        guard lastCarPosition != state.position || lastCarSteering != state.steeringAngle else { return }
        lastCarSteering = state.steeringAngle
        if let lastCarPosition, lastCarPosition != state.position {
            let facing = SIMD2<Float>(sin(state.yaw), -cos(state.yaw))
            let distance = simd_dot(state.position - lastCarPosition, facing)
            wheelRoll = (wheelRoll - distance / wheelRadius).remainder(dividingBy: 2 * .pi)
        }
        lastCarPosition = state.position
        let rolling = simd_quatf(angle: wheelRoll, axis: [1, 0, 0])
        for wheel in carWheels {
            let steering = simd_quatf(angle: wheel.front ? -state.steeringAngle : 0, axis: [0, 1, 0])
            wheel.pivot.rotate(steering * rolling, relativeTo: car)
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
        case pedestrian(Int)
    }

    let root = Entity()
#if DEBUG && targetEnvironment(simulator)
    var movingStrideTransfers: Int { human?.movingStrideTransfers ?? 0 }
#endif
    var isRigged: Bool { human != nil }
    var isRenderedSeated: Bool {
        root.isEnabled && isSeated && placementBlend == 0 && boarding == nil
            && root.orientation.act([0, 1, 0]).y > 0.995
    }
    private(set) var doorOpenness: Float = 0
    var boardingProgress: Float { (boarding?.elapsed ?? 0) / Boarding.duration }
    var markerHeight: Float {
        if isSeated { return seatedHeight + 0.07 }
        return human == nil ? 1.93 + torso.position.y : humanHeight + 0.12
    }
    private let torso = Entity()
    private let shadow = CityArt.groundMarker(radius: 0.39, color: 0x53636B)
    private var human: HumanAnimation?
    private struct CandidateFit: Decodable {
        let height: Float
        let seatHipHeight: Float
        let seatedHeight: Float
        let standingSideOffset: Float?
    }
    private static let candidateFits: [String: CandidateFit] = {
        guard let url = Bundle.main.url(forResource: "character-preview-fit", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let fits = try? JSONDecoder().decode([String: CandidateFit].self, from: data) else { return [:] }
        return fits
    }()
    private(set) var usesCandidateFit = false
    private var humanHeight: Float = 1.647
    private var seatHipHeight: Float = 0.528
    private var seatedHeight: Float = 1.294
    private var isSeated = false
    private var seatedAnchor: Entity?
    private var standingSideOffset: Float?
    private var boarding: Boarding?
    private var placementBlend: Float = 0
    private var fromPosition: SIMD3<Float> = .zero
    private var fromOrientation = simd_quatf(angle: 0, axis: [0, 1, 0])
    private var legs: [Entity] = []
    private var arms: [Entity] = []
    private var pedestrianElbows: [Entity] = []
    private var pedestrianJoints: [(knee: Entity, ankle: Entity)] = []
    private var wasBracing = false
    private var lastShielding: Float = 0

    private struct Boarding {
        static let duration: Float = 1.8
        let seat: Entity
        let entering: Bool
        let standingCorrection: SIMD3<Float>
        var elapsed: Float = 0
    }

    init(kind: Kind) {
        shadow.position.y = 0.023
        root.addChild(shadow)
        root.addChild(torso)

        switch kind {
        case .player:
            standingSideOffset = -0.864
            loadHuman("danya", fallback: .danya, height: 1.647)
        case .companion(.tolik):
            seatHipHeight = 0.517
            seatedHeight = 1.325
            standingSideOffset = 0.920
            loadHuman("tolik", fallback: .tolik, height: 1.758)
        case .companion(.roma):
            seatHipHeight = 0.569
            seatedHeight = 1.426
            loadHuman("roma", fallback: .roma, height: 1.895)
        case .robot:
            addRobot()
        case .pedestrian(let index):
            addPedestrian(index)
        }
    }

    func pose(phase: Float, stride: Float, lift: Float, shielding: Float = 0) {
        let step = sin(phase) * stride
        torso.position.y = lift + abs(step) * 0.12
        legs[0].orientation = simd_quatf(angle: step, axis: [1, 0, 0])
        legs[1].orientation = simd_quatf(angle: -step, axis: [1, 0, 0])
        poseArms(step: step, shielding: shielding)
    }

    private func poseArms(step: Float, shielding: Float) {
        let swing = step * 0.75 * (1 - shielding)
        let shoulder: Float = -0.08 + 2.04 * shielding
        arms[0].orientation = simd_quatf(angle: shoulder - swing, axis: [1, 0, 0])
        arms[1].orientation = simd_quatf(angle: shoulder + swing, axis: [1, 0, 0])
        if shielding != lastShielding {
            let bend = simd_quatf(angle: 1.30 * shielding, axis: [1, 0, 0])
            for elbow in pedestrianElbows { elbow.orientation = bend }
            lastShielding = shielding
        }
    }

    func posePedestrian(phase: Float, stride: Float, shielding: Float,
                        contact: PedestrianContactPose, rightKneeDown: Bool) {
        let bracing = contact.brace > 0
        if bracing || wasBracing {
            // Pitch about the hips. Tilting the root would lift the feet and shadow.
            let hip = SIMD3<Float>(0, PedestrianContactPose.hipHeight, 0)
            let rotation = simd_quatf(angle: contact.torsoPitch, axis: [1, 0, 0])
            torso.orientation = rotation
            torso.position = hip - rotation.act(hip) - SIMD3<Float>(0, contact.hipDrop, contact.hipForward)
            for (index, joints) in pedestrianJoints.enumerated() {
                let leg = contact.leg(trailing: (index == 1) == rightKneeDown)
                legs[index].orientation = simd_quatf(angle: leg.thigh - contact.torsoPitch, axis: [1, 0, 0])
                joints.knee.orientation = simd_quatf(angle: leg.shin - leg.thigh, axis: [1, 0, 0])
                joints.ankle.orientation = simd_quatf(angle: -leg.shin, axis: [1, 0, 0])
            }
            wasBracing = bracing
        }
        if bracing {
            poseArms(step: 0, shielding: max(shielding, contact.brace * 0.68))
        } else {
            pose(phase: phase, stride: stride, lift: 0, shielding: shielding)
        }
    }

    private func loadHuman(_ name: String, fallback: PhotoLook, height: Float) {
        guard let model = HumanAnimation(name) else {
            addPhotoHuman(fallback)
            return
        }
        human = model
        humanHeight = height
        if let fit = Self.candidateFits[name],
           (1.50...1.60).contains(fit.height),
           (0.30...0.70).contains(fit.seatHipHeight),
           (0.85...1.60).contains(fit.seatedHeight) {
            humanHeight = fit.height
            seatHipHeight = fit.seatHipHeight
            seatedHeight = fit.seatedHeight
            standingSideOffset = fit.standingSideOffset
            usesCandidateFit = true
        }
        root.addChild(model.entity)
    }

    func updateHuman(
        at position: SIMD3<Float>, orientation: simd_quatf, walkingSpeed: Float,
        hiddenInOtherVehicle: Bool, seat: Entity?, relativeTo scene: Entity, vehicleFacing: simd_quatf,
        allowsBoardingAnimation: Bool, delta: Float, phase: Float
    ) {
        let seated = human != nil && seat != nil
        let visible = !hiddenInOtherVehicle || seated
        if root.isEnabled != visible { root.isEnabled = visible }
        guard visible else {
            resetPlacement()
            return
        }

        var target = position
        var rotation = orientation
        if seated, let seat {
            // USD anchors locate the cushions. The imported mesh hierarchy can
            // carry its original basis, so character rotation follows the car.
            rotation = vehicleFacing
            target = seat.position(relativeTo: scene) - vehicleFacing.act([0, seatHipHeight, 0])
        }
        if seated != isSeated {
            fromPosition = root.position
            fromOrientation = root.orientation
            placementBlend = simd_distance(fromPosition, target) <= 3.5 ? 1 : 0
            boarding = nil
            if allowsBoardingAnimation, let human, standingSideOffset != nil,
               let anchor = seat ?? seatedAnchor {
                let levelStanding = outsidePosition(of: anchor, in: scene, facing: vehicleFacing, ground: position.y)
                let targetStanding = seated ? root.position : position
                let correction = targetStanding - levelStanding
                if simd_length(correction) <= 1.45 {
                    boarding = Boarding(seat: anchor, entering: seated, standingCorrection: correction)
                    human.startBoarding(entering: seated)
                    placementBlend = 0
                }
            }
            isSeated = seated
            seatedAnchor = seat
        }
        doorOpenness = 0
        if var motion = boarding, allowsBoardingAnimation, let human {
            motion.elapsed = min(Boarding.duration, motion.elapsed + delta)
            let progress = motion.elapsed / Boarding.duration
            let correction = motion.entering ? motion.standingCorrection : position - outsidePosition(
                of: motion.seat, in: scene, facing: vehicleFacing, ground: position.y
            )
            // The simulation may already send a passenger around the rear of
            // the car. Stop the door animation before it pulls the rig aft.
            let departureDrift = simd_length(correction - motion.standingCorrection)
            if progress < 1, departureDrift < 0.55 {
                let seatedFraction = motion.entering ? progress : 1 - progress
                let standingWeight = 1 - smoothStep(seatedFraction)
                let seatedRoot = motion.seat.position(relativeTo: scene) - vehicleFacing.act([0, seatHipHeight, 0])
                root.position = seatedRoot + (correction + [0, position.y - seatedRoot.y, 0]) * standingWeight
                root.orientation = vehicleFacing
                doorOpenness = smoothStep(progress / 0.10) * smoothStep((1 - progress) / 0.24)
                human.advanceBoarding(to: motion.elapsed)
                boarding = motion
                return
            }
        }
        boarding = nil
        if placementBlend > 0 {
            placementBlend = max(0, placementBlend - delta / 0.42)
            let progress = 1 - placementBlend
            let weight = smoothStep(progress)
            root.position = fromPosition + (target - fromPosition) * weight
            root.orientation = simd_slerp(fromOrientation, rotation, weight)
        } else {
            let current = root.transform
            if current.translation != target { root.position = target }
            if human != nil, !seated, delta > 0 {
                root.orientation = simd_slerp(current.rotation, rotation, min(1, delta * 12))
            } else {
                root.orientation = rotation
            }
        }
        let showShadow = !seated && human == nil
        if shadow.isEnabled != showShadow { shadow.isEnabled = showShadow }
        if let human {
            human.update(walkingSpeed: walkingSpeed, height: humanHeight, seated: seated)
        } else {
            pose(phase: phase, stride: walkingSpeed > 0.1 ? 0.52 : 0, lift: 0)
        }
    }

    private func outsidePosition(of seat: Entity, in scene: Entity, facing: simd_quatf, ground: Float) -> SIMD3<Float> {
        let offset = facing.act([standingSideOffset ?? 0, 0, 0])
        let standing = seat.position(relativeTo: scene) + offset
        return [standing.x, ground, standing.z]
    }

    private func smoothStep(_ value: Float) -> Float {
        let t = max(0, min(1, value))
        return t * t * (3 - 2 * t)
    }

    func resetPlacement() {
        isSeated = false
        seatedAnchor = nil
        boarding = nil
        doorOpenness = 0
        placementBlend = 0
    }

    func resetForMission() {
        resetPlacement()
        human?.resetForMission()
    }

    private enum PhotoLook { case danya, roma, tolik }

    private func addPhotoHuman(_ look: PhotoLook) {
        let skin: UInt32
        let hair: UInt32
        let shirt: UInt32
        let shorts: UInt32
        let width: Float
        switch look {
        case .danya:
            skin = 0xE4B18F; hair = 0x806044; shirt = 0xF2F1EA; shorts = 0x4F5962; width = 0.36
        case .roma:
            skin = 0xD8A17D; hair = 0x302824; shirt = 0x222225; shorts = 0x232427; width = 0.60
        case .tolik:
            skin = 0xE1AD8A; hair = 0x9A7951; shirt = 0x656467; shorts = 0x292B31; width = 0.41
        }

        let depth: Float = look == .roma ? 0.40 : 0.24
        part(torso, [width, 0.48, depth], [0, 1.15, 0], shirt, 0.095)
        part(torso, [width * 0.92, 0.10, depth], [0, 0.90, 0], shirt, 0.035)
        part(torso, [width * 0.82, 0.19, depth * 0.92], [0, 0.83, 0], shorts, 0.065)
        part(torso, [0.125, 0.15, 0.13], [0, 1.42, 0], skin, 0.055)
        part(torso, [0.16, 0.025, 0.14], [0, 1.393, -0.01], look == .danya ? 0xC8C8C5 : 0x343438, 0.010)

        if look == .danya {
            addPlayerHead(skin: skin, hair: hair)
        } else {
            addCompanionHead(look, skin: skin, hair: hair)
        }
        addBucketHat(look)

        let front = -depth / 2 - 0.002
        if look == .danya {
            // Checkerboard and blue graphic on the white T-shirt.
            for row in 0..<4 {
                for col in 0..<4 where (row + col) % 2 == 0 {
                    let x = (Float(col) - 1.5) * 0.043
                    let y = 1.29 - Float(row) * 0.044
                    part(torso, [0.041, 0.041, 0.006], [x, y, front], 0x303336, 0.002)
                }
            }
            for (x, y) in [(Float(-0.055), Float(1.205)), (0.015, 1.205), (0.055, 1.15), (-0.02, 1.15)] {
                part(torso, [0.065, 0.038, 0.010], [x, y, front - 0.009], 0x81B8D7, 0.009)
            }
            part(torso, [0.05, 0.036, 0.009], [-0.064, 1.29, front - 0.008], 0xE9B72F, 0.011)
            addBackpack(width: width, depth: depth)
        } else if look == .roma {
            for i in 0..<7 {
                let stripe = CityArt.roundedBox([0.017, 0.16, 0.009],
                    at: [(Float(i) - 3) * 0.039, 1.02 + Float(i % 3) * 0.022, front],
                    color: i % 2 == 0 ? 0x99999B : 0x5D6062, radius: 0.004)
                stripe.orientation = simd_quatf(angle: i % 2 == 0 ? 0.64 : -0.50, axis: [0, 0, 1])
                torso.addChild(stripe)
            }
            addBackpack(width: width, depth: depth)
        } else {
            let strap = CityArt.roundedBox([0.052, 0.46, 0.020], at: [0, 1.16, front - 0.014],
                                          color: 0x28282B, radius: 0.008)
            strap.orientation = simd_quatf(angle: -0.67, axis: [0, 0, 1])
            torso.addChild(strap)
            part(torso, [0.065, 0.050, 0.013], [0.05, 1.22, front - 0.029], 0x777B7E, 0.008)
            part(torso, [0.16, 0.19, 0.10], [-0.17, 0.94, -0.11], 0x262629, 0.028)
            part(torso, [0.12, 0.012, 0.012], [-0.17, 0.98, -0.166], 0x777B7E, 0.004)
        }

        for side: Float in [-1, 1] {
            let arm = limb(at: [side * width * 0.49, 1.32, 0])
            arms.append(arm)
            part(arm, [0.135, 0.21, 0.15], [side * 0.046, -0.075, 0], shirt, 0.055)
            if look == .tolik {
                part(arm, [0.046, 0.18, 0.016], [side * 0.064, -0.075, -0.073], 0xE4E3DD, 0.007)
            }
            part(arm, [0.096, 0.20, 0.105], [side * 0.059, -0.247, 0], skin, 0.044)
            part(arm, [0.10, 0.13, 0.105], [side * 0.060, -0.390, -0.019], skin, 0.045)
            part(arm, [0.085, 0.10, 0.075], [side * 0.06, -0.472, -0.038], skin, 0.030)
            part(arm, [0.029, 0.051, 0.040], [side * 0.024, -0.444, -0.066], skin, 0.012)

            let leg = limb(at: [side * width * 0.26, 0.84, 0])
            legs.append(leg)
            let thigh: Float = look == .roma ? 0.235 : 0.16
            part(leg, [thigh, 0.39, 0.20], [0, -0.17, 0], shorts, 0.060)
            part(leg, [thigh * 0.98, 0.035, 0.20], [0, -0.355, 0], look == .danya ? 0x626E77 : 0x383A3D, 0.013)
            part(leg, [0.12, 0.33, 0.125], [0, -0.51, 0.005], skin, 0.052)
            if look != .danya {
                part(leg, [0.123, 0.12, 0.135], [0, -0.675, 0.005], look == .tolik ? 0xEFEEE7 : 0xAEB0B2, 0.025)
                if look == .tolik {
                    part(leg, [0.035, 0.022, 0.009], [0.02, -0.66, -0.064], 0xD75B42, 0.004)
                }
            }
            let shoe: UInt32 = look == .danya ? 0x26333B : 0x26272B
            part(leg, [0.156, 0.103, 0.245], [0, -0.775, -0.045], shoe, 0.042)
            part(leg, [0.161, 0.027, 0.251], [0, -0.817, -0.045], 0x424448, 0.011)
            if look == .danya {
                for i in 0..<3 {
                    part(leg, [0.018, 0.008, 0.018], [(Float(i) - 1) * 0.035, -0.722, -0.098], 0x111C24, 0.003)
                }
            } else {
                for i in 0..<3 {
                    part(leg, [0.069, 0.009, 0.013], [0, -0.719, -0.033 - Float(i) * 0.027], 0x626266, 0.003)
                }
                if look == .tolik {
                    part(leg, [0.027, 0.025, 0.047], [side * 0.077, -0.77, -0.075], 0xE47B3A, 0.007)
                }
            }
        }
    }

    private func addBackpack(width: Float, depth: Float) {
        let color: UInt32 = 0x292D32
        part(torso, [width * 0.79, 0.39, 0.17], [0, 1.15, depth / 2 + 0.064], color, 0.06)
        part(torso, [width * 0.64, 0.18, 0.05], [0, 1.075, depth / 2 + 0.152], 0x363A40, 0.028)
        part(torso, [width * 0.48, 0.011, 0.012], [0, 1.145, depth / 2 + 0.18], 0x76797D, 0.004)
        for side: Float in [-1, 1] {
            part(torso, [0.052, 0.35, 0.030], [side * width * 0.36, 1.19, -depth / 2 - 0.015], color, 0.013)
            part(torso, [0.055, 0.065, 0.27], [side * width * 0.36, 1.36, 0.015], color, 0.023)
        }
    }

    private func faceOval(_ center: SIMD3<Float>, _ radii: SIMD3<Float>, _ tint: UInt32, tilt: Float = 0) {
        let entity = CityArt.sphere(radius: 0.20, color: tint)
        entity.position = center
        entity.scale = radii / 0.20
        entity.orientation = simd_quatf(angle: tilt, axis: [0, 0, 1])
        torso.addChild(entity)
    }

    private func addCompanionHead(_ look: PhotoLook, skin: UInt32, hair: UInt32) {
        let w: Float = look == .roma ? 0.190 : 0.151
        faceOval([0, 1.62, 0], [w, 0.199, 0.164], skin)
        faceOval([0, 1.525, -0.025], [w * 0.76, 0.085, 0.131], skin)
        faceOval([0, 1.605, -0.162], [0.025, 0.043, 0.035], skin)
        faceOval([0, 1.548, -0.151], [0.058, 0.016, 0.013], 0x995D50)
        faceOval([0, 1.553, -0.163], [0.042, 0.008, 0.004], 0xF3EAE0)
        faceOval([0, 1.755, 0.04], [w * 0.99, 0.079, 0.14], hair)
        for side: Float in [-1, 1] {
            faceOval([side * w, 1.61, 0], [0.025, 0.048, 0.031], skin)
            faceOval([side * w, 1.615, -0.017], [0.011, 0.024, 0.012], 0xBB806A)
            faceOval([side * 0.067, 1.65, -0.149], [0.033, 0.017, 0.018], 0xF2E8D9)
            faceOval([side * 0.067, 1.65, -0.168], [0.013, 0.014, 0.005], look == .roma ? 0x4A382E : 0x777D61)
            faceOval([side * 0.067, 1.65, -0.173], [0.006, 0.008, 0.004], 0x282528)
            faceOval([side * 0.067, 1.686, -0.145], [0.038, 0.008, 0.012], hair, tilt: side * 0.12)
            faceOval([side * w * 0.86, 1.728, 0.029], [0.025, 0.052, 0.085], hair)
            if look == .roma {
                part(torso, [0.122, 0.079, 0.025], [side * 0.071, 1.655, -0.179], 0x1E2227, 0.020)
                part(torso, [0.105, 0.061, 0.014], [side * 0.071, 1.655, -0.197], 0xB92E20, 0.016)
                let shine = CityArt.roundedBox([0.071, 0.018, 0.006], at: [side * 0.072, 1.666, -0.206],
                                                color: 0xFF9C39, radius: 0.003)
                shine.orientation = simd_quatf(angle: 0.30, axis: [0, 0, 1])
                torso.addChild(shine)
                part(torso, [0.017, 0.015, 0.16], [side * 0.145, 1.666, -0.082], 0x1E2227, 0.005)
            }
        }
        if look == .roma {
            part(torso, [0.043, 0.015, 0.023], [0, 1.66, -0.189], 0x1E2227, 0.005)
        }
    }

    // Lightweight, closed surface of revolution: a sloping brim, crown and seam.
    private func addBucketHat(_ look: PhotoLook) {
        let scale: Float = look == .roma ? 1.08 : 1.0
        let profile: [SIMD2<Float>] = [
            [0.002, 1.757], [0.178, 1.754], [0.226, 1.711], [0.228, 1.719],
            [0.172, 1.790], [0.158, 1.873], [0.128, 1.899], [0.002, 1.905]
        ]
        let sides = 32
        var positions: [SIMD3<Float>] = []
        var normals: [SIMD3<Float>] = []
        var indices: [UInt32] = []
        for i in profile.indices {
            let prev = profile[max(0, i - 1)]
            let next = profile[min(profile.count - 1, i + 1)]
            let dr = (next.x - prev.x) * scale
            let dy = next.y - prev.y
            let r = profile[i].x * scale
            for j in 0..<sides {
                let angle = 2 * Float.pi * Float(j) / Float(sides)
                let c = cos(angle), sn = sin(angle)
                positions.append([r * c, profile[i].y, r * sn])
                normals.append(simd_normalize(SIMD3<Float>(dy * c, -dr, dy * sn)))
            }
        }
        for i in 0..<(profile.count - 1) {
            for j in 0..<sides {
                let a = UInt32(i * sides + j)
                let b = UInt32(i * sides + (j + 1) % sides)
                let c = a + UInt32(sides)
                let d = b + UInt32(sides)
                indices += [a, c, b, b, c, d]
            }
        }
        var descriptor = MeshDescriptor()
        descriptor.positions = MeshBuffers.Positions(positions)
        descriptor.normals = MeshBuffers.Normals(normals)
        descriptor.primitives = .triangles(indices)
        if let mesh = try? MeshResource.generate(from: [descriptor]) {
            let material = SimpleMaterial(color: CityArt.color(0xEBC22B), roughness: 0.92, isMetallic: false)
            torso.addChild(ModelEntity(mesh: mesh, materials: [material]))
        } else {
            faceOval([0, 1.817, 0], [0.17 * scale, 0.091, 0.17 * scale], 0xEBC22B)
            faceOval([0, 1.738, 0], [0.226 * scale, 0.021, 0.226 * scale], 0xEBC22B)
        }
        part(torso, [0.047, 0.032, 0.012], [0, 1.828, -0.169 * scale], 0xF6D95A, 0.005)
        part(torso, [0.025, 0.010, 0.009], [0, 1.829, -0.178 * scale], 0x534D2F, 0.003)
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

    func aim(recoil: Float) {
        if recoil > 0, arms.count > 1 {
            arms[1].orientation = simd_quatf(angle: 1.35 + recoil * 0.28, axis: [1,0,0])
        }
    }

    private func addPedestrian(_ i: Int) {
        let shirts: [UInt32] = [0x486B8D,0x94604A,0x758965,0xDDD6C5,0x584C68]
        let skin: UInt32 = i % 3 == 0 ? 0xAE7959 : 0xDDB090
        let shirt = shirts[i % shirts.count]
        // Keep the neck and waistband connected as the hips and shoulders turn.
        part(torso, [0.14,0.16,0.14], [0,1.42,0], skin, 0.045)
        part(torso, [0.36,0.14,0.22], [0,0.86,0], 0x40464B, 0.05)
        part(torso, [0.39,0.52,0.26], [0,1.14,0], shirt, 0.08)
        faceOval([0,1.62,0], [0.15,0.19,0.15], skin)
        faceOval([0,1.74,0.02], [0.16,0.075,0.15], 0x45362B)
        for side: Float in [-1,1] {
            let a = limb(at:[side * 0.22,1.32,0]); arms.append(a)
            part(a,[0.11,0.25,0.12],[0,-0.10,0],shirt,0.03)
            let elbow = Entity()
            elbow.position = [0, -0.21, 0]
            a.addChild(elbow)
            pedestrianElbows.append(elbow)
            part(elbow,[0.09,0.24,0.10],[0,-0.12,0],skin,0.03)
            let segment = PedestrianContactPose.segment
            let thigh = limb(at: [side * 0.10, PedestrianContactPose.hipHeight, 0])
            legs.append(thigh)
            part(thigh, [0.15,segment + 0.04,0.17], [0,-segment / 2,0], 0x40464B, 0.04)
            let knee = Entity()
            knee.position = [0,-segment,0]
            thigh.addChild(knee)
            part(knee, [0.14,segment,0.14], [0,-segment / 2 + 0.02,0], 0x40464B, 0.035)
            let ankle = Entity()
            ankle.position = [0,-segment,0]
            knee.addChild(ankle)
            part(ankle, [0.16,0.10,0.25], [0,0,-0.05], 0x303034, 0.025)
            pedestrianJoints.append((knee, ankle))
        }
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
