import GameCore
import RealityKit
import UIKit

@MainActor
enum CityArt {
    static func color(_ hex: UInt32) -> UIColor {
        UIColor(
            red: CGFloat((hex >> 16) & 255) / 255,
            green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: 1
        )
    }

    static func box(
        _ size: SIMD3<Float>, at position: SIMD3<Float>, color tint: UInt32,
        glow: Bool = false
    ) -> ModelEntity {
        let shape = ModelEntity(
            mesh: .generateBox(size: size),
            materials: [material(tint, glow: glow)]
        )
        shape.position = position
        return shape
    }

    static func roundedBox(
        _ size: SIMD3<Float>, at position: SIMD3<Float>, color tint: UInt32, radius: Float
    ) -> ModelEntity {
        let shape = ModelEntity(
            mesh: .generateBox(size: size, cornerRadius: radius),
            materials: [material(tint)]
        )
        shape.position = position
        return shape
    }

    static func sphere(radius: Float, color tint: UInt32) -> ModelEntity {
        ModelEntity(mesh: .generateSphere(radius: radius), materials: [material(tint)])
    }

    static func groundMarker(radius: Float, color tint: UInt32) -> ModelEntity {
        let marker = ModelEntity(
            mesh: .generateSphere(radius: radius),
            materials: [material(tint, glow: true)]
        )
        marker.scale.y = 0.025
        return marker
    }

    private static func material(_ tint: UInt32, glow: Bool = false) -> any Material {
        if glow { return UnlitMaterial(color: color(tint)) }
        let glass: Set<UInt32> = [0x455663, 0x586A74, 0x778891, 0x34434D]
        if glass.contains(tint) {
            return SimpleMaterial(color: color(tint), roughness: 0.23, isMetallic: true)
        }
        return SimpleMaterial(color: color(tint), roughness: 0.88, isMetallic: false)
    }

    static func city(_ layout: CityLayout) -> Entity {
        let root = Entity()
        let mesh = CityMesh()
        let edge = layout.halfExtent
        let width = layout.roadWidth
        let roadEnd = edge * 2

        mesh.add([roadEnd + 24, 0.24, roadEnd + 24], [0, -0.19, 0], 0x59624A)
        for center in layout.roadCenters {
            mesh.add([width, 0.06, roadEnd], [center, -0.034, 0], 0x36383A)
            mesh.add([roadEnd, 0.06, width], [0, -0.039, center], 0x36383A)
            addSidewalks(mesh, along: center, layout: layout)
            for offset: Float in stride(from: -edge + 2, through: edge - 2, by: 3.0) {
                guard layout.roadCenters.allSatisfy({ abs($0 - offset) > width / 2 + 2 }) else {
                    continue
                }
                mesh.add([0.09, 0.018, 1.36], [center, 0.008, offset], 0xC2AB72)
                mesh.add([1.36, 0.018, 0.09], [offset, 0.008, center], 0xC2AB72)
            }
            for crossing in layout.roadCenters {
                let stripeOffset = width / 2 + 0.65
                for side: Float in [-1, 1] {
                    for index in -3...3 {
                        let offset = Float(index) * width / 9
                        mesh.add([0.46, 0.018, 1.25], [center + offset, 0.012, crossing + side * stripeOffset], 0xBEBDB5)
                        mesh.add([1.25, 0.018, 0.46], [center + side * stripeOffset, 0.012, crossing + offset], 0xBEBDB5)
                    }
                    addLamp(mesh, x: center + side * (width / 2 + 0.62), z: crossing + width / 2 + 1.5)
                    addTree(mesh, x: center + side * (width / 2 + 2.5), z: crossing - width / 2 - 3.3)
                }
            }
        }

        let facades: [UInt32] = [0x8B7566, 0x8F918E, 0xB1A493, 0x777B79, 0x917366]
        let trim: [UInt32] = [0x544C43, 0x5E6261, 0x746A5B, 0x4D5150, 0x634D43]
        for lot in layout.buildings where !CityLandmarks.isLandmarkLot(lot.position) {
            let variant = lot.style % facades.count
            addBuilding(mesh, position: lot.position, size: lot.size, height: lot.height,
                        facade: facades[variant], trim: trim[variant], variant: variant)
        }
        // Leave the sky clear rather than using floating box-shaped clouds.
        addStreetDetails(mesh, layout: layout)
        for side: Float in [-1, 1] {
            mesh.add([roadEnd, 0.23, 0.31], [0, 0.11, side * edge], 0x50544A)
            mesh.add([0.31, 0.23, roadEnd], [side * edge, 0.11, 0], 0x50544A)
        }
        for entity in mesh.entities() {
            root.addChild(entity)
        }
        return root
    }

    // Small batched surface details: no new physics bodies or per-patch entities.
    private static func addStreetDetails(_ mesh: CityMesh, layout: CityLayout) {
        let edge = layout.halfExtent
        let half = layout.roadWidth / 2
        let wear: [UInt32] = [0x3B3D3E, 0x404143, 0x333537, 0x383B3D]
        for center in layout.roadCenters {
            for i in 0..<210 {
                let along = -edge + 1 + Float((i * 73 + 19) % 1000) / 1000 * (edge * 2 - 2)
                let across = (Float((i * 137 + 43) % 997) / 997 - 0.5) * (layout.roadWidth - 0.8)
                guard layout.roadCenters.allSatisfy({ abs($0 - along) > half + 2 }),
                      abs(across) > 0.18 else { continue }
                let a = 0.12 + Float(i % 9) * 0.10
                let b = 0.09 + Float(i % 6) * 0.11
                mesh.add([a, 0.003, b], [center + across, 0.000, along], wear[i % wear.count])
                mesh.add([b, 0.003, a], [along, 0.000, center + across], wear[(i + 1) % wear.count])
            }
            for along: Float in stride(from: -edge + 1, through: edge - 1, by: 1.4) {
                guard layout.roadCenters.allSatisfy({ abs($0 - along) > half + 0.4 }) else { continue }
                for side: Float in [-1, 1] {
                    let curb = center + side * (half + 0.95)
                    mesh.add([1.55, 0.004, 0.018], [curb, 0.058, along], 0x77756F)
                    mesh.add([0.018, 0.004, 1.55], [along, 0.055, curb], 0x77756F)
                }
            }
            for along: Float in stride(from: -edge + 8, through: edge - 8, by: 13) {
                guard layout.roadCenters.allSatisfy({ abs($0 - along) > half + 2 }) else { continue }
                let gutter = center + half - 0.32
                mesh.add([0.30, 0.006, 0.55], [gutter, 0.003, along], 0x25292B)
                for bar in -2...2 {
                    mesh.add([0.25, 0.007, 0.025], [gutter, 0.007, along + Float(bar) * 0.085], 0x646565)
                }
            }
        }
    }

    private static func addSidewalks(_ mesh: CityMesh, along center: Float, layout: CityLayout) {
        let halfWidth = layout.roadWidth / 2
        let boundaries = [-layout.halfExtent] + layout.roadCenters + [layout.halfExtent]
        for index in 0..<(boundaries.count - 1) {
            let start = boundaries[index] + (index == 0 ? 0 : halfWidth + 0.1)
            let end = boundaries[index + 1] - (index == boundaries.count - 2 ? 0 : halfWidth + 0.1)
            for side: Float in [-1, 1] {
                let middle = (start + end) / 2
                let curb = center + side * (halfWidth + 0.11)
                let sidewalk = center + side * (halfWidth + 0.95)
                mesh.add([1.72, 0.10, end - start], [sidewalk, 0.006, middle], 0x95928A)
                mesh.add([end - start, 0.10, 1.72], [middle, 0.003, sidewalk], 0x95928A)
                mesh.add([0.17, 0.10, end - start], [curb, 0.004, middle], 0x757773)
                mesh.add([end - start, 0.10, 0.17], [middle, 0.002, curb], 0x757773)
            }
        }
    }

    private static func addLamp(_ mesh: CityMesh, x: Float, z: Float) {
        mesh.add([0.24, 0.16, 0.24], [x, 0.13, z], 0x657F84)
        mesh.add([0.08, 3.1, 0.08], [x, 1.59, z], 0x52727C)
        mesh.add([0.50, 0.11, 0.22], [x - 0.15, 3.16, z], 0x52727C)
        mesh.add([0.25, 0.05, 0.15], [x - 0.3, 3.09, z], 0xFFF1BD, glow: true)
    }

    private static func addTree(_ mesh: CityMesh, x: Float, z: Float) {
        mesh.add([1.55, 0.09, 1.55], [x, 0.02, z], 0x555D40)
        mesh.add([0.20, 2.45, 0.20], [x, 1.20, z], 0x64523D)
        mesh.add([1.35, 1.09, 1.15], [x, 2.45, z], 0x405735)
        mesh.add([1.78, 0.79, 1.45], [x, 2.99, z], 0x4C6038)
        mesh.add([1.04, 0.42, 0.98], [x + 0.12, 3.52, z], 0x5A6940)
    }

    private static func addClouds(_ mesh: CityMesh) {
        let cloudPositions: [SIMD3<Float>] = [[-29, 21, -58], [12, 17, -66], [50, 23, -51],
                                             [-63, 21, 3], [59, 23, 42], [-20, 24, 74]]
        for position in cloudPositions {
            mesh.add([9.2, 0.72, 2.9], position, 0xE4F4FD, glow: true)
            mesh.add([5.7, 0.81, 3.1], position + [0.65, 0.56, 0.2], 0xFAFDFF, glow: true)
            mesh.add([2.4, 0.63, 2.2], position + [-1.9, 1.0, -0.3], 0xFAFDFF, glow: true)
        }
    }

    private static func addBuilding(
        _ mesh: CityMesh, position: SIMD2<Float>, size: SIMD2<Float>, height: Float,
        facade: UInt32, trim: UInt32, variant: Int
    ) {
        let x = position.x
        let z = position.y
        mesh.add([size.x + 1.0, 0.11, size.y + 1.0], [x, 0.01, z], 0x85827A)
        mesh.add([size.x, height, size.y], [x, height * 0.5, z], facade)
        mesh.add([size.x + 0.19, 0.25, size.y + 0.19], [x, height - 0.04, z], trim)
        mesh.add([size.x * 0.39, 0.45, size.y * 0.4], [x, height + 0.30, z], 0x65696A)

        // Real-world facade depth: foundation, roof parapet and floor bands.
        mesh.add([size.x + 0.12, 0.45, size.y + 0.12], [x, 0.25, z], trim)
        for side: Float in [-1, 1] {
            mesh.add([size.x + 0.14, 0.36, 0.16], [x, height + 0.18, z + side * size.y / 2], trim)
            mesh.add([0.16, 0.36, size.y], [x + side * size.x / 2, height + 0.18, z], trim)
        }
        for level in 0..<max(1, Int((height - 0.7) / 1.7)) {
            let y = 1.25 + Float(level) * 1.70
            if level > 0 {
                mesh.add([size.x + 0.10, 0.10, size.y + 0.10], [x, y - 0.63, z], trim)
            }
            let columns = max(2, Int(size.x / 1.7))
            let rows = max(2, Int(size.y / 1.7))
            for column in 0..<columns {
                let offset = ((Float(column) + 0.5) / Float(columns) - 0.5) * (size.x - 0.45)
                for side: Float in [-1, 1] {
                    let lit = (level + column * 3 + variant + (side < 0 ? 2 : 0)) % 5
                    let glass: UInt32 = lit == 0 ? 0x778891 : (lit == 1 ? 0x586A74 : 0x455663)
                    let wall = z + side * size.y / 2
                    mesh.add([1.04, 0.99, 0.11], [x + offset, y, wall], 0x34434D)
                    mesh.add([0.86, 0.80, 0.035], [x + offset, y, wall + side * 0.07], glass)
                    mesh.add([0.035, 0.83, 0.04], [x + offset, y, wall + side * 0.095], trim)
                    mesh.add([1.11, 0.10, 0.20], [x + offset, y - 0.49, wall + side * 0.07], trim)
                }
            }
            for row in 0..<rows {
                let offset = ((Float(row) + 0.5) / Float(rows) - 0.5) * (size.y - 0.45)
                for side: Float in [-1, 1] {
                    let lit = (level * 2 + row + variant + (side < 0 ? 1 : 0)) % 7
                    let glass: UInt32 = lit == 0 ? 0x778891 : (lit == 1 ? 0x586A74 : 0x455663)
                    let wall = x + side * size.x / 2
                    mesh.add([0.11, 0.99, 1.04], [wall, y, z + offset], 0x34434D)
                    mesh.add([0.035, 0.80, 0.86], [wall + side * 0.07, y, z + offset], glass)
                    mesh.add([0.04, 0.83, 0.035], [wall + side * 0.095, y, z + offset], trim)
                    mesh.add([0.20, 0.10, 1.11], [wall + side * 0.07, y - 0.49, z + offset], trim)
                }
            }
        }
        if variant == 1 || variant == 3 {
            mesh.add([size.x * 0.67, 0.12, 0.04], [x, 2.08, z - size.y / 2 - 0.04], 0xEDE1B2, glow: true)
        }
    }

    // Batch the static geometry by material so windows and road markings share draw calls.
    private final class CityMesh {
        private struct Surface: Hashable {
            let tint: UInt32
            let glow: Bool
        }

        private struct Geometry {
            var positions: [SIMD3<Float>] = []
            var normals: [SIMD3<Float>] = []
            var indices: [UInt32] = []

            mutating func face(center: SIMD3<Float>, u: SIMD3<Float>, v: SIMD3<Float>, normal: SIMD3<Float>) {
                let start = UInt32(positions.count)
                positions += [center - u - v, center + u - v, center + u + v, center - u + v]
                normals += [normal, normal, normal, normal]
                indices += [start, start + 1, start + 2, start, start + 2, start + 3]
            }

            mutating func box(size: SIMD3<Float>, center: SIMD3<Float>) {
                let x = SIMD3<Float>(size.x * 0.5, 0, 0)
                let y = SIMD3<Float>(0, size.y * 0.5, 0)
                let z = SIMD3<Float>(0, 0, size.z * 0.5)
                face(center: center + x, u: y, v: z, normal: [1, 0, 0])
                face(center: center - x, u: z, v: y, normal: [-1, 0, 0])
                face(center: center + y, u: z, v: x, normal: [0, 1, 0])
                face(center: center - y, u: x, v: z, normal: [0, -1, 0])
                face(center: center + z, u: x, v: y, normal: [0, 0, 1])
                face(center: center - z, u: y, v: x, normal: [0, 0, -1])
            }
        }

        private var batches: [Surface: Geometry] = [:]

        func add(_ size: SIMD3<Float>, _ center: SIMD3<Float>, _ tint: UInt32, glow: Bool = false) {
            batches[Surface(tint: tint, glow: glow), default: Geometry()].box(size: size, center: center)
        }

        @MainActor
        func entities() -> [ModelEntity] {
            batches.compactMap { surface, geometry in
                var descriptor = MeshDescriptor()
                descriptor.positions = MeshBuffers.Positions(geometry.positions)
                descriptor.normals = MeshBuffers.Normals(geometry.normals)
                descriptor.primitives = .triangles(geometry.indices)
                guard let resource = try? MeshResource.generate(from: [descriptor]) else { return nil }
                return ModelEntity(mesh: resource, materials: [CityArt.material(surface.tint, glow: surface.glow)])
            }
        }
    }
}
