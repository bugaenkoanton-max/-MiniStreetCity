import Foundation

public struct BuildingLot: Sendable {
    public let position: SIMD2<Float>
    public let size: SIMD2<Float>
    public let height: Float
    public let style: Int

    public enum Landmark: Sendable { case shop, station }
    public var landmark: Landmark? {
        if position == SIMD2(21, 21) { return .shop }
        if position == SIMD2(-22, 20) { return .station }
        return nil
    }
}

public struct CityLayout: Sendable {
    public let halfExtent: Float
    public let roadCenters: [Float]
    public let roadWidth: Float
    public let buildings: [BuildingLot]

    public static let downtown: CityLayout = {
        let blockCenters: [Float] = [-55, -21, 21, 55]
        let heights: [Float] = [8, 13, 10, 17, 12, 19, 9, 15]
        var buildings: [BuildingLot] = []

        for (row, z) in blockCenters.enumerated() {
            for (column, x) in blockCenters.enumerated() {
                let index = row * blockCenters.count + column
                let width: Float = abs(x) < 30 ? Float(17 + index % 5) : 13
                let depth: Float = abs(z) < 30 ? Float(16 + (index * 3) % 7) : 14
                buildings.append(BuildingLot(
                    position: SIMD2(x + Float(index % 3 - 1), z + Float(index % 4 - 2)),
                    size: SIMD2(width, depth),
                    height: heights[(index * 5 + row) % heights.count],
                    style: index % 5
                ))
            }
        }

        let outer: [Float] = [-105, -63, -21, 21, 63, 105]
        for z in outer {
            for x in outer where abs(x) >= 100 || abs(z) >= 100 {
                buildings.append(BuildingLot(position: SIMD2(x,z), size: SIMD2(18,20),
                    height: heights[buildings.count % heights.count], style: buildings.count % 5))
            }
        }
        return CityLayout(halfExtent: 116, roadCenters: [-84, -42, 0, 42, 84], roadWidth: 10, buildings: buildings)
    }()

    public func clearDistance(
        from origin: SIMD2<Float>, direction: SIMD2<Float>, maximum: Float, padding: Float = 0
    ) -> Float {
        let directionLength = length(direction)
        guard directionLength.isFinite, directionLength > 0, maximum.isFinite, maximum > 0 else { return 0 }

        let direction = direction / directionLength
        let margin = max(0, padding)
        let boundary = halfExtent - margin
        guard abs(origin.x) <= boundary, abs(origin.y) <= boundary else { return 0 }

        var distance = maximum
        for axis in 0..<2 where abs(direction[axis]) > 0.00001 {
            let edge = direction[axis] > 0 ? boundary : -boundary
            distance = min(distance, (edge - origin[axis]) / direction[axis])
        }

        for building in buildings {
            let halfSize = building.size / 2 + SIMD2(repeating: margin)
            let lower = building.position - halfSize
            let upper = building.position + halfSize
            // At an exact padding contact the path may leave or follow the
            // wall, but any movement into it still tests the occupied volume.
            if margin > 0 && (0..<2).contains(where: { axis in
                (origin[axis] == upper[axis] && direction[axis] >= 0) ||
                (origin[axis] == lower[axis] && direction[axis] <= 0)
            }) { continue }
            if let hit = rayBoxDistance(origin: origin, direction: direction, lower: lower,
                                       upper: upper, maximum: distance) {
                distance = hit
            }
        }
        return distance
    }

    /// Damage-only contact normal for street cars with the circular footprint.
    /// Use the nearest point of the same building rectangle checked by isClear.
    func circularBuildingImpact(at position: SIMD2<Float>, radius: Float) -> SIMD2<Float>? {
        var direction: SIMD2<Float>?
        var leastDepth: Float = .infinity
        for lot in buildings {
            let fromCenter = position - lot.position
            let halfSize = lot.size / 2
            let nearest = SIMD2(
                max(-halfSize.x, min(halfSize.x, fromCenter.x)),
                max(-halfSize.y, min(halfSize.y, fromCenter.y))
            )
            let offset = nearest - fromCenter
            let square = dot(offset, offset)
            guard square < radius * radius else { continue }
            let distance = sqrt(square)
            let depth = radius - distance
            guard depth < leastDepth else { continue }

            if distance > 0.00001 {
                direction = offset / distance
            } else {
                // Starting on or inside a face: use the inward normal of the nearest face.
                let gap = halfSize - SIMD2(abs(fromCenter.x), abs(fromCenter.y))
                direction = gap.x <= gap.y
                    ? [fromCenter.x < 0 ? 1 : -1, 0]
                    : [0, fromCenter.y < 0 ? 1 : -1]
            }
            leastDepth = depth
        }
        return direction
    }

    func isClear(at position: SIMD2<Float>, radius: Float) -> Bool {
        guard abs(position.x) + radius <= halfExtent, abs(position.y) + radius <= halfExtent else { return false }

        let radiusSquared = radius * radius
        for building in buildings {
            let gapX = max(0, abs(position.x - building.position.x) - building.size.x / 2)
            let gapXSquared = gapX * gapX
            // If one axis already clears the circle, the other cannot make it hit.
            // Comparing the squared gap keeps the original exact tangent rule.
            if gapXSquared >= radiusSquared { continue }
            let gapZ = max(0, abs(position.y - building.position.y) - building.size.y / 2)
            if gapXSquared + gapZ * gapZ < radiusSquared { return false }
        }
        return true
    }
}

struct CityCarFootprint {
    private static let halfWidth: Float = 0.96
    static let halfLength: Float = 2.39

    let center: SIMD2<Float>
    private let front: SIMD2<Float>
    private let right: SIMD2<Float>
    private let bounds: SIMD2<Float>

    init(center: SIMD2<Float>, yaw: Float) {
        self.center = center
        front = forward(yaw)
        right = SIMD2(-front.y, front.x)
        bounds = SIMD2(
            abs(front.x) * Self.halfLength + abs(right.x) * Self.halfWidth,
            abs(front.y) * Self.halfLength + abs(right.y) * Self.halfWidth
        )
    }

    func isClear(in layout: CityLayout) -> Bool {
        guard abs(center.x) + bounds.x <= layout.halfExtent,
              abs(center.y) + bounds.y <= layout.halfExtent else { return false }
        return !layout.buildings.contains { contact(with: $0) != nil }
    }

    /// Approximate direction into the contacted building, using the least-depth
    /// axis of the same rectangle overlap test that constrains driving.
    func buildingImpact(in layout: CityLayout) -> SIMD2<Float>? {
        var closest: (depth: Float, direction: SIMD2<Float>)?
        for building in layout.buildings {
            guard let overlap = contact(with: building), overlap.depth < (closest?.depth ?? .infinity) else {
                continue
            }
            closest = overlap
        }
        return closest?.direction
    }

    private func contact(with building: BuildingLot) -> (depth: Float, direction: SIMD2<Float>)? {
        let offset = building.position - center
        let halfSize = building.size / 2
        let x = bounds.x + halfSize.x - abs(offset.x)
        let z = bounds.y + halfSize.y - abs(offset.y)
        guard x > 0, z > 0 else { return nil }

        let alongLength = abs(front.x) * halfSize.x + abs(front.y) * halfSize.y
        let acrossWidth = abs(right.x) * halfSize.x + abs(right.y) * halfSize.y
        let along = dot(offset, front), across = dot(offset, right)
        let end = Self.halfLength + alongLength - abs(along)
        let side = Self.halfWidth + acrossWidth - abs(across)
        guard end > 0, side > 0 else { return nil }

        var depth = x
        var direction = SIMD2<Float>(offset.x < 0 ? -1 : 1, 0)
        if z < depth {
            depth = z
            direction = SIMD2<Float>(0, offset.y < 0 ? -1 : 1)
        }
        if end < depth {
            depth = end
            direction = along < 0 ? -front : front
        }
        if side < depth {
            depth = side
            direction = across < 0 ? -right : right
        }
        return (depth, direction)
    }

    func overlaps(circleAt position: SIMD2<Float>, radius: Float) -> Bool {
        let offset = position - center
        let gap = SIMD2(
            max(0, abs(dot(offset, front)) - Self.halfLength),
            max(0, abs(dot(offset, right)) - Self.halfWidth)
        )
        return dot(gap, gap) < radius * radius
    }

    /// Sweep a walking player's circle against the rectangle. Side strips
    /// and round corners preserve the same footprint as the point test.
    func crossesPath(from origin: SIMD2<Float>, direction: SIMD2<Float>, distance: Float, radius: Float) -> Bool {
        let offset = origin - center
        let start = SIMD2(dot(offset, right), dot(offset, front))
        let travel = SIMD2(dot(direction, right), dot(direction, front))
        let width = Self.halfWidth, depth = Self.halfLength
        for bounds in [SIMD2(width + radius, depth), SIMD2(width, depth + radius)] {
            if rayBoxDistance(origin: start, direction: travel, lower: -bounds, upper: bounds, maximum: distance) != nil {
                return true
            }
        }
        for x in [-width, width] {
            for y in [-depth, depth] {
                let relative = SIMD2(x, y) - start
                let progress = max(0, min(distance, dot(relative, travel)))
                let gap = relative - progress * travel
                if dot(gap, gap) < radius * radius { return true }
            }
        }
        return false
    }

    /// Unit normal of the contacted panel or corner, including shallow
    /// penetrations where the next proposed step lands inside the rectangle.
    func contactNormal(at position: SIMD2<Float>) -> SIMD2<Float> {
        let offset = position - center
        let along = dot(offset, front), across = dot(offset, right)
        let end = along < 0 ? -front : front
        let side = across < 0 ? -right : right
        let x = abs(along) - Self.halfLength, y = abs(across) - Self.halfWidth
        if x <= 0 || y <= 0 { return x >= y ? end : side }
        return (end * x + side * y) / hypot(x, y)
    }
}

func dot(_ lhs: SIMD2<Float>, _ rhs: SIMD2<Float>) -> Float {
    lhs.x * rhs.x + lhs.y * rhs.y
}

func length(_ vector: SIMD2<Float>) -> Float {
    sqrt(dot(vector, vector))
}

func forward(_ yaw: Float) -> SIMD2<Float> {
    SIMD2(sin(yaw), -cos(yaw))
}

func heading(_ direction: SIMD2<Float>) -> Float {
    atan2(direction.x, -direction.y)
}

func rayBoxDistance(
    origin: SIMD2<Float>, direction: SIMD2<Float>, lower: SIMD2<Float>, upper: SIMD2<Float>, maximum: Float
) -> Float? {
    var near: Float = 0
    var far = maximum
    for axis in 0..<2 {
        let component = direction[axis]
        if abs(component) < 0.00001 {
            if origin[axis] < lower[axis] || origin[axis] > upper[axis] { return nil }
            continue
        }
        let first = (lower[axis] - origin[axis]) / component
        let second = (upper[axis] - origin[axis]) / component
        near = max(near, min(first, second))
        far = min(far, max(first, second))
        if near > far { return nil }
    }
    return near
}
