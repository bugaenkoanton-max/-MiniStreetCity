import Foundation

public enum CompanionID: String, CaseIterable, Sendable {
    case tolik = "Толик"
    case roma = "Рома"
}

public enum VehicleSeat: String, CaseIterable, Sendable {
    case driver = "seat_driver"
    case frontPassenger = "seat_front_passenger"
    case rearPassenger = "seat_rear_passenger"

    static let cityCarOccupants: [Self: VehicleOccupant] = [
        .driver: .danya,
        .frontPassenger: .companion(.tolik),
        .rearPassenger: .companion(.roma),
    ]
}

public enum VehicleOccupant: Hashable, Sendable {
    case danya
    case companion(CompanionID)
}

public struct CompanionState: Identifiable, Sendable {
    public let id: CompanionID
    public internal(set) var position: SIMD2<Float>
    public internal(set) var yaw: Float = 0
    public internal(set) var movementSpeed: Float = 0
    public internal(set) var seat: VehicleSeat?
    public var isMoving: Bool { movementSpeed > 0 }
}

struct CompanionGroup: Sendable {
    private struct Guidance: Sendable {
        var waypoint: SIMD2<Float>?
        var rerouteDelay: Float = 0
    }

    var members = [
        CompanionState(id: .tolik, position: SIMD2(-1.5, 22.9)),
        CompanionState(id: .roma, position: SIMD2(1.5, 22.9)),
    ]
    private var guidance = [Guidance(), Guidance()]
    private var previousRide: (id: VehicleID, car: CarState)?
    private var headingToFollow = SIMD2<Float>(0, -1)

    mutating func update(
        leaderFrom previous: SIMD2<Float>, to leader: SIMD2<Float>, ride: (VehicleID, CarState)?,
        cars: [SIMD2<Float>], enemies: [SIMD2<Float>], pedestrians: [PedestrianState], deltaTime: Float
    ) {
        if let (id, car) = ride {
            for index in members.indices {
                members[index].position = car.position
                members[index].yaw = car.yaw
                members[index].movementSpeed = 0
                if previousRide?.id != id {
                    let occupant = VehicleOccupant.companion(members[index].id)
                    members[index].seat = id == .cityCar
                        ? VehicleSeat.cityCarOccupants.first { $0.value == occupant }?.key
                        : nil
                }
            }
            if previousRide == nil { guidance = [Guidance(), Guidance()] }
            previousRide = (id, car)
            return
        }
        if let ride = previousRide {
            previousRide = nil
            disembark(from: ride, cars: cars, people: enemies + [leader], pedestrians: pedestrians)
            return
        }
        let leaderTravel = leader - previous
        let leaderDistance = length(leaderTravel)
        // Keep the 60 Hz jitter threshold (0.003 m per tick) at any update rate.
        if leaderDistance > 0.18 * deltaTime { headingToFollow = leaderTravel / leaderDistance }

        for index in members.indices {
            let position = members[index].position
            let side: Float = index == 0 ? -1 : 1
            let target = formationTarget(leader: leader, side: side, blockedBy: cars)
            let waypoint = pathWaypoint(from: position, to: target, index: index, cars: cars, deltaTime: deltaTime)
            let teammate = members[1 - index].position
            let speed = min(12, 4.8 + length(target - position) * 2.4)
            let next = step(from: position, toward: waypoint, budget: speed * deltaTime,
                            blockedBy: cars, people: enemies + [leader, teammate], pedestrians: pedestrians)
            let movement = next - position
            let distance = length(movement)
            members[index].position = next
            members[index].movementSpeed = distance > 0.005 ? distance / deltaTime : 0
            if members[index].isMoving {
                let yaw = members[index].yaw
                let turn = (heading(movement) - yaw).remainder(dividingBy: 2 * .pi)
                members[index].yaw = (yaw + turn * min(1, deltaTime * 15)).remainder(dividingBy: 2 * .pi)
            }
        }
    }

    private mutating func disembark(
        from ride: (id: VehicleID, car: CarState), cars: [SIMD2<Float>], people: [SIMD2<Float>],
        pedestrians: [PedestrianState]
    ) {
        let car = ride.car
        let footprint = ride.id == .cityCar ? CityCarFootprint(center: car.position, yaw: car.yaw) : nil
        headingToFollow = forward(car.yaw)
        var occupied = people
        for index in members.indices {
            members[index].seat = nil
            members[index].movementSpeed = 0
            // Tolik starts at the passenger door. Roma looks behind that door first.
            let preferredYaw = car.yaw + (members[index].id == .tolik ? .pi / 2 : 3 * .pi / 4)
            var exit: SIMD2<Float>?
            for clearance: Float in [0.23, 0.85, 1.9, 3.3] {
                let radius = CompanionRoute.carGap + clearance
                for turn: Float in [0, 1, -1, 2, -2, 3, -3, 4] {
                    let direction = forward(preferredYaw + turn * .pi / 4)
                    let candidate = car.position + direction * radius
                    guard CityLayout.downtown.clearDistance(
                        from: car.position, direction: direction, maximum: radius, padding: CompanionRoute.radius
                    ) >= radius - 0.001,
                    CompanionRoute.downtown.canTravel(from: candidate, to: candidate, blockedBy: cars),
                    footprint?.overlaps(circleAt: candidate, radius: CompanionRoute.radius) != true,
                    pedestrians.allSatisfy({ walker in
                        let offset = walker.position - car.position
                        let along = max(0, min(radius, dot(offset, direction)))
                        return length(offset - direction * along) >= CompanionRoute.radius + PedestrianCrowd.radius
                    }),
                    occupied.allSatisfy({ length(candidate - $0) >= 1 }) else { continue }
                    exit = candidate
                    break
                }
                if exit != nil { break }
            }
            if let exit {
                members[index].position = exit
                members[index].yaw = heading(exit - car.position)
                occupied.append(exit)
            }
        }
    }

    private func formationTarget(
        leader: SIMD2<Float>, side: Float, blockedBy cars: [SIMD2<Float>]
    ) -> SIMD2<Float> {
        let right = SIMD2(-headingToFollow.y, headingToFollow.x) * side
        let spacing: Float = 2.9
        let back = -headingToFollow * spacing
        let offsets = [back + right * 1.5, back + right * 0.8, back, back - right, right * spacing, -right * spacing]

        for offset in offsets {
            let candidate = leader + offset
            let distance = length(offset)
            guard CityLayout.downtown.clearDistance(from: leader, direction: offset, maximum: distance) >= distance,
                  CompanionRoute.downtown.canTravel(from: candidate, to: candidate, blockedBy: cars) else { continue }
            return candidate
        }
        return leader + back
    }

    private mutating func pathWaypoint(
        from position: SIMD2<Float>, to target: SIMD2<Float>, index: Int, cars: [SIMD2<Float>], deltaTime: Float
    ) -> SIMD2<Float> {
        guidance[index].rerouteDelay -= deltaTime
        if CompanionRoute.downtown.canTravel(from: position, to: target, blockedBy: cars) {
            guidance[index].waypoint = nil
            return target
        }
        if guidance[index].rerouteDelay <= 0 {
            guidance[index].waypoint = CompanionRoute.downtown.waypoint(from: position, to: target, blockedBy: cars)
            guidance[index].rerouteDelay = 0.3
        }
        return guidance[index].waypoint ?? target
    }

    private func step(
        from position: SIMD2<Float>, toward waypoint: SIMD2<Float>, budget: Float,
        blockedBy cars: [SIMD2<Float>], people: [SIMD2<Float>], pedestrians: [PedestrianState]
    ) -> SIMD2<Float> {
        let offset = waypoint - position
        let distance = length(offset)
        let overlap = cars.first { length($0 - position) < CompanionRoute.carGap }

        let travel: SIMD2<Float>
        let stride: Float
        if let overlap, distance < 0.12 || dot(position - overlap, offset) <= 0 {
            let escape = position - overlap
            let gap = length(escape)
            travel = gap > 0.001 ? escape / gap : SIMD2(1, 0)
            stride = budget
        } else {
            guard distance > 0.12 else { return position }
            travel = offset / distance
            stride = min(distance, budget)
        }

        let right = SIMD2(-travel.y, travel.x)
        let directions = [travel, travel * 0.83 + right * 0.56, travel * 0.83 - right * 0.56, right, -right]
        for direction in directions {
            let next = position + direction * stride
            guard CompanionRoute.downtown.canTravel(from: position, to: next, blockedBy: cars),
                  pedestrians.allSatisfy({ walker in
                      let gap = length(walker.position - next)
                      return gap >= CompanionRoute.radius + PedestrianCrowd.radius || gap > length(walker.position - position)
                  }),
                  people.allSatisfy({ person in
                      let gap = length(person - next)
                      return gap >= 1 || gap > length(person - position)
                  }) else { continue }
            return next
        }
        return position
    }
}
