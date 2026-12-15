import Foundation

public struct PedestrianState: Identifiable, Sendable {
    public enum Activity: Sendable, Equatable { case walking, fleeing, waiting, startled }
    public let id: Int
    public internal(set) var position: SIMD2<Float>
    public internal(set) var yaw: Float = 0
    public internal(set) var activity: Activity = .waiting
    public internal(set) var speed: Float = 0
    /// Blend from a normal arm swing to shielding the head from debris.
    public internal(set) var shielding: Float = 0
    var routeAxis: Int = 1
    var lane: Float = 0
    var direction: Float = 1
    var alarm: Float = 0
    var contact = PedestrianContact()
    public func contactPose(fraction: Float = 0) -> PedestrianContactPose {
        contact.pose(fraction: fraction)
    }
    var escapeDirection: SIMD2<Float> = .zero
    var avoidanceSide: Float = 0
}

/// Small deterministic crowd, stepped at 20 Hz independently of the render rate.
struct PedestrianCrowd: Sendable {
    static let radius: Float = 0.31
    static let capacity = 20
    var members: [PedestrianState] = []
    private static let tickSeconds = 1.0 / 20.0
    // Frame intervals arrive as Float. Allow only their rounding noise at a tick boundary.
    private static let tickTolerance = 8 * Double(PedestrianContact.step.ulp)
    private var accumulated: Double = 0
    var tickFraction: Float { Float(accumulated / Self.tickSeconds) }
    private var canStep: Bool { accumulated >= Self.tickSeconds - Self.tickTolerance }

    init(layout: CityLayout, fleet: [VehicleID: CarState], enabled: Bool) {
        guard enabled else { return }
        let primaryBody = Self.primaryFootprint(in: fleet)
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
                      clear(point, ignoring: nil, layout: layout, fleet: fleet,
                            primaryBody: primaryBody, player: SIMD2(0,20)) else { continue }
                let direction: Float = id % 2 == 0 ? 1 : -1
                var facing = SIMD2<Float>.zero
                facing[axis] = direction
                members.append(PedestrianState(id: id, position: point, yaw: heading(facing),
                    routeAxis: axis, lane: lane, direction: direction))
                break
            }
        }
    }

    private static func primaryFootprint(in fleet: [VehicleID: CarState]) -> CityCarFootprint? {
        guard let car = fleet[.cityCar], car.altitude < 3 else { return nil }
        return CityCarFootprint(center: car.position, yaw: car.yaw)
    }

    private func clear(_ point: SIMD2<Float>, ignoring id: Int?, layout: CityLayout,
                       fleet: [VehicleID: CarState], primaryBody: CityCarFootprint?, player: SIMD2<Float>?) -> Bool {
        guard layout.isClear(at: point, radius: Self.radius) else { return false }
        if let player, length(player - point) < Self.radius + GameState.playerRadius { return false }
        guard members.allSatisfy({ $0.id == id || length($0.position - point) >= 2 * Self.radius }) else { return false }
        return fleet.allSatisfy { key, car in
            guard car.altitude < 3 else { return true }
            if key == .cityCar {
                return primaryBody?.overlaps(circleAt: point, radius: Self.radius) != true
            }
            return length(car.position - point) >= GameState.carRadius + Self.radius
        }
    }

    func obstructs(_ position: SIMD2<Float>, yaw: Float, primary: Bool) -> Bool {
        guard !members.isEmpty else { return false }
        if primary {
            let body = CityCarFootprint(center: position, yaw: yaw)
            return members.contains { body.overlaps(circleAt: $0.position, radius: Self.radius) }
        }
        let clearance = GameState.carRadius + Self.radius
        return members.contains { length($0.position - position) < clearance }
    }

    /// One moving vehicle projected from the fixed fleet snapshot for this update.
    struct TrafficProjection {
        let position: SIMD2<Float>
        let velocity: SIMD2<Float>
        let speedSquared: Float
        let range: Float

        init?(car: CarState) {
            let speed = abs(car.speed)
            guard car.altitude < 3, speed > 1 else { return nil }
            position = car.position
            velocity = forward(car.yaw) * car.speed
            speedSquared = dot(velocity, velocity)
            range = 4 + speed*0.8
        }

        func threat(to person: SIMD2<Float>) -> SIMD2<Float>? {
            let relative = person - position
            let approach = dot(relative, velocity) / max(0.001, speedSquared)
            guard approach > 0 else { return nil }
            let future = position + velocity * min(0.8, approach)
            let separation = person - future
            let distance = length(separation)
            let clearance: Float = 2.8
            guard distance < clearance, length(relative) < range else { return nil }
            if distance > 0.01 { return separation / distance * (1 + (clearance-distance)/clearance) }
            // Exact path intersection: choose a stable lateral direction.
            let side = SIMD2<Float>(-velocity.y, velocity.x)
            return side / max(0.001, length(side))
        }
    }

    static func trafficThreat(person: SIMD2<Float>, car: CarState) -> SIMD2<Float>? {
        TrafficProjection(car: car)?.threat(to: person)
    }

    mutating func alertContact(at position: SIMD2<Float>, yaw: Float, primary: Bool,
                               speed: Float = 0, course: Float? = nil) {
        let body = primary ? CityCarFootprint(center: position, yaw: yaw) : nil
        let velocity = forward(course ?? yaw) * speed
        for i in members.indices {
            let point = members[i].position
            let normal: SIMD2<Float>
            if let body {
                guard body.overlaps(circleAt: point, radius: Self.radius) else { continue }
                normal = body.contactNormal(at: point)
            } else {
                let offset = point - position, distance = length(offset)
                guard distance < GameState.carRadius + Self.radius else { continue }
                normal = distance > 0.001 ? offset / distance : forward(yaw)
            }
            guard members[i].contact.begin(closingSpeed: dot(velocity, normal)) else { continue }
            members[i].alarm = 2.5
            members[i].activity = .startled
            members[i].speed = 0
            members[i].escapeDirection = normal
            members[i].yaw = heading(normal)
        }
    }

    mutating func update(delta: Float, layout: CityLayout, fleet: [VehicleID: CarState],
                         player: SIMD2<Float>?, boss: SIMD2<Float>?,
                         danger: BossBuildingFootprint? = nil, collapse: BossBuildingFootprint? = nil) {
        guard !members.isEmpty, delta.isFinite, delta > 0 else { return }
        accumulated += min(Double(delta), 0.1)
        let step = PedestrianContact.step
        guard canStep else { return }
        // The fleet snapshot stays fixed across all movement candidates in this update.
        let primaryBody = Self.primaryFootprint(in: fleet)
        let traffic: [TrafficProjection] = VehicleID.allCases.compactMap { key in
            fleet[key].flatMap(TrafficProjection.init(car:))
        }
        while canStep {
            accumulated = max(0, accumulated - Self.tickSeconds)
            // Snapshot only actual contact reactions; indirect alarms do not
            // propagate recursively and cannot keep the whole crowd in panic.
            let startledNeighbors = members.filter { $0.contact.alertsNeighbors }
            for index in members.indices {
                var person = members[index]
                person.alarm = max(0, person.alarm - step)
                person.contact.advance()
                var away = SIMD2<Float>.zero
                if let boss {
                    let offset = person.position - boss
                    let distance = length(offset)
                    if distance > 0.01 && distance < 22 {
                        away += offset / distance * (1 + (22 - distance) / 10)
                        person.alarm = 2.5
                    }
                }
                for projection in traffic {
                    guard let threat = projection.threat(to: person.position) else { continue }
                    away += threat
                    person.alarm = max(person.alarm, 1.3)
                }
                for neighbor in startledNeighbors where neighbor.id != person.id {
                    let offset = person.position - neighbor.position
                    let distance = length(offset)
                    if distance > 0.01 && distance < 4 {
                        away += offset / distance * 0.6
                        person.alarm = max(person.alarm, 0.9)
                    }
                }
                // A wider exit radius prevents the boss pushing walkers back
                // and forth across the alarm boundary on consecutive ticks.
                let alarmRadius: Float = person.shielding > 0 ? 8 : 6
                let outward = collapse?.evacuationNormal(at: person.position, radius: alarmRadius)
                    ?? danger?.evacuationNormal(at: person.position, radius: alarmRadius)
                if let outward {
                    person.shielding = min(1, person.shielding + 0.25)
                    person.alarm = max(person.alarm, 1.5)
                    // Between the boss and a wall, escape along the wall instead
                    // of letting the two opposing directions cancel each other.
                    if dot(away, outward) < 0 {
                        let tangent = SIMD2(-outward.y, outward.x)
                        let along = dot(away, tangent)
                        let fallback: Float = person.id.isMultiple(of: 2) ? 1 : -1
                        let side: Float = abs(along) > 0.1 ? (along > 0 ? 1 : -1) : fallback
                        away = tangent * side + outward * 0.35
                    } else {
                        away += outward
                    }
                } else {
                    person.shielding = max(0, person.shielding - 0.1)
                }
                if length(away) > 0.05 { person.escapeDirection = away / length(away) }
                if person.contact.active {
                    person.activity = .startled; person.speed = 0
                    members[index] = person
                    continue
                }
                let fleeing = person.alarm > 0
                var desired = SIMD2<Float>.zero
                if fleeing {
                    desired = length(person.escapeDirection) > 0.05 ? person.escapeDirection : forward(person.yaw)
                } else {
                    if abs(person.position[person.routeAxis]) >= layout.halfExtent - 9 {
                        person.direction = person.position[person.routeAxis] > 0 ? -1 : 1
                    }
                    desired[person.routeAxis] = person.direction
                    desired[1 - person.routeAxis] = max(-1, min(1, person.lane - person.position[1 - person.routeAxis]))
                    desired /= max(1, length(desired))
                }
                let targetSpeed: Float = fleeing ? 3.25 : 1.0 + Float(person.id % 4) * 0.14
                // Accelerate progressively; stop immediately if no clear step.
                let speed = min(targetSpeed, person.speed + (fleeing ? 0.55 : 0.20))
                let side = SIMD2(-desired.y, desired.x)
                let preference: Float = person.avoidanceSide == 0 ? (person.id%2 == 0 ? 1 : -1) : person.avoidanceSide
                let preferred = side * preference
                let candidates: [SIMD2<Float>] = [desired, (desired + preferred) * 0.7071,
                    (desired - preferred) * 0.7071, preferred, -preferred]
                var moved = false
                for (choice,direction) in candidates.enumerated() {
                    if let outward, dot(direction, outward) < -0.0001 { continue }
                    let next = person.position + direction * (speed * step)
                    if clear(next, ignoring: person.id, layout: layout, fleet: fleet,
                             primaryBody: primaryBody, player: player) {
                        person.position = next; person.yaw = heading(direction)
                        person.avoidanceSide = choice == 0 ? 0 : (choice == 1 || choice == 3 ? preference : -preference)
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

private extension BossBuildingFootprint {
    /// Measure from the nearest facade, including corners and projecting canopies.
    func evacuationNormal(at point: SIMD2<Float>, radius: Float) -> SIMD2<Float>? {
        let offset = point - closest(to: point)
        let distance = length(offset)
        guard distance < radius else { return nil }
        if distance > 0.0001 { return offset / distance }

        // Walkers can already be under the trim outside the solid collision box.
        let low = point - lower, high = upper - point
        if min(low.x, high.x) < min(low.y, high.y) {
            return low.x < high.x ? [-1, 0] : [1, 0]
        }
        return low.y < high.y ? [0, -1] : [0, 1]
    }
}
