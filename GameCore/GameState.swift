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

public struct GameState: Sendable {
    private static let playerRadius: Float = 0.42
    private static let carRadius: Float = 1.85
    private static let enemyRadius: Float = 0.54
    private static let shotRange: Float = 28

    public let layout: CityLayout
    public internal(set) var player = PlayerState(position: SIMD2(0, 20))
    public internal(set) var car = CarState(position: SIMD2(2.5, 15))
    public internal(set) var isDriving = false
    public internal(set) var money = 0
    public internal(set) var enemies: [EnemyState]
    public internal(set) var pickups: [PickupState]
    public let totalEnemies: Int

    private var fireCooldown: Float = 0
    private var damageCooldown: Float = 0

    public var enemiesDefeated: Int { totalEnemies - enemies.count }
    public var isGameOver: Bool { player.health == 0 }
    public var isVictory: Bool { !isGameOver && enemies.isEmpty && pickups.isEmpty }

    public var canEnterCar: Bool {
        !isDriving && !isGameOver && !isVictory && length(car.position - player.position) <= 3.5
    }

    public var canExitCar: Bool {
        isDriving && !isGameOver && !isVictory && exitPosition() != nil
    }

    public init() {
        layout = .downtown
        let enemyPositions: [SIMD2<Float>] = [
            SIMD2(0, -7), SIMD2(-28, -1), SIMD2(26, 1),
            SIMD2(-2, 40), SIMD2(41, 19), SIMD2(-37, -42),
        ]
        enemies = enemyPositions.enumerated().map { EnemyState(id: $0.offset, position: $0.element) }
        totalEnemies = enemies.count

        let cashPositions: [SIMD2<Float>] = [
            SIMD2(0, 16), SIMD2(12, 0), SIMD2(32, 0), SIMD2(-20, 0),
            SIMD2(42, 32), SIMD2(-42, 18), SIMD2(-15, -42), SIMD2(0, -33),
        ]
        pickups = cashPositions.enumerated().map { PickupState(id: $0.offset, position: $0.element, amount: 25) }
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
            fireCooldown = max(0, fireCooldown - step)
            damageCooldown = max(0, damageCooldown - step)

            if isDriving {
                drive(input, deltaTime: step)
            } else {
                walk(input, cameraYaw: lookYaw, deltaTime: step)
                if fire && fireCooldown == 0 {
                    events.append(shoot(cameraYaw: lookYaw))
                } else if fire {
                    player.yaw = lookYaw
                }
            }

            moveEnemies(deltaTime: step, events: &events)
            collectPickups(events: &events)
            if isGameOver || isVictory { break }
        }
        return events
    }

    private mutating func toggleDriving() {
        if isDriving {
            guard let position = exitPosition() else { return }
            player.position = position
            player.yaw = car.yaw
            car.speed = 0
            isDriving = false
        } else if canEnterCar {
            isDriving = true
            player.position = car.position
            player.yaw = car.yaw
        }
    }

    private func exitPosition() -> SIMD2<Float>? {
        guard abs(car.speed) < 1.8 else { return nil }

        let facing = forward(car.yaw)
        let right = SIMD2(-facing.y, facing.x)
        let offset = Self.carRadius + Self.playerRadius + 0.3
        for direction in [right, -right, facing, -facing] {
            let position = car.position + direction * offset
            if isClearForPlayer(at: position) { return position }
        }
        return nil
    }

    private mutating func drive(_ input: SIMD2<Float>, deltaTime: Float) {
        let targetSpeed = input.y >= 0 ? input.y * 17 : input.y * 6
        let slowing = targetSpeed == 0 || car.speed * targetSpeed < 0
        let acceleration: Float = slowing ? 16 : 11
        let speedChange = min(acceleration * deltaTime, abs(targetSpeed - car.speed))
        car.speed += targetSpeed > car.speed ? speedChange : -speedChange

        let steeringEffect = min(abs(car.speed) / 5, 1)
        let direction: Float = car.speed >= 0 ? 1 : -1
        car.yaw = (car.yaw + input.x * steeringEffect * direction * 1.65 * deltaTime)
            .remainder(dividingBy: 2 * .pi)

        let displacement = forward(car.yaw) * (car.speed * deltaTime)
        if layout.isClear(at: car.position + displacement, radius: Self.carRadius) {
            car.position += displacement
        } else {
            car.speed = 0
        }
        player.position = car.position
        player.yaw = car.yaw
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
            length(car.position - position) >= Self.carRadius + Self.playerRadius &&
            !enemies.contains { length($0.position - position) < Self.enemyRadius + Self.playerRadius }
    }

    private mutating func shoot(cameraYaw: Float) -> GameEvent {
        fireCooldown = 0.23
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
            enemies[hitIndex].health -= 1
            if enemies[hitIndex].health == 0 {
                let defeated = enemies.remove(at: hitIndex)
                pickups.append(PickupState(id: 100 + defeated.id, position: defeated.position, amount: 50))
            }
        }
        return .shot(origin: origin, end: origin + direction * distance, hitEnemy: hitIndex != nil)
    }

    private func shotClearance(from origin: SIMD2<Float>, direction: SIMD2<Float>, maximum: Float) -> Float {
        let clearance = layout.clearDistance(from: origin, direction: direction, maximum: maximum)
        guard let carHit = rayCircleDistance(origin: origin, direction: direction, center: car.position, radius: Self.carRadius) else {
            return clearance
        }
        return min(clearance, carHit)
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
                    length(car.position - nextPosition) >= Self.carRadius + Self.enemyRadius &&
                    !enemies.indices.contains { other in
                        other != index && length(enemies[other].position - nextPosition) < 2 * Self.enemyRadius
                    }
            }
        }
    }

    private mutating func collectPickups(events: inout [GameEvent]) {
        let radius: Float = isDriving ? 2.25 : 1.3
        let position = player.position
        var collected = 0
        pickups.removeAll { pickup in
            guard length(pickup.position - position) <= radius else { return false }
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
