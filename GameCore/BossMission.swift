import Foundation

/// Rendering-independent state for the Godzilla mission. All distances are world metres.
public struct BossMission: Sendable {
    public enum Outcome: Equatable, Sendable { case playing, won, lostCity, lostTime }
    public enum Attack: Int, CaseIterable, Sendable { case tail, fire, shove }
    public enum Phase: Int, Sendable {
        case initial, aggressive, desperate

        public var buildingInterval: Float {
            switch self {
            case .initial: 1.5
            case .aggressive: 1.35
            case .desperate: 1.15
            }
        }
        var pursuitSpeed: Float {
            switch self {
            case .initial: 6
            case .aggressive: 6.5
            case .desperate: 7
            }
        }
        var pursuitCooldown: Float {
            switch self {
            case .initial: 12
            case .aggressive: 10
            case .desperate: 8
            }
        }
    }
    public struct Building: Sendable {
        public let position: SIMD2<Float>
        public let maximumHealth: Int
        public private(set) var health: Int
        public init(position: SIMD2<Float>, health: Int = 100) {
            self.position = position
            self.maximumHealth = max(1, health)
            self.health = max(1, health)
        }
        fileprivate mutating func damage(_ amount: Int) { health = max(0, health - max(0, amount)) }
    }
    public struct Impact: Equatable, Sendable {
        public let buildingIndex: Int
        public let attack: Attack
        public let destroyed: Bool
    }
    public let maximumHealth: Int
    public private(set) var health: Int
    public private(set) var remainingTime: Float
    public private(set) var buildings: [Building]
    public private(set) var position: SIMD2<Float>
    public private(set) var yaw: Float = 0
    public private(set) var outcome: Outcome = .playing
    public private(set) var targetIndex: Int?
    public private(set) var lastAttack: Attack?
    public private(set) var attackSerial = 0
    // Short pursuit windows keep the city objective progressing even when players bait the boss.
    public private(set) var isPursuing = false
    public private(set) var isMoving = false
    public private(set) var warningPosition: SIMD2<Float>?
    public private(set) var playerAttackPosition: SIMD2<Float>?
    public private(set) var playerAttackSerial = 0
    public private(set) var playerAttackHit = false
    private var pursuitRemaining: Float = 0
    private var pursuitCooldown: Float = 0
    private var windupRemaining: Float = 0
    public let loseAtTimeout: Bool
    private var attackClock: Float = 0
    private var attackIndex = 0
    /// Read-only cue for rendering an imminent building attack. Does not change cadence.
    public var impendingAttack: Attack? {
        guard outcome == .playing, !isPursuing, !isMoving, targetIndex != nil else { return nil }
        let interval = phase.buildingInterval
        guard attackClock >= interval - 0.48 else { return nil }
        return Attack.allCases[attackIndex % Attack.allCases.count]
    }
    public var standingCount: Int { buildings.filter { $0.health > 0 }.count }
    public var cityPercent: Int { buildings.isEmpty ? 0 : standingCount * 100 / buildings.count }
    public var healthPercent: Int { health * 100 / maximumHealth }
    public var phase: Phase {
        if healthPercent <= 30 { return .desperate }
        if healthPercent <= 65 { return .aggressive }
        return .initial
    }
    public var baseReward: Int { outcome == .won ? 500 : 0 }
    public var savedBuildingBonus: Int { outcome == .won ? standingCount * 25 : 0 }
    public var reward: Int { baseReward + savedBuildingBonus }
    public init(buildings: [Building], position: SIMD2<Float> = SIMD2(0, -42), duration: Float = 600, health: Int = 100, loseAtTimeout: Bool = true) {
        self.buildings = buildings
        self.position = position
        self.remainingTime = duration.isFinite ? max(0, duration) : 600
        self.maximumHealth = max(1, health)
        self.health = max(1, health)
        self.loseAtTimeout = loseAtTimeout
        evaluate()
    }
    @discardableResult public mutating func damageBoss(_ amount: Int) -> Bool {
        guard outcome == .playing, amount > 0 else { return false }
        health = max(0, health - amount)
        evaluate()
        return true
    }
    @discardableResult public mutating func damageBuilding(_ index: Int, attack: Attack) -> Impact? {
        guard outcome == .playing, buildings.indices.contains(index), buildings[index].health > 0 else { return nil }
        // Ten standard strikes per 100-HP building. All three attacks share the same baseline.
        buildings[index].damage(10)
        lastAttack = attack
        attackSerial += 1
        let impact = Impact(buildingIndex: index, attack: attack, destroyed: buildings[index].health == 0)
        if impact.destroyed { targetIndex = nil; attackClock = 0 }
        evaluate()
        return impact
    }
    public mutating func advance(deltaTime: Float, playerPosition: SIMD2<Float>? = nil,
                                 playerVisible: Bool = true) -> [Impact] {
        guard outcome == .playing, deltaTime.isFinite, deltaTime > 0 else { return [] }
        // Fixed bounded substeps make target and attack order stable across frame rates.
        var time = min(deltaTime, 600)
        var impacts: [Impact] = []
        while time > 0, outcome == .playing {
            let step = min(time, 0.1)
            time -= step
            remainingTime = max(0, remainingTime - step)
            evaluate()
            guard outcome == .playing else { break }
            isMoving = false
            if advancePursuit(step: step, playerPosition: playerPosition, visible: playerVisible) { continue }
            if targetIndex == nil {
                targetIndex = buildings.indices.filter { buildings[$0].health > 0 }.min {
                    squared(buildings[$0].position - position) < squared(buildings[$1].position - position)
                }
            }
            guard let target = targetIndex else { break }
            let offset = buildings[target].position - position
            let distance = sqrt(squared(offset))
            if distance > 0.001 { yaw = atan2(offset.x, -offset.y) }
            let reach: Float = 13
            if distance > reach {
                isMoving = true
                position += offset / distance * min(5 * step, distance - reach)
                attackClock = 0
            } else {
                attackClock += step
                let interval = phase.buildingInterval
                if attackClock >= interval {
                    attackClock -= interval
                    let attack = Attack.allCases[attackIndex % Attack.allCases.count]
                    attackIndex += 1
                    if let impact = damageBuilding(target, attack: attack) { impacts.append(impact) }
                }
            }
        }
        return impacts
    }
    private mutating func finishPursuit() {
        isPursuing = false
        warningPosition = nil
        pursuitRemaining = 0
        windupRemaining = 0
        pursuitCooldown = phase.pursuitCooldown
        targetIndex = nil
        attackClock = 0
    }

    private mutating func advancePursuit(step: Float, playerPosition: SIMD2<Float>?, visible: Bool) -> Bool {
        pursuitCooldown = max(0, pursuitCooldown - step)
        guard let player = playerPosition, player.x.isFinite, player.y.isFinite else {
            if isPursuing { finishPursuit() }
            return false
        }
        let offset = player - position
        let distance = sqrt(squared(offset))
        if !isPursuing {
            guard pursuitCooldown == 0, distance <= 24, visible else { return false }
            isPursuing = true
            pursuitRemaining = 5
            attackClock = 0
        }
        pursuitRemaining -= step
        if let warning = warningPosition {
            windupRemaining -= step
            if windupRemaining <= 0 {
                playerAttackPosition = warning
                playerAttackHit = visible && squared(player - warning) <= 9
                playerAttackSerial += 1
                finishPursuit()
            }
            return true
        }
        guard pursuitRemaining > 0, distance <= 34, visible else {
            finishPursuit()
            return false
        }
        if distance > 0.001 { yaw = atan2(offset.x, -offset.y) }
        if distance > 6 {
            isMoving = true
            position += offset / distance * min(phase.pursuitSpeed * step, distance - 6)
        } else {
            // Lock the warning area, giving players time to move out of danger.
            warningPosition = player
            windupRemaining = 0.9
        }
        return true
    }

    private mutating func evaluate() {
        if standingCount == 0 { outcome = .lostCity }
        else if health == 0 { outcome = .won }
        else if loseAtTimeout && remainingTime <= 0 { outcome = .lostTime }
    }
    private func squared(_ value: SIMD2<Float>) -> Float { value.x * value.x + value.y * value.y }
}
