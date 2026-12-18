import Foundation

public struct PlayerState: Sendable {
    public static let maximumHealth = 100
    public internal(set) var position: SIMD2<Float>
    public internal(set) var yaw: Float = 0
    public internal(set) var health = PlayerState.maximumHealth
}

public struct CarState: Sendable {
    public internal(set) var position: SIMD2<Float>
    public internal(set) var yaw: Float = 0
    public internal(set) var speed: Float = 0
    public internal(set) var altitude: Float = 0
    public internal(set) var verticalSpeed: Float = 0
    public internal(set) var condition: Int = 100
    public internal(set) var damagePanels = VehicleDamage.Panels()
    /// Front-wheel angle in radians, positive to the driver's right.
    public internal(set) var steeringAngle: Float = 0
}

public enum VehicleID: CaseIterable, Hashable, Sendable {
    case cityCar
    case ferrari
    case gelandewagen
    case lada
    case zhiguli
    case bentley
    case monsterJeep
    case tank
    case helicopter
}

public struct EnemyState: Identifiable, Sendable {
    public let id: Int
    public internal(set) var position: SIMD2<Float>
    public internal(set) var yaw: Float = 0
    public internal(set) var health = 2
}

public struct PickupState: Identifiable, Sendable {
    public let id: Int
    public let position: SIMD2<Float>
    public let amount: Int
}

public enum GameEvent: Equatable, Sendable {
    case shot(origin: SIMD2<Float>, end: SIMD2<Float>, hitEnemy: Bool)
    case collected(amount: Int)
    case damaged(amount: Int)
}

/// Fictional anti-monster equipment; values are game balance only.
public enum BossBlaster: String, CaseIterable, Hashable, Sendable {
    case pulse, rapid, charged

    public var displayName: String {
        switch self {
        case .pulse: "Импульс"
        case .rapid: "Скоростной"
        case .charged: "Мощный"
        }
    }

    public var price: Int {
        switch self {
        case .pulse: 0
        case .rapid: 100
        case .charged: 75
        }
    }

    var damage: Int {
        switch self {
        case .pulse: 1
        case .rapid: 1
        case .charged: 6
        }
    }

    var cooldown: Float {
        switch self {
        case .pulse: 0.23
        case .rapid: 0.15
        case .charged: 0.95
        }
    }
}

public struct GameState: Sendable {
    static let playerRadius: Float = 0.42
    static let carRadius: Float = 1.85
    private static let brakingRate: Float = 16
    private static let enemyRadius: Float = 0.54
    private static let shotRange: Float = 28
    public static let liptonShopPosition = SIMD2<Float>(10.8, 17)
    public static let liptonPrice = 10
    public static let weaponShopPosition = SIMD2<Float>(-6.5, -84)
    public static let weaponPrice = 100

    public private(set) var layout: CityLayout
    public internal(set) var player = PlayerState(position: SIMD2(0, 20))
    public internal(set) var car: CarState {
        get { vehicle(.cityCar) }
        set { fleet[.cityCar] = newValue }
    }
    public internal(set) var ferrari: CarState {
        get { vehicle(.ferrari) }
        set { fleet[.ferrari] = newValue }
    }
    public internal(set) var drivenVehicle: VehicleID?
    public internal(set) var money = 0
    public private(set) var liptonCount = 0
    public private(set) var upgradedWeapon = false
    public private(set) var selectedBlaster: BossBlaster = .pulse
    public private(set) var ownedBlasters: Set<BossBlaster> = [.pulse]

    public func canSelectBlaster(_ blaster: BossBlaster) -> Bool {
        bossMission != nil && isNearWeaponShop &&
            (ownedBlasters.contains(blaster) || money >= blaster.price)
    }

    @discardableResult
    public mutating func selectBlaster(_ blaster: BossBlaster) -> Bool {
        guard canSelectBlaster(blaster) else { return false }
        if !ownedBlasters.contains(blaster) {
            money -= blaster.price
            ownedBlasters.insert(blaster)
        }
        selectedBlaster = blaster
        if blaster == .rapid { upgradedWeapon = true }
        return true
    }

    public var isNearWeaponShop: Bool { !isDriving && !isGameOver && !isVictory && length(player.position - Self.weaponShopPosition) <= 3 }
    public var canBuyWeapon: Bool { isNearWeaponShop && !upgradedWeapon && money >= Self.weaponPrice }
    @discardableResult public mutating func buyWeapon() -> Bool {
        if bossMission != nil { return selectBlaster(.rapid) }
        guard canBuyWeapon else { return false }; money -= Self.weaponPrice; upgradedWeapon = true; return true
    }
    public internal(set) var enemies: [EnemyState]
    public internal(set) var pickups: [PickupState]
    public let totalEnemies: Int
    /// Opt-in while the Godzilla scene and HUD are being integrated.
    public private(set) var bossMission: BossMission?

    private var fleet = Traffic.initialFleet
    private var crowd: PedestrianCrowd
    public var pedestrians: [PedestrianState] { crowd.members }
    public var pedestrianTickFraction: Float { crowd.tickFraction }
    private var traffic: Traffic
    private var friends = CompanionGroup()
    private var fireCooldown: Float = 0
    private var damageCooldown: Float = 0

    public var enemiesDefeated: Int { totalEnemies - enemies.count }
    public var isGameOver: Bool {
        player.health == 0 || bossMission?.outcome == .lostCity || bossMission?.outcome == .lostTime
    }
    public var isVictory: Bool {
        guard !isGameOver else { return false }
        if let bossMission { return bossMission.outcome == .won }
        return enemies.isEmpty && pickups.isEmpty
    }
    public var isDriving: Bool { drivenVehicle != nil }
    public var activeCar: CarState? { drivenVehicle.map(vehicle) }
    public var companions: [CompanionState] { friends.members }
    public var occupiedSeats: [VehicleSeat: VehicleOccupant] {
        drivenVehicle == .cityCar ? VehicleSeat.cityCarOccupants : [:]
    }
    public var isNearLiptonShop: Bool {
        !isDriving && !isGameOver && !isVictory && length(player.position - Self.liptonShopPosition) <= 2.5
    }
    public var canBuyLipton: Bool { isNearLiptonShop && money >= Self.liptonPrice }

    public var nearbyVehicle: VehicleID? {
        guard !isDriving, !isGameOver, !isVictory else { return nil }

        var nearest: VehicleID?
        var nearestDistance: Float = 3.5
        for id in VehicleID.allCases {
            let target = vehicle(id).position
            let offset = target - player.position
            let distance = length(offset)
            guard distance <= nearestDistance,
                  layout.clearDistance(from: player.position, direction: offset, maximum: distance,
                                       padding: Self.playerRadius) >= distance - 0.001,
                  !approachCrossesCharacter(from: player.position, to: target),
                  !doorPathCrossesVehicle(from: player.position,
                                          direction: distance > 0 ? offset / distance : .zero,
                                          distance: distance, except: id) else { continue }
            nearest = id
            nearestDistance = distance
        }
        return nearest
    }

    public var canEnterCar: Bool { nearbyVehicle.map { !isVehicleCruising($0) } ?? false }
    public var canStopNearbyVehicle: Bool { nearbyVehicle.map(isVehicleCruising) ?? false }

    public var canExitCar: Bool {
        guard let id = drivenVehicle, !isGameOver, !isVictory else { return false }
        return exitPosition(from: vehicle(id), vehicleID: id) != nil
    }

    public init(bossMissionEnabled: Bool = false, bossHealth: Int = 100,
                bossDuration: Float = 600, bossLoseAtTimeout: Bool = true,
                bossStart: SIMD2<Float> = SIMD2(0,-42)) {
        traffic = Traffic(roundTurns: bossMissionEnabled)
        layout = .downtown
        crowd = PedestrianCrowd(layout: .downtown, fleet: Traffic.initialFleet, enabled: bossMissionEnabled)
        let start = bossStart.x.isFinite && bossStart.y.isFinite ? bossStart : SIMD2<Float>(0,-42)
        bossMission = bossMissionEnabled ? BossMission(
            buildings: layout.buildings.map { .init(lot: $0) },
            position: start, duration: bossDuration, health: bossHealth,
            loseAtTimeout: bossLoseAtTimeout) : nil
        let enemyPositions: [SIMD2<Float>] = [
            SIMD2(0, -7), SIMD2(-28, -1), SIMD2(26, 1),
            SIMD2(-2, 40), SIMD2(41, 19), SIMD2(-37, -42),
        ]
        enemies = bossMissionEnabled ? [] : enemyPositions.enumerated().map { EnemyState(id: $0.offset, position: $0.element) }
        totalEnemies = enemies.count

        let cashPositions: [SIMD2<Float>] = [
            SIMD2(0, 16), SIMD2(12, 0), SIMD2(32, 0), SIMD2(-20, 0),
            SIMD2(42, 32), SIMD2(-42, 18), SIMD2(-15, -42), SIMD2(0, -33),
        ]
        pickups = cashPositions.enumerated().map { PickupState(id: $0.offset, position: $0.element, amount: 25) }
    }

    public func vehicle(_ id: VehicleID) -> CarState {
        // Every case has a fixed spawn in Traffic.initialFleet.
        fleet[id]!
    }

#if DEBUG && targetEnvironment(simulator)
    public static func prepareWalkingRoutes() {
        _ = CompanionRoute.downtown
    }
#endif

#if DEBUG
    /// Start the simulator fixture within interaction range of the parked jeep.
    public mutating func prepareMonsterJeepCapture() {
        player.position = vehicle(.monsterJeep).position + [0, 2.65]
    }
#endif

    public func isVehicleCruising(_ id: VehicleID) -> Bool { traffic.isCruising(id) }

    @discardableResult
    public mutating func buyLipton() -> Bool {
        guard canBuyLipton else { return false }
        money -= Self.liptonPrice
        liptonCount += 1
        return true
    }

    @discardableResult
    public mutating func update(
        deltaTime: Float,
        movement: SIMD2<Float>,
        cameraYaw: Float,
        fire: Bool = false,
        interact: Bool = false
    ) -> [GameEvent] {
        guard !isGameOver, !isVictory, deltaTime.isFinite, deltaTime > 0 else { return [] }

        if interact { toggleDriving() }

        let inputLength = length(movement)
        let input = inputLength.isFinite ? movement / max(1, inputLength) : .zero
        let lookYaw = cameraYaw.isFinite ? cameraYaw : player.yaw
        let duration = min(deltaTime, 0.1)
        let stepCount = Int(ceil(duration * 60))
        let step = duration / Float(stepCount)
        var events: [GameEvent] = []

        for _ in 0..<stepCount {
            let previousPosition = player.position
            fireCooldown = max(0, fireCooldown - step)
            damageCooldown = max(0, damageCooldown - step)

            if let drivenVehicle {
                drive(drivenVehicle, input: input, deltaTime: step)
                if (drivenVehicle == .tank || (bossMission != nil && drivenVehicle == .helicopter)) && fire && fireCooldown == 0 {
                    events.append(shoot(cameraYaw: bossMission != nil ? lookYaw : player.yaw))
                }
            } else {
                walk(input, cameraYaw: lookYaw, deltaTime: step)
                if fire && fireCooldown == 0 {
                    events.append(shoot(cameraYaw: lookYaw))
                } else if fire {
                    player.yaw = lookYaw
                }
            }

            let aboveTraffic = drivenVehicle == .helicopter && vehicle(.helicopter).altitude >= 3
            traffic.update(fleet: &fleet, layout: layout, player: aboveTraffic ? nil : player.position, deltaTime: step,
                           crowd: crowd.members)
            if bossMission != nil {
                advanceBossMission(step:step,events:&events)
            } else {
                moveEnemies(deltaTime:step,events:&events)
            }
            crowd.update(delta: step, layout: layout, fleet: fleet,
                         player: isDriving ? nil : player.position,
                         companions: isDriving ? [] : friends.members,
                         boss: bossMission?.outcome == .playing ? bossMission?.position : nil,
                         danger: bossMission?.pedestrianDanger, collapse: bossMission?.collapsingFootprint)
            let ride = drivenVehicle.map { ($0, vehicle($0)) }
            friends.update(leaderFrom: previousPosition, to: player.position, ride: ride,
                           cars: VehicleID.allCases.map { vehicle($0).position }, enemies: enemies.map(\.position),
                           pedestrians: crowd.members, deltaTime: step)
            if isGameOver || isVictory { break }
            collectPickups(events: &events)
            if isGameOver || isVictory { break }
        }
        return events
    }

    // Keep the mission mutation and its borrowed array storage outside the
    // large update loop. Xcode 16.4's release ownership pass crashed there.
    @inline(never)
    private mutating func advanceBossMission(step: Float, events: inout [GameEvent]) {
        guard var mission = bossMission else { return }
        let previousStrike = mission.playerAttackSerial
        let pursuitPosition: SIMD2<Float>? = (activeCar?.altitude ?? 0) < 12 ? player.position : nil
        var visible = false
        if let target = pursuitPosition {
            let offset = mission.position - target
            let distance = length(offset)
            visible = distance < 0.01 || layout.clearDistance(from:target,direction:offset,
                maximum:distance) >= distance - 0.12
        }
        let impacts = mission.advance(deltaTime:step,playerPosition:pursuitPosition,playerVisible:visible)
        bossMission = mission
        if impacts.contains(where: { $0.destroyed }) {
            let original = CityLayout.downtown
            var standing: [BuildingLot] = []
            for (index,lot) in original.buildings.enumerated() {
                if mission.buildings[index].health > 0 { standing.append(lot) }
            }
            layout = CityLayout(halfExtent:original.halfExtent,roadCenters:original.roadCenters,
                                roadWidth:original.roadWidth,buildings:standing)
        }
        guard damageCooldown == 0, pursuitPosition != nil, mission.outcome == .playing else { return }
        let directStrike = mission.playerAttackSerial != previousStrike
        let nearbyImpact = !impacts.isEmpty && visible && length(player.position-mission.position) < 8
        guard (directStrike && mission.playerAttackHit) || nearbyImpact else { return }
        let damage = min(player.health,directStrike ? (isDriving ? 10 : 20) : (isDriving ? 5 : 10))
        player.health -= damage
        if let id = drivenVehicle {
            var damagedVehicle = vehicle(id)
            let impactDamage = directStrike ? 15 : 6
            damagedVehicle.condition = VehicleDamage.afterImpact(condition:damagedVehicle.condition,
                damage:impactDamage)
            damagedVehicle.damagePanels.record(impactDamage, toward: mission.position - damagedVehicle.position,
                                               yaw: damagedVehicle.yaw)
            updateVehicle(id,to:damagedVehicle)
        }
        damageCooldown = 1.5
        events.append(.damaged(amount:damage))
    }

    private mutating func toggleDriving() {
        if let id = drivenVehicle {
            var vehicle = vehicle(id)
            guard let position = exitPosition(from: vehicle, vehicleID: id) else { return }
            player.position = position
            player.yaw = vehicle.yaw
            vehicle.speed = 0
            vehicle.steeringAngle = 0
            vehicle.verticalSpeed = 0
            updateVehicle(id, to: vehicle)
            drivenVehicle = nil
        } else if let id = nearbyVehicle {
            if traffic.isCruising(id) {
                traffic.requestStop(id, vehicle: vehicle(id), layout: layout)
                return
            }
            let selected = vehicle(id)
            drivenVehicle = id
            player.position = selected.position
            player.yaw = selected.yaw
        }
    }

    private func exitPosition(from vehicle: CarState, vehicleID: VehicleID) -> SIMD2<Float>? {
        guard abs(vehicle.speed) < 1.8, vehicle.altitude == 0 else { return nil }

        let facing = forward(vehicle.yaw)
        let right = SIMD2(-facing.y, facing.x)
        let driverOnLeft = vehicleID == .cityCar
        let doorSide = driverOnLeft ? -right : right
        let sideOffset = Self.carRadius + Self.playerRadius + 0.3
        let endOffset = driverOnLeft ? CityCarFootprint.halfLength + Self.playerRadius + 0.3 : sideOffset
        let normalOffsets = [(doorSide, sideOffset), (-doorSide, sideOffset), (facing, endOffset), (-facing, endOffset)]
        let compactSide = CityCarFootprint.halfWidth + Self.playerRadius + 0.3
        let compactOffsets = driverOnLeft ? [(doorSide, compactSide), (-doorSide, compactSide)] : []
        for (direction, offset) in normalOffsets + compactOffsets {
            let position = vehicle.position + direction * offset
            if isClearForPlayer(at: position),
               !approachCrossesCharacter(from: vehicle.position, to: position),
               !doorPathCrossesVehicle(from: vehicle.position, direction: direction, distance: offset, except: vehicleID),
               layout.clearDistance(from: vehicle.position, direction: direction, maximum: offset,
                                    padding: Self.playerRadius) >= offset - 0.001 {
                return position
            }
        }
        return nil
    }

    /// The endpoint may be clear even when the door path crosses another vehicle.
    private func doorPathCrossesVehicle(
        from origin: SIMD2<Float>, direction: SIMD2<Float>, distance: Float, except vehicleID: VehicleID
    ) -> Bool {
        let clearance = Self.playerRadius + Self.carRadius
        return VehicleID.allCases.contains { id in
            guard id != vehicleID else { return false }
            let other = vehicle(id)
            guard other.altitude < 3 else { return false }
            if id == .cityCar {
                return CityCarFootprint(center: other.position, yaw: other.yaw)
                    .crossesPath(from: origin, direction: direction, distance: distance, radius: Self.playerRadius)
            }
            let relative = other.position - origin
            let progress = max(0, min(distance, dot(relative, direction)))
            let separation = relative - progress * direction
            return dot(separation, separation) < clearance * clearance
        }
    }

    private func approachCrossesCharacter(from start: SIMD2<Float>, to end: SIMD2<Float>) -> Bool {
        let offset = end - start
        let squaredDistance = dot(offset, offset)
        func crosses(_ character: SIMD2<Float>, radius: Float) -> Bool {
            let relative = character - start
            let fraction = squaredDistance > 0 ? min(1, max(0, dot(relative, offset) / squaredDistance)) : 0
            let separation = relative - offset * fraction
            let clearance = Self.playerRadius + radius
            return dot(separation, separation) < clearance * clearance
        }
        return crowd.members.contains { crosses($0.position, radius: PedestrianCrowd.radius) } ||
            enemies.contains { crosses($0.position, radius: Self.enemyRadius) }
    }

    private mutating func drive(_ id: VehicleID, input: SIMD2<Float>, deltaTime: Float) {
        var current = vehicle(id)
        if id == .helicopter {
            current = Self.advanceHelicopter(current, input: input, delta: deltaTime, layout: layout) { position in
                layout.isClear(at: position, radius: HelicopterFlight.clearanceRadius) &&
                    isClearOfCars(at: position, radius: HelicopterFlight.clearanceRadius, except: id) &&
                    !crowd.members.contains { length($0.position - position) < HelicopterFlight.clearanceRadius + PedestrianCrowd.radius }
            }
            // Near ground level retain the existing vehicle collision constraint.
            if current.altitude < 3 && (!isClearOfCars(at: current.position, radius: Self.carRadius, except: id) ||
                crowd.obstructs(current.position, yaw: current.yaw, primary: false)) {
                current.position = vehicle(id).position
                current.speed = 0
            }
            updateVehicle(id, to: current); player.position = current.position; player.yaw = current.yaw
            return
        }
        // If a reversal crosses zero within this step, brake to rest first.
        // Only the remaining time can accelerate the car under its own power.
        var remaining = deltaTime
        if current.speed * input.y < 0 {
            let stopTime = abs(current.speed) / Self.brakingRate
            if stopTime < deltaTime {
                driveOnGround(id, car: &current, input: [input.x, 0], deltaTime: stopTime)
                remaining -= stopTime
            }
        }
        driveOnGround(id, car: &current, input: input, deltaTime: remaining)
        updateVehicle(id, to: current)
        player.position = current.position
        player.yaw = current.yaw
    }

    private mutating func driveOnGround(_ id: VehicleID, car current: inout CarState,
                                        input: SIMD2<Float>, deltaTime: Float) {
        let previousSpeed = current.speed
        let reverseSpeed: Float = id == .ferrari ? 7 : 6
        let power = bossMission != nil ? VehicleDamage.powerFactor(condition: current.condition) : 1
        let targetSpeed = (input.y >= 0 ? input.y * id.maximumSpeed : input.y * reverseSpeed) * power
        let slowing = abs(targetSpeed) < abs(current.speed) || current.speed * targetSpeed < 0
        let acceleration: Float = slowing ? Self.brakingRate : (id == .ferrari ? 15 : 11) * power
        current.speed = approach(current.speed, target: targetSpeed, step: acceleration * deltaTime)

        let yawChange: Float
        let slipAngle: Float
        let travelSpeed = (previousSpeed + current.speed) / 2
        if id == .tank {
            yawChange = input.x * max(-1, min(travelSpeed / 5, 1)) * 1.65 * deltaTime
            slipAngle = 0
        } else {
            let relativeSpeed = travelSpeed / 12
            let steeringHealth = bossMission != nil ? VehicleDamage.steeringFactor(condition: current.condition) : 1
            let steeringLimit = 0.53 * steeringHealth / (1 + relativeSpeed * relativeSpeed)
            current.steeringAngle = approach(current.steeringAngle, target: input.x * steeringLimit, step: 3.2 * deltaTime)
            let wheelbase: Float = id == .monsterJeep ? 3.15 : 2.72
            let curvature = tan(current.steeringAngle)
            // The state tracks the center between the axles, not the rear axle.
            slipAngle = atan(0.5 * curvature)
            yawChange = travelSpeed * cos(slipAngle) * curvature / wheelbase * deltaTime
        }

        let nextYaw = (current.yaw + yawChange).remainder(dividingBy: 2 * .pi)
        let course = current.yaw + yawChange / 2 + slipAngle
        let nextPosition = current.position + forward(course) * (travelSpeed * deltaTime)

        let pedestrianBlocks = crowd.obstructs(nextPosition, yaw: nextYaw, primary: id == .cityCar)
        if !pedestrianBlocks && canDrive(id, to: nextPosition, yaw: nextYaw) {
            current.position = nextPosition
            current.yaw = nextYaw
        } else {
            if pedestrianBlocks {
                crowd.alertContact(at: nextPosition, yaw: nextYaw, primary: id == .cityCar,
                                   speed: travelSpeed, course: course)
            } else if bossMission != nil {
                // Use the surface actually contacted by the street car.
                // Keep the leading-end fallback for unclassified contacts.
                var contact: SIMD2<Float>?
                if id == .cityCar {
                    let body = CityCarFootprint(center: nextPosition, yaw: nextYaw)
                    contact = body.buildingImpact(in: layout)
                        ?? layout.boundaryImpact(at: nextPosition, bounds: body.bounds)
                    if contact == nil, let obstacle = primaryCarOverlappingVehicle(body) {
                        contact = body.contactNormal(at: obstacle)
                    }
                } else if id != .tank {
                    contact = layout.circularBuildingImpact(at: nextPosition, radius: Self.carRadius)
                        ?? layout.boundaryImpact(at: nextPosition, bounds: SIMD2(repeating: Self.carRadius))
                        ?? circularCarImpact(at: nextPosition, except: id)
                }
                let direction = forward(course) * (travelSpeed < 0 ? -1 : 1)
                let alignment = contact.map { dot(direction, $0) } ?? 1
                let severity = VehicleDamage.collisionDamage(speed: travelSpeed, armored: id == .tank,
                                                             surfaceAlignment: alignment)
                current.condition = VehicleDamage.afterImpact(condition: current.condition, damage: severity)
                current.damagePanels.record(severity, toward: contact ?? (nextPosition - current.position),
                                            yaw: nextYaw)
            }
            // At the next substep the car starts from rest, so holding the
            // joystick against a wall cannot repeatedly apply a full-speed impact.
            current.speed = 0
        }
    }

    static func advanceHelicopter(_ original: CarState, input: SIMD2<Float>, delta: Float,
                                  layout: CityLayout, landingClear: (SIMD2<Float>) -> Bool) -> CarState {
        let startIsClear = landingClear(original.position)
        let proposed = HelicopterFlight.advance(original, input: input, delta: delta,
                                                layout: layout, landingClear: startIsClear)
        // The pad can become obstructed during the last step of inertial drift.
        // Re-evaluate the descent using the landing envelope at the destination.
        guard startIsClear, proposed.altitude < 3, proposed.altitude < original.altitude,
              proposed.position != original.position,
              !landingClear(proposed.position) else { return proposed }
        return HelicopterFlight.advance(original, input: input, delta: delta,
                                        layout: layout, landingClear: false)
    }

    private func canDrive(_ id: VehicleID, to position: SIMD2<Float>, yaw: Float) -> Bool {
        if id == .cityCar {
            let body = CityCarFootprint(center: position, yaw: yaw)
            return body.isClear(in: layout) && primaryCarOverlappingVehicle(body) == nil
        }
        return layout.isClear(at: position, radius: Self.carRadius) &&
            isClearOfCars(at: position, radius: Self.carRadius, except: id)
    }

    private func primaryCarOverlappingVehicle(_ body: CityCarFootprint) -> SIMD2<Float>? {
        var nearest: SIMD2<Float>?
        var bestDistance: Float = .infinity
        for otherID in VehicleID.allCases where otherID != .cityCar {
            let position = vehicle(otherID).position
            guard body.overlaps(circleAt: position, radius: Self.carRadius) else { continue }
            let offset = position - body.center
            let distance = dot(offset, offset)
            if distance < bestDistance {
                bestDistance = distance
                nearest = position
            }
        }
        return nearest
    }

    /// Damage-only direction into a vehicle already blocking the proposed move.
    private func circularCarImpact(at position: SIMD2<Float>, except id: VehicleID) -> SIMD2<Float>? {
        var closestDistance: Float = .infinity
        var contact: SIMD2<Float>?
        for otherID in VehicleID.allCases where otherID != id {
            let other = vehicle(otherID)
            let offset = other.position - position
            let distance = length(offset)
            guard distance < closestDistance else { continue }
            if otherID == .cityCar {
                let body = CityCarFootprint(center: other.position, yaw: other.yaw)
                guard body.overlaps(circleAt: position, radius: Self.carRadius) else { continue }
                // The rectangle returns its outward normal; the damage model wants inward.
                contact = -body.contactNormal(at: position)
            } else {
                guard distance > 0.00001, distance < 2 * Self.carRadius else { continue }
                contact = offset / distance
            }
            closestDistance = distance
        }
        return contact
    }

    private mutating func updateVehicle(_ id: VehicleID, to state: CarState) {
        fleet[id] = state
    }

    private mutating func walk(_ input: SIMD2<Float>, cameraYaw: Float, deltaTime: Float) {
        guard input != .zero else { return }
        let facing = forward(cameraYaw)
        let right = SIMD2(-facing.y, facing.x)
        let movement = facing * input.y + right * input.x
        player.yaw = heading(movement)

        player.position = slide(from: player.position, by: movement * (5.3 * deltaTime)) { position in
            isClearForPlayer(at: position)
        }
    }

    private func isClearForPlayer(at position: SIMD2<Float>) -> Bool {
        layout.isClear(at: position, radius: Self.playerRadius) &&
            isClearOfCars(at: position, radius: Self.playerRadius) &&
            !enemies.contains { length($0.position - position) < Self.enemyRadius + Self.playerRadius } &&
            !crowd.members.contains { length($0.position - position) < PedestrianCrowd.radius + Self.playerRadius }
    }

    private func isClearOfCars(at position: SIMD2<Float>, radius: Float, except: VehicleID? = nil) -> Bool {
        let spacing = Self.carRadius + radius
        return VehicleID.allCases.allSatisfy { id in
            guard id != except else { return true }
            let other = vehicle(id)
            if id == .cityCar {
                return !CityCarFootprint(center: other.position, yaw: other.yaw).overlaps(circleAt: position, radius: radius)
            }
            return length(other.position - position) >= spacing
        }
    }

    private mutating func shoot(cameraYaw: Float) -> GameEvent {
        if bossMission != nil { return shootBoss(cameraYaw: cameraYaw) }
        fireCooldown = drivenVehicle == .tank ? 1.1 : (upgradedWeapon ? 0.15 : 0.23)
        let origin = player.position
        let aim = forward(cameraYaw)
        var direction = aim
        var bestAlignment: Float = 0.94

        for enemy in enemies {
            let offset = enemy.position - origin
            let distance = length(offset)
            guard distance > 0, distance <= Self.shotRange else { continue }
            let candidate = offset / distance
            let alignment = dot(candidate, aim)
            guard alignment > bestAlignment,
                  shotClearance(from: origin, direction: candidate, maximum: distance) >= distance else { continue }
            bestAlignment = alignment
            direction = candidate
        }

        player.yaw = heading(direction)
        var distance = shotClearance(from: origin, direction: direction, maximum: Self.shotRange)
        var hitIndex: Int?
        for (index, enemy) in enemies.enumerated() {
            if let hit = rayCircleDistance(origin: origin, direction: direction, center: enemy.position, radius: Self.enemyRadius),
               hit < distance {
                distance = hit
                hitIndex = index
            }
        }

        if let hitIndex {
            enemies[hitIndex].health -= (drivenVehicle == .tank || upgradedWeapon) ? 2 : 1
            if enemies[hitIndex].health <= 0 {
                let defeated = enemies.remove(at: hitIndex)
                pickups.append(PickupState(id: 100 + defeated.id, position: defeated.position, amount: 50))
            }
        }
        return .shot(origin: origin, end: origin + direction * distance, hitEnemy: hitIndex != nil)
    }

    private mutating func shootBoss(cameraYaw: Float) -> GameEvent {
        let armedVehicle = drivenVehicle == .tank || drivenVehicle == .helicopter
        fireCooldown = armedVehicle ? 0.9 : selectedBlaster.cooldown
        let origin = player.position
        let range: Float = armedVehicle ? 70 : 42
        let radius: Float = 5
        var direction = forward(cameraYaw)
        guard var mission = bossMission else {
            return .shot(origin: origin, end: origin, hitEnemy: false)
        }
        let offset = mission.position - origin
        let targetDistance = length(offset)
        if targetDistance > 0, targetDistance <= range + radius {
            let candidate = offset / targetDistance
            if dot(candidate, direction) > 0.94 { direction = candidate }
        }
        var distance = shotClearance(from: origin, direction: direction, maximum: range)
        // An airborne helicopter can aim down at the giant boss above ground obstacles.
        if drivenVehicle == .helicopter, let car = activeCar, car.altitude > 20 { distance = range }
        var hit = false
        if let intersection = rayCircleDistance(origin: origin, direction: direction, center: mission.position, radius: radius),
           intersection < distance, mission.outcome == .playing {
            distance = intersection
            hit = mission.damageBoss(armedVehicle ? 8 : selectedBlaster.damage)
            // This branch is reachable only from .playing. Pay exactly once.
            if mission.outcome == .won { money += mission.reward }
            bossMission = mission
        }
        if drivenVehicle == nil { player.yaw = heading(direction) }
        return .shot(origin: origin, end: origin + direction * distance, hitEnemy: hit)
    }

    private func shotClearance(from origin: SIMD2<Float>, direction: SIMD2<Float>, maximum: Float) -> Float {
        var clearance = layout.clearDistance(from: origin, direction: direction, maximum: maximum)
        for id in VehicleID.allCases where id != drivenVehicle {
            let center = vehicle(id).position
            if let carHit = rayCircleDistance(origin: origin, direction: direction, center: center, radius: Self.carRadius) {
                clearance = min(clearance, carHit)
            }
        }
        return clearance
    }

    private mutating func moveEnemies(deltaTime: Float, events: inout [GameEvent]) {
        for index in enemies.indices {
            let position = enemies[index].position
            let offset = player.position - position
            let distance = length(offset)
            guard distance < 17 else { continue }

            let contactDistance: Float = isDriving ? Self.carRadius + 0.9 : 1.05
            if distance <= contactDistance + 0.04 {
                if distance > 0 { enemies[index].yaw = heading(offset) }
                if damageCooldown == 0 {
                    let damage = min(player.health, isDriving ? 9 : 16)
                    player.health -= damage
                    damageCooldown = 0.78
                    events.append(.damaged(amount: damage))
                    if isGameOver { return }
                }
                continue
            }

            let direction = offset / distance
            guard layout.clearDistance(from: position, direction: direction, maximum: distance) >= distance else { continue }
            enemies[index].yaw = heading(direction)
            let enemySpeed: Float = 2.35 + Float(enemies[index].id % 3) * 0.22
            let displacement = direction * min(enemySpeed * deltaTime, distance - contactDistance)
            enemies[index].position = slide(from: position, by: displacement) { nextPosition in
                layout.isClear(at: nextPosition, radius: Self.enemyRadius) &&
                    isClearOfCars(at: nextPosition, radius: Self.enemyRadius) &&
                    !enemies.indices.contains { other in
                        other != index && length(enemies[other].position - nextPosition) < 2 * Self.enemyRadius
                    }
            }
        }
    }

    private mutating func collectPickups(events: inout [GameEvent]) {
        guard (activeCar?.altitude ?? 0) < 3 else { return }
        let radius: Float = isDriving ? 2.25 : 1.3
        let position = player.position
        var collected = 0
        pickups.removeAll { pickup in
            let offset = pickup.position - position
            let distance = length(offset)
            guard distance <= radius,
                  layout.clearDistance(from: position, direction: offset, maximum: distance) >= distance else { return false }
            collected += pickup.amount
            return true
        }
        if collected > 0 {
            money += collected
            events.append(.collected(amount: collected))
        }
    }
}

private func slide(
    from position: SIMD2<Float>, by displacement: SIMD2<Float>, canOccupy: (SIMD2<Float>) -> Bool
) -> SIMD2<Float> {
    let target = position + displacement
    if canOccupy(target) { return target }

    var result = position
    let xStep = position + SIMD2(displacement.x, 0)
    if canOccupy(xStep) { result = xStep }
    let zStep = result + SIMD2(0, displacement.y)
    if canOccupy(zStep) { result = zStep }
    return result
}

private func approach(_ value: Float, target: Float, step: Float) -> Float {
    value + max(-step, min(step, target - value))
}

private func rayCircleDistance(
    origin: SIMD2<Float>, direction: SIMD2<Float>, center: SIMD2<Float>, radius: Float
) -> Float? {
    let offset = center - origin
    let projection = dot(offset, direction)
    let difference = dot(offset, offset) - radius * radius
    if difference <= 0 { return 0 }
    let discriminant = projection * projection - difference
    guard projection > 0, discriminant >= 0 else { return nil }
    return max(0, projection - sqrt(discriminant))
}
