import Foundation

struct CompanionRoute: Sendable {
    static let radius: Float = 0.46
    static let carGap: Float = 2.31
    static let downtown = CompanionRoute(layout: .downtown)

    private struct Edge: Sendable {
        let index: Int
        let distance: Float
    }

    private let layout: CityLayout
    private let corners: [SIMD2<Float>]
    private let connections: [[Edge]]

    init(layout: CityLayout) {
        self.layout = layout
        let clearance = Self.radius + 0.16
        corners = layout.buildings.flatMap { building in
            let size = building.size / 2 + SIMD2<Float>(repeating: clearance)
            return [
                building.position + SIMD2(-size.x, -size.y),
                building.position + SIMD2(-size.x, size.y),
                building.position + SIMD2(size.x, -size.y),
                building.position + SIMD2(size.x, size.y),
            ].filter { layout.isClear(at: $0, radius: clearance) }
        }

        var connections = [[Edge]](repeating: [], count: corners.count)
        for start in corners.indices {
            for end in (start + 1)..<corners.count {
                let origin = corners[start]
                let target = corners[end]
                guard Self.clearBuildings(from: origin, to: target, in: layout) else { continue }
                let distance = length(target - origin)
                connections[start].append(Edge(index: end, distance: distance))
                connections[end].append(Edge(index: start, distance: distance))
            }
        }
        self.connections = connections
    }

    func canTravel(from origin: SIMD2<Float>, to target: SIMD2<Float>, blockedBy cars: [SIMD2<Float>]) -> Bool {
        layout.isClear(at: target, radius: Self.radius) &&
            Self.clearBuildings(from: origin, to: target, in: layout) &&
            Self.clearCars(from: origin, to: target, cars: cars)
    }

    func waypoint(from origin: SIMD2<Float>, to target: SIMD2<Float>, blockedBy cars: [SIMD2<Float>]) -> SIMD2<Float>? {
        if canTravel(from: origin, to: target, blockedBy: cars) { return target }

        var points = corners
        for car in cars {
            for index in 0..<8 {
                let point = car + forward(Float(index) * .pi / 4) * (Self.carGap + 0.25)
                if layout.isClear(at: point, radius: Self.radius) { points.append(point) }
            }
        }
        // The direct path failed. Any remaining route needs a final edge from
        // a corner or car waypoint. A rounded corner can be clear for standing
        // but unreachable by the padded segment test. Avoid searching the entire graph.
        guard points.contains(where: { canTravel(from: $0, to: target, blockedBy: cars) }) else { return nil }
        let startIndex = points.count
        points.append(origin)
        let endIndex = points.count
        points.append(target)

        var cost = [Float](repeating: .infinity, count: points.count)
        var firstHop = [Int?](repeating: nil, count: points.count)
        var visited = [Bool](repeating: false, count: points.count)
        let estimate = points.map { length(target - $0) }
        cost[startIndex] = 0

        while let current = lowestUnvisited(cost: cost, estimate: estimate, visited: visited) {
            if current == endIndex { return firstHop[current].map { points[$0] } }
            visited[current] = true

            if current < corners.count {
                for edge in connections[current] where !visited[edge.index] {
                    guard Self.clearCars(from: points[current], to: points[edge.index], cars: cars) else { continue }
                    relax(edge)
                }
            }

            let firstCandidate = current < corners.count ? corners.count : 0
            for index in firstCandidate..<points.count where !visited[index] {
                guard canTravel(from: points[current], to: points[index], blockedBy: cars) else { continue }
                relax(Edge(index: index, distance: length(points[index] - points[current])))
            }

            func relax(_ edge: Edge) {
                let newCost = cost[current] + edge.distance
                guard newCost < cost[edge.index] else { return }
                cost[edge.index] = newCost
                firstHop[edge.index] = firstHop[current] ?? edge.index
            }
        }
        return nil
    }

    private func lowestUnvisited(cost: [Float], estimate: [Float], visited: [Bool]) -> Int? {
        var best: Int?
        var bestEstimate: Float = .infinity
        for index in cost.indices where !visited[index] {
            let remaining = cost[index] + estimate[index]
            if remaining < bestEstimate {
                best = index
                bestEstimate = remaining
            }
        }
        return best
    }

    // Corners passed a stricter clearance test at creation. Dynamic targets are checked by canTravel.
    private static func clearBuildings(from origin: SIMD2<Float>, to target: SIMD2<Float>, in layout: CityLayout) -> Bool {
        let offset = target - origin
        let distance = length(offset)
        if distance <= 0.001 { return true }
        return layout.clearDistance(from: origin, direction: offset, maximum: distance, padding: radius) >= distance - 0.001
    }

    private static func clearCars(from origin: SIMD2<Float>, to target: SIMD2<Float>, cars: [SIMD2<Float>]) -> Bool {
        let delta = target - origin
        let distanceSquared = dot(delta, delta)
        let gapSquared = carGap * carGap
        for car in cars {
            let offset = origin - car
            let progress = dot(offset, delta)
            if dot(offset, offset) < gapSquared && progress >= 0 && distanceSquared > 0 {
                continue // A moving car can overlap a companion. Let it step directly away.
            }
            let nearestFraction = distanceSquared > 0 ? max(0, min(1, -progress / distanceSquared)) : 0
            let nearest = offset + delta * nearestFraction
            if dot(nearest, nearest) < gapSquared { return false }
        }
        return true
    }
}
