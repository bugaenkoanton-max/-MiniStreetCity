import Foundation

public struct BuildingLot: Sendable {
    public let position: SIMD2<Float>
    public let size: SIMD2<Float>
    public let height: Float
    public let style: Int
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
            if let hit = rayBoxDistance(
                origin: origin,
                direction: direction,
                lower: building.position - halfSize,
                upper: building.position + halfSize,
                maximum: distance
            ) {
                distance = hit
            }
        }
        return distance
    }

    func isClear(at position: SIMD2<Float>, radius: Float) -> Bool {
        guard abs(position.x) + radius <= halfExtent, abs(position.y) + radius <= halfExtent else { return false }

        for building in buildings {
            let delta = position - building.position
            let gap = SIMD2(
                max(0, abs(delta.x) - building.size.x / 2),
                max(0, abs(delta.y) - building.size.y / 2)
            )
            if dot(gap, gap) < radius * radius { return false }
        }
        return true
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

private func rayBoxDistance(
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
