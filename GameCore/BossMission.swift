import Foundation

/// Rendering-independent state for the Godzilla mission. All distances are world metres.
public struct BossMission: Sendable {
    public enum Outcome: Equatable, Sendable { case playing, won, lostCity, lostTime }
    public enum Attack: Int, CaseIterable, Sendable { case tail, fire, shove }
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
    public let loseAtTimeout: Bool
    private var attackClock: Float = 0
    private var attackIndex = 0
    public var standingCount: Int { buildings.filter { $0.health > 0 }.count }
    public var cityPercent: Int { buildings.isEmpty ? 0 : standingCount * 100 / buildings.count }
    public var healthPercent: Int { health * 100 / maximumHealth }
    public var reward: Int { outcome == .won ? 500 + standingCount * 25 : 0 }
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
    public mutating func advance(deltaTime: Float) -> [Impact] {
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
                position += offset / distance * min(5 * step, distance - reach)
                attackClock = 0
            } else {
                attackClock += step
                let interval: Float = healthPercent <= 30 ? 1.15 : 1.5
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
    private mutating func evaluate() {
        if standingCount == 0 { outcome = .lostCity }
        else if health == 0 { outcome = .won }
        else if loseAtTimeout && remainingTime <= 0 { outcome = .lostTime }
    }
    private func squared(_ value: SIMD2<Float>) -> Float { value.x * value.x + value.y * value.y }
}
