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
        let footprint: BossBuildingFootprint?
        fileprivate var blocksUntil: Float = 0
        public let maximumHealth: Int
        public private(set) var health: Int
        public fileprivate(set) var lastStrike: Attack?
        public init(position: SIMD2<Float>, health: Int = 100) {
            self.footprint = nil
            self.position = position
            self.maximumHealth = max(1, health)
            self.health = max(1, health)
        }
        public init(lot: BuildingLot, health: Int = 100) {
            footprint = BossBuildingFootprint(lot: lot)
            position = lot.position
            maximumHealth = max(1, health)
            self.health = maximumHealth
        }
        func aimPoint(from point: SIMD2<Float>) -> SIMD2<Float> {
            footprint?.closest(to: point) ?? position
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
    private var remainingSeconds: Double
    public var remainingTime: Float { Float(remainingSeconds) }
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
    private var elapsed: Float = 0
    private var attackClock: Double = 0
    private var attackIndex = 0
    private var lastBuildingHit: (index: Int, time: Float)?
    private var lastCollapseIndex: Int?

    /// Keep the original bounds while the falling building is absent from CityLayout.
    /// The next windup or strike may start before all three sections have fallen.
    var collapsingFootprint: BossBuildingFootprint? {
        guard let index = lastCollapseIndex, elapsed < buildings[index].blocksUntil else { return nil }
        return buildings[index].footprint
    }

    var pedestrianDanger: BossBuildingFootprint? {
        if let hit = lastBuildingHit, elapsed - hit.time < 0.35 {
            return buildings[hit.index].footprint
        }
        guard let cue = buildingWindup else { return nil }
        return buildings[cue.target].footprint
    }

    public struct StrikeCue: Sendable {
        public let target: Int
        public let attack: Attack
        public let progress: Float
    }

    /// Reads the existing attack clock. Health and damage advance only in the mission.
    public var buildingWindup: StrikeCue? {
        guard outcome == .playing, !isPursuing, !isMoving, let target = targetIndex else { return nil }
        let remaining = Float(Double(phase.buildingInterval) - attackClock)
        guard remaining <= 0.48 else { return nil }
        return StrikeCue(target: target, attack: Attack.allCases[attackIndex % Attack.allCases.count],
                         progress: min(1, max(0, 1 - remaining / 0.48)))
    }

    public var impendingAttack: Attack? { buildingWindup?.attack }
    // Buildings lose health only in damageBuilding; track their count without scanning each frame.
    public private(set) var standingCount: Int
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
        self.standingCount = buildings.reduce(into: 0) { if $1.health > 0 { $0 += 1 } }
        self.position = BossBuildingFootprint.clearSpawn(position, among: buildings.compactMap(\.footprint))
        self.remainingSeconds = duration.isFinite ? Double(max(0, duration)) : 600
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
        buildings[index].lastStrike = attack
        lastAttack = attack
        attackSerial += 1
        let impact = Impact(buildingIndex: index, attack: attack, destroyed: buildings[index].health == 0)
        if impact.destroyed {
            standingCount -= 1
            lastCollapseIndex = index
            lastBuildingHit = nil
            buildings[index].blocksUntil = elapsed + DestructionVisualPolicy.collapseDuration
            targetIndex = nil
            attackClock = 0
        } else {
            lastBuildingHit = (index, elapsed)
        }
        evaluate()
        return impact
    }
    public mutating func advance(deltaTime: Float, playerPosition: SIMD2<Float>? = nil,
                                 playerVisible: Bool = true) -> [Impact] {
        guard outcome == .playing, deltaTime.isFinite, deltaTime > 0 else { return [] }
        // Fixed bounded substeps make target and attack order stable across frame rates.
        // Count down both intervals in Double so rounding cannot move a strike past a timeout.
        var time = Double(min(deltaTime, 600))
        let maximumStep: Float = 0.1
        var impacts: [Impact] = []
        while time > 0, outcome == .playing {
            let interval = min(time, Double(maximumStep))
            time -= interval
            let step = Float(interval)
            elapsed += step
            remainingSeconds = max(0, remainingSeconds - interval)
            evaluate()
            guard outcome == .playing else { break }
            isMoving = false
            if advancePursuit(step: step, playerPosition: playerPosition, visible: playerVisible) { continue }
            if targetIndex == nil {
                targetIndex = buildings.indices.filter { buildings[$0].health > 0 }.min {
                    squared(buildings[$0].aimPoint(from: position) - position)
                        < squared(buildings[$1].aimPoint(from: position) - position)
                }
            }
            guard let target = targetIndex else { break }
            let offset = buildings[target].aimPoint(from: position) - position
            let distance = sqrt(squared(offset))
            if distance > 0.001 { yaw = atan2(offset.x, -offset.y) }
            let reach: Float = buildings[target].footprint == nil ? 13 : BossBuildingFootprint.clearance + 0.05
            if distance > reach + 0.001 {
                _ = move(by: offset / distance * min(5 * step, distance - reach))
                attackClock = 0
            } else {
                attackClock += interval
                let strikeInterval = Double(phase.buildingInterval)
                if attackClock >= strikeInterval {
                    attackClock -= strikeInterval
                    let attack = Attack.allCases[attackIndex % Attack.allCases.count]
                    attackIndex += 1
                    if let impact = damageBuilding(target, attack: attack) { impacts.append(impact) }
                }
            }
        }
        return impacts
    }
    private mutating func move(by delta: SIMD2<Float>) -> Bool {
        let next = position + delta
        for wall in buildings where wall.health > 0 || elapsed < wall.blocksUntil {
            if wall.footprint?.blocks(from: position, to: next) == true { return false }
        }
        position = next
        isMoving = true
        return true
    }

    private mutating func finishPursuit() {
        isPursuing = false
        warningPosition = nil
        pursuitRemaining = 0
        windupRemaining = 0
        pursuitCooldown = outcome == .playing ? phase.pursuitCooldown : 0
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
            if !move(by: offset / distance * min(phase.pursuitSpeed * step, distance - 6)) {
                // A visible player can fit through gaps narrower than the dinosaur.
                finishPursuit()
                return false
            }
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
        else if loseAtTimeout && remainingSeconds <= 0 { outcome = .lostTime }
        if outcome != .playing {
            isMoving = false
            finishPursuit()
        }
    }
    private func squared(_ value: SIMD2<Float>) -> Float { value.x * value.x + value.y * value.y }
}
