import Foundation

extension VehicleID {
    var maximumSpeed: Float {
        switch self {
        case .cityCar: return 17
        case .ferrari: return 23
        case .gelandewagen: return 17.5
        case .lada: return 18
        case .zhiguli: return 15.5
        case .bentley: return 20
        case .monsterJeep: return 19
        case .tank: return 10
        case .helicopter: return 30
        }
    }
}

struct Traffic: Sendable {
    private struct Cruise: Sendable {
        let waypoints: [SIMD2<Float>]
        let speed: Float
        var next = 0
        var pullOver: SIMD2<Float>?
        var waitingForPedestrian = false
    }

    /// Keep the straight lane segments. Replace only the corner approaches by
    /// short tangent curves, trimmed further when an adjoining segment is short.
    private static func roundedWaypoints(_ corners: [SIMD2<Float>]) -> [SIMD2<Float>] {
        guard corners.count >= 3 else { return corners }
        return corners.indices.flatMap { index -> [SIMD2<Float>] in
            let corner = corners[index]
            let incoming = corner - corners[(index + corners.count - 1) % corners.count]
            let outgoing = corners[(index + 1) % corners.count] - corner
            let before = length(incoming), after = length(outgoing)
            guard before > 0.1, after > 0.1 else { return [corner] }
            let inDirection = incoming / before, outDirection = outgoing / after
            let alignment = dot(inDirection, outDirection)
            guard alignment > -0.95, alignment < 0.995 else { return [corner] }

            let trim = min(2.1, before / 3, after / 3)
            let entry = corner - inDirection * trim
            let exit = corner + outDirection * trim
            // Quadratic Bézier with the old corner as its control point.
            return (0...6).map { point in
                let t = Float(point) / 6, remainder = 1 - t
                return entry * (remainder * remainder) + corner * (2 * remainder * t) + exit * (t * t)
            }
        }
    }

    private struct Spawn: Sendable {
        let pose: CarState
        let cruise: Cruise
    }

    private static let spawns: [VehicleID: Spawn] = [
        .ferrari: Spawn(
            pose: CarState(position: SIMD2(-2.65, 13.2), yaw: .pi, speed: 4.8),
            cruise: Cruise(waypoints: [SIMD2(-2.65, 39.35), SIMD2(39.35, 39.35),
                                        SIMD2(39.35, 2.65), SIMD2(-2.65, 2.65)], speed: 5.8)
        ),
        .gelandewagen: Spawn(
            pose: CarState(position: SIMD2(44.65, -19), yaw: 0, speed: 4.6),
            cruise: Cruise(waypoints: [SIMD2(44.65, -44.65), SIMD2(2.65, -44.65),
                                        SIMD2(2.65, -2.65), SIMD2(44.65, -2.65)], speed: 4.6)
        ),
        .lada: Spawn(
            pose: CarState(position: SIMD2(-44.65, -23), yaw: 0, speed: 5),
            cruise: Cruise(waypoints: [SIMD2(-44.65, -44.65), SIMD2(-2.65, -44.65),
                                        SIMD2(-2.65, -2.65), SIMD2(-44.65, -2.65)], speed: 5)
        ),
        .zhiguli: Spawn(
            pose: CarState(position: SIMD2(-39.35, 10), yaw: .pi, speed: 4.2),
            cruise: Cruise(waypoints: [SIMD2(-39.35, 44.65), SIMD2(-44.65, 44.65),
                                        SIMD2(-44.65, 2.65), SIMD2(-39.35, 2.65)], speed: 4.2)
        ),
        .bentley: Spawn(
            pose: CarState(position: SIMD2(39.35, 27), yaw: 0, speed: 5.4),
            cruise: Cruise(waypoints: [SIMD2(39.35, 2.65), SIMD2(-2.65, 2.65),
                                        SIMD2(-2.65, 39.35), SIMD2(39.35, 39.35)], speed: 5.4)
        ),
    ]

    static let initialFleet: [VehicleID: CarState] = {
        var fleet = spawns.mapValues(\.pose)
        fleet[.cityCar] = CarState(position: SIMD2(2.5, 15))
        fleet[.monsterJeep] = CarState(position: SIMD2(84, 22))
        fleet[.tank] = CarState(position: SIMD2(-84, 24))
        fleet[.helicopter] = CarState(position: SIMD2(0, -84))
        return fleet
    }()

    private static let classicRoutes = spawns.mapValues(\.cruise)
    private static let roundedRoutes = classicRoutes.mapValues {
        Cruise(waypoints: roundedWaypoints($0.waypoints), speed: $0.speed)
    }

    private let roundTurns: Bool
    private var routes: [VehicleID: Cruise]

    init(roundTurns: Bool = false) {
        self.roundTurns = roundTurns
        routes = roundTurns ? Self.roundedRoutes : Self.classicRoutes
    }

    func isCruising(_ id: VehicleID) -> Bool { routes[id] != nil }

    mutating func requestStop(_ id: VehicleID, vehicle: CarState, layout: CityLayout) {
        guard let route = routes[id] else { return }
        if route.pullOver != nil {
            // A repeat request can park a yielding, already stationary car in place.
            if route.waitingForPedestrian && vehicle.speed == 0 { routes.removeValue(forKey: id) }
            return
        }
        let direction = forward(vehicle.yaw)
        let crossAxis = abs(direction.x) > abs(direction.y) ? 1 : 0
        let laneCoordinate = vehicle.position[crossAxis]
        let road = layout.roadCenters.min { abs($0 - laneCoordinate) < abs($1 - laneCoordinate) } ?? laneCoordinate
        var curb = SIMD2<Float>.zero
        curb[crossAxis] = laneCoordinate >= road ? 0.8 : -0.8
        let goal = vehicle.position + direction * min(0.9, abs(vehicle.speed) * 0.25) + curb
        routes[id]?.pullOver = layout.isClear(at: goal, radius: GameState.carRadius) ? goal : vehicle.position
    }

    mutating func update(
        fleet: inout [VehicleID: CarState], layout: CityLayout, player: SIMD2<Float>?, deltaTime: Float,
        pedestrians: [SIMD2<Float>] = []
    ) {
        update(fleet: &fleet, layout: layout, player: player, deltaTime: deltaTime,
               positions: pedestrians)
    }

    mutating func update(
        fleet: inout [VehicleID: CarState], layout: CityLayout, player: SIMD2<Float>?, deltaTime: Float,
        crowd: [PedestrianState]
    ) {
        // Borrow the current positions for this substep without allocating a second array.
        update(fleet: &fleet, layout: layout, player: player, deltaTime: deltaTime,
               positions: crowd.lazy.map(\.position))
    }

    private mutating func update<Positions: Collection>(
        fleet: inout [VehicleID: CarState], layout: CityLayout, player: SIMD2<Float>?, deltaTime: Float,
        positions pedestrians: Positions
    ) where Positions.Element == SIMD2<Float> {
        for id in VehicleID.allCases {
            guard var route = routes[id], var vehicle = fleet[id] else { continue }
            let target = route.pullOver ?? route.waypoints[route.next]
            let offset = target - vehicle.position
            let distance = length(offset)
            let isPullingOver = route.pullOver != nil
            let nearby = player.map { length($0 - vehicle.position) < 6 } ?? false
            let pedestrianAhead: Bool
            if pedestrians.isEmpty {
                pedestrianAhead = false
            } else {
                // The model's yaw can lag behind the path at a turn. Check both
                // the direction the car faces and the segment it will actually drive.
                let heading = forward(vehicle.yaw)
                let across = SIMD2(-heading.y, heading.x)
                let pathDirection: SIMD2<Float>? = distance > 0.035 ? offset / distance : nil
                let pathAcross = pathDirection.map { SIMD2(-$0.y, $0.x) }
                let pathLookAhead = min(6, distance + GameState.carRadius)
                pedestrianAhead = pedestrians.contains { point in
                    let offset = point - vehicle.position
                    let ahead = dot(offset, heading)
                    if ahead > 0 && ahead < 6 && abs(dot(offset, across)) < 2.4 { return true }
                    guard let pathDirection, let pathAcross else { return false }
                    let pathAhead = dot(offset, pathDirection)
                    return pathAhead > 0 && pathAhead < pathLookAhead && abs(dot(offset, pathAcross)) < 2.4
                }
            }
            let targetSpeed: Float = pedestrianAhead ? 0 : (isPullingOver ? min(2.8, distance * 5) : (nearby ? min(2.8, route.speed) : route.speed))
            let acceleration: Float = isPullingOver ? 12 : 6
            let speedChange = min(acceleration * deltaTime, abs(targetSpeed - vehicle.speed))
            vehicle.speed += targetSpeed > vehicle.speed ? speedChange : -speedChange

            var heldForPedestrian = false
            var reachedWaypoint = distance <= 0.035
            if !reachedWaypoint {
                let direction = offset / distance
                let step = min(distance, vehicle.speed * deltaTime)
                let next = vehicle.position + direction * step
                let openToVehicles = canOccupy(next, except: id, fleet: fleet, layout: layout, player: player)
                let pedestrianOverlap = openToVehicles && pedestrians.contains {
                    length($0 - next) < GameState.carRadius + PedestrianCrowd.radius
                }
                heldForPedestrian = openToVehicles && (pedestrianAhead || pedestrianOverlap)
                if openToVehicles && !pedestrianOverlap {
                    vehicle.position = next
                    reachedWaypoint = roundTurns && step >= distance - 0.0001
                    if !isPullingOver && step > 0 {
                        let turn = (heading(direction) - vehicle.yaw).remainder(dividingBy: 2 * .pi)
                        vehicle.yaw = (vehicle.yaw + max(-deltaTime * 5, min(deltaTime * 5, turn)))
                            .remainder(dividingBy: 2 * .pi)
                    }
                } else {
                    vehicle.speed = 0
                }
            }

            if isPullingOver && (distance <= 0.07 || (vehicle.speed == 0 && !heldForPedestrian)) {
                vehicle.speed = 0
                routes.removeValue(forKey: id)
            } else if isPullingOver {
                route.waitingForPedestrian = heldForPedestrian && vehicle.speed == 0
                routes[id] = route
            } else if reachedWaypoint {
                route.next = (route.next + 1) % route.waypoints.count
                routes[id] = route
            }
            fleet[id] = vehicle
        }
    }

    private func canOccupy(
        _ position: SIMD2<Float>, except id: VehicleID, fleet: [VehicleID: CarState],
        layout: CityLayout, player: SIMD2<Float>?
    ) -> Bool {
        let radius = GameState.carRadius
        if let player, length(player - position) < radius + GameState.playerRadius { return false }
        return layout.isClear(at: position, radius: radius) &&
            fleet.allSatisfy { otherID, vehicle in
                guard otherID != id, vehicle.altitude < 3 else { return true }
                if otherID == .cityCar {
                    return !CityCarFootprint(center: vehicle.position, yaw: vehicle.yaw)
                        .overlaps(circleAt: position, radius: radius)
                }
                return length(vehicle.position - position) >= 2 * radius
            }
    }
}
