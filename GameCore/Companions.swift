import Foundation

public enum CompanionID: String, CaseIterable, Sendable {
    case tolik = "Толик"
    case roma = "Рома"
}

public struct CompanionState: Identifiable, Sendable {
    public let id: CompanionID
    public internal(set) var position: SIMD2<Float>
    public internal(set) var yaw: Float = 0
    public internal(set) var isMoving = false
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
    private var wasDriving = false
    private var headingToFollow = SIMD2<Float>(0, -1)

    mutating func update(
        leaderFrom previous: SIMD2<Float>, to leader: SIMD2<Float>, isDriving: Bool,
        cars: [SIMD2<Float>], enemies: [SIMD2<Float>], deltaTime: Float
    ) {
        if isDriving {
            for index in members.indices {
                members[index].position = leader
                members[index].isMoving = false
            }
            guidance = [Guidance(), Guidance()]
            wasDriving = true
            return
        }
        if wasDriving {
            wasDriving = false
            let candidates = (0..<16).map { leader + forward(Float($0) * .pi / 8) * 2.0 }
            for index in members.indices {
                if let spot = candidates.first(where: { candidate in
                    CompanionRoute.downtown.canTravel(from: candidate, to: candidate, blockedBy: cars) &&
                    (index == 0 || length(candidate - members[0].position) > 1)
                }) { members[index].position = spot }
            }
        }
        let leaderTravel = leader - previous
        let leaderDistance = length(leaderTravel)
        if leaderDistance > 0.003 { headingToFollow = leaderTravel / leaderDistance }

        for index in members.indices {
            let position = members[index].position
            let side: Float = index == 0 ? -1 : 1
            let target = formationTarget(leader: leader, side: side, driving: isDriving, blockedBy: cars)
            let waypoint = pathWaypoint(from: position, to: target, index: index, cars: cars, deltaTime: deltaTime)
            let teammate = members[1 - index].position
            let speed = catchUpSpeed(distance: length(target - position), driving: isDriving)
            let next = step(from: position, toward: waypoint, budget: speed * deltaTime,
                            blockedBy: cars, people: enemies + [leader, teammate])
            let movement = next - position
            members[index].position = next
            members[index].isMoving = length(movement) > 0.005
            if members[index].isMoving {
                let yaw = members[index].yaw
                let turn = (heading(movement) - yaw).remainder(dividingBy: 2 * .pi)
                members[index].yaw = (yaw + turn * min(1, deltaTime * 15)).remainder(dividingBy: 2 * .pi)
            }
        }
    }

    private func formationTarget(
        leader: SIMD2<Float>, side: Float, driving: Bool, blockedBy cars: [SIMD2<Float>]
    ) -> SIMD2<Float> {
        let right = SIMD2(-headingToFollow.y, headingToFollow.x) * side
        let spacing: Float = driving ? 4.6 : 2.9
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

    private func catchUpSpeed(distance: Float, driving: Bool) -> Float {
        let base: Float = driving ? 9.5 : 4.8
        let limit: Float = driving ? 28 : 12
        return min(limit, base + distance * 2.4)
    }

    private func step(
        from position: SIMD2<Float>, toward waypoint: SIMD2<Float>, budget: Float,
        blockedBy cars: [SIMD2<Float>], people: [SIMD2<Float>]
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
                  people.allSatisfy({ person in
                      let gap = length(person - next)
                      return gap >= 1 || gap > length(person - position)
                  }) else { continue }
            return next
        }
        return position
    }
}
