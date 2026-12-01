import Foundation

public struct PedestrianState: Identifiable, Sendable {
    public enum Activity: Sendable, Equatable { case walking, fleeing, waiting, startled }
    public let id: Int
    public internal(set) var position: SIMD2<Float>
    public internal(set) var yaw: Float = 0
    public internal(set) var activity: Activity = .waiting
    public internal(set) var speed: Float = 0
    var routeAxis: Int = 1
    var lane: Float = 0
    var direction: Float = 1
    var alarm: Float = 0
    var startled: Float = 0
}

/// Small deterministic crowd, stepped at 20 Hz independently of the render rate.
struct PedestrianCrowd: Sendable {
    static let radius: Float = 0.31
    static let capacity = 20
    var members: [PedestrianState] = []
    private var accumulated: Float = 0

    init(layout: CityLayout, fleet: [VehicleID: CarState], enabled: Bool) {
        guard enabled else { return }
        for id in 0..<Self.capacity {
            let axis = id < 10 ? 1 : 0
            let road = layout.roadCenters[id % layout.roadCenters.count]
            let side: Float = (id / 5) % 2 == 0 ? 1 : -1
            let lane = road + side * (layout.roadWidth / 2 + 1.3)
            let start = Float(-68 + (id * 23) % 136)
            for offset in [Float(0), 4, -4, 8, -8, 12, -12, 16, -16, 20, -20] {
                var point = SIMD2<Float>.zero
                point[axis] = start + offset
                point[1 - axis] = lane
                guard length(point - SIMD2(0,20)) > 5,
                      clear(point, ignoring: nil, layout: layout, fleet: fleet, player: SIMD2(0,20)) else { continue }
                let direction: Float = id % 2 == 0 ? 1 : -1
                var facing = SIMD2<Float>.zero
                facing[axis] = direction
                members.append(PedestrianState(id: id, position: point, yaw: heading(facing),
                    routeAxis: axis, lane: lane, direction: direction))
                break
            }
        }
    }

    private func clear(_ point: SIMD2<Float>, ignoring id: Int?, layout: CityLayout,
                       fleet: [VehicleID: CarState], player: SIMD2<Float>?) -> Bool {
        guard layout.isClear(at: point, radius: Self.radius) else { return false }
        if let player, length(player - point) < Self.radius + GameState.playerRadius { return false }
        guard members.allSatisfy({ $0.id == id || length($0.position - point) >= 2 * Self.radius }) else { return false }
        return fleet.allSatisfy { key, car in
            guard car.altitude < 3 else { return true }
            if key == .cityCar {
                return !CityCarFootprint(center: car.position, yaw: car.yaw).overlaps(circleAt: point, radius: Self.radius)
            }
            return length(car.position - point) >= GameState.carRadius + Self.radius
        }
    }

    func obstructs(_ position: SIMD2<Float>, yaw: Float, primary: Bool) -> Bool {
        members.contains { person in
            if primary { return CityCarFootprint(center: position, yaw: yaw).overlaps(circleAt: person.position, radius: Self.radius) }
            return length(person.position - position) < GameState.carRadius + Self.radius
        }
    }

    mutating func alertContact(at position: SIMD2<Float>, yaw: Float, primary: Bool) {
        for i in members.indices {
            let point = members[i].position
            let hit = primary ? CityCarFootprint(center: position, yaw: yaw).overlaps(circleAt: point, radius: Self.radius) :
                length(point - position) < GameState.carRadius + Self.radius
            if hit && members[i].startled <= 0 {
                members[i].startled = 0.35
                members[i].alarm = 2.5
                members[i].activity = .startled
                members[i].speed = 0
                // Face away from the stopped vehicle, then retreat.
                if length(point - position) > 0.01 { members[i].yaw = heading(point - position) }
            }
        }
    }

    mutating func update(delta: Float, layout: CityLayout, fleet: [VehicleID: CarState],
                         player: SIMD2<Float>?, boss: SIMD2<Float>?) {
        guard !members.isEmpty, delta.isFinite, delta > 0 else { return }
        accumulated += min(delta, 0.1)
        while accumulated >= 0.05 {
            accumulated -= 0.05
            for index in members.indices {
                var person = members[index]
                person.alarm = max(0, person.alarm - 0.05)
                person.startled = max(0, person.startled - 0.05)
                var away = SIMD2<Float>.zero
                if let boss {
                    let offset = person.position - boss
                    let distance = length(offset)
                    if distance > 0.01 && distance < 22 {
                        away += offset / distance * (1 + (22 - distance) / 10)
                        person.alarm = 2.5
                    }
                }
                for key in VehicleID.allCases {
                    guard let car = fleet[key], car.altitude < 3 else { continue }
                    let projected = car.position + forward(car.yaw) * (car.speed * 0.55)
                    let offset = person.position - projected
                    let distance = length(offset)
                    if distance > 0.01 && distance < (abs(car.speed) > 1 ? 5.5 : 2.8) {
                        away += offset / distance * (1 + max(0, 5 - distance) / 5)
                        person.alarm = max(person.alarm, 1.3)
                    }
                }
                if person.startled > 0 {
                    person.activity = .startled; person.speed = 0
                    members[index] = person
                    continue
                }
                let fleeing = person.alarm > 0
                var desired = SIMD2<Float>.zero
                if fleeing {
                    desired = length(away) > 0.05 ? away / length(away) : forward(person.yaw)
                } else {
                    if abs(person.position[person.routeAxis]) >= layout.halfExtent - 9 {
                        person.direction = person.position[person.routeAxis] > 0 ? -1 : 1
                    }
                    desired[person.routeAxis] = person.direction
                    desired[1 - person.routeAxis] = max(-1, min(1, person.lane - person.position[1 - person.routeAxis]))
                    desired /= max(1, length(desired))
                }
                let speed: Float = fleeing ? 3.25 : 1.0 + Float(person.id % 4) * 0.14
                let side = SIMD2(-desired.y, desired.x)
                let candidates = [desired, (desired + side) * 0.7071, (desired - side) * 0.7071, side, -side]
                var moved = false
                for direction in candidates {
                    let next = person.position + direction * (speed * 0.05)
                    if clear(next, ignoring: person.id, layout: layout, fleet: fleet, player: player) {
                        person.position = next; person.yaw = heading(direction)
                        person.activity = fleeing ? .fleeing : .walking
                        person.speed = speed; moved = true; break
                    }
                }
                if !moved { person.activity = .waiting; person.speed = 0 }
                members[index] = person
            }
        }
    }
}
