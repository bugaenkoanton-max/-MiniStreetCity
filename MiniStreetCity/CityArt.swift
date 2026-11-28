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
        return SimpleMaterial(color: color(tint), roughness: 0.84, isMetallic: false)
    }

    static func city(_ layout: CityLayout) -> Entity {
        let root = Entity()
        let mesh = CityMesh()
        let edge = layout.halfExtent
        let width = layout.roadWidth
        let roadEnd = edge * 2

        mesh.add([roadEnd + 24, 0.24, roadEnd + 24], [0, -0.19, 0], 0xA0C67D, glow: true)
        for center in layout.roadCenters {
            mesh.add([width, 0.06, roadEnd], [center, -0.034, 0], 0x667985, glow: true)
            mesh.add([roadEnd, 0.06, width], [0, -0.039, center], 0x667985, glow: true)
            addSidewalks(mesh, along: center, layout: layout)
            for offset: Float in stride(from: -edge + 2, through: edge - 2, by: 3.0) {
                guard layout.roadCenters.allSatisfy({ abs($0 - offset) > width / 2 + 2 }) else {
                    continue
                }
                mesh.add([0.09, 0.018, 1.36], [center, 0.008, offset], 0xFFDD87, glow: true)
                mesh.add([1.36, 0.018, 0.09], [offset, 0.008, center], 0xFFDD87, glow: true)
            }
            for crossing in layout.roadCenters {
                let stripeOffset = width / 2 + 0.65
                for side: Float in [-1, 1] {
                    for index in -3...3 {
                        let offset = Float(index) * width / 9
                        mesh.add([0.46, 0.018, 1.25], [center + offset, 0.012, crossing + side * stripeOffset], 0xE7EFF0, glow: true)
                        mesh.add([1.25, 0.018, 0.46], [center + side * stripeOffset, 0.012, crossing + offset], 0xE7EFF0, glow: true)
                    }
                    addLamp(mesh, x: center + side * (width / 2 + 0.62), z: crossing + width / 2 + 1.5)
                    addTree(mesh, x: center + side * (width / 2 + 2.5), z: crossing - width / 2 - 3.3)
                }
            }
        }

        let facades: [UInt32] = [0xE4BC96, 0x9BBACA, 0xE8D9AC, 0xA6C8B1, 0xE7B0A1]
        let trim: [UInt32] = [0xC98E73, 0x698CA0, 0xB89E6A, 0x749984, 0xCC877D]
        for lot in layout.buildings where !CityLandmarks.isLandmarkLot(lot.position) {
            let variant = lot.style % facades.count
            addBuilding(mesh, position: lot.position, size: lot.size, height: lot.height,
                        facade: facades[variant], trim: trim[variant], variant: variant)
        }
        addClouds(mesh)
        for side: Float in [-1, 1] {
            mesh.add([roadEnd, 0.23, 0.31], [0, 0.11, side * edge], 0x729057)
            mesh.add([0.31, 0.23, roadEnd], [side * edge, 0.11, 0], 0x729057)
        }
        for entity in mesh.entities() {
            root.addChild(entity)
        }
        return root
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
                mesh.add([1.72, 0.10, end - start], [sidewalk, 0.006, middle], 0xDADED6, glow: true)
                mesh.add([end - start, 0.10, 1.72], [middle, 0.003, sidewalk], 0xDADED6, glow: true)
                mesh.add([0.17, 0.10, end - start], [curb, 0.004, middle], 0xA7B6B8, glow: true)
                mesh.add([end - start, 0.10, 0.17], [middle, 0.002, curb], 0xA7B6B8, glow: true)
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
        mesh.add([1.55, 0.09, 1.55], [x, 0.02, z], 0x92B46F)
        mesh.add([0.20, 2.45, 0.20], [x, 1.20, z], 0x93724F)
        mesh.add([1.35, 1.09, 1.15], [x, 2.45, z], 0x67AB63)
        mesh.add([1.78, 0.79, 1.45], [x, 2.99, z], 0x83BB66)
        mesh.add([1.04, 0.42, 0.98], [x + 0.12, 3.52, z], 0xA1CD79)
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
        mesh.add([size.x + 1.0, 0.11, size.y + 1.0], [x, 0.01, z], 0xD5D5C4)
        mesh.add([size.x, height, size.y], [x, height * 0.5, z], facade)
        mesh.add([size.x + 0.19, 0.25, size.y + 0.19], [x, height - 0.04, z], trim)
        mesh.add([size.x * 0.39, 0.45, size.y * 0.4], [x, height + 0.30, z], 0x889DA2)

        for level in 0..<max(1, Int((height - 0.7) / 1.7)) {
            let y = 1.25 + Float(level) * 1.70
            let columns = max(2, Int(size.x / 1.7))
            let rows = max(2, Int(size.y / 1.7))
            for column in 0..<columns {
                let offset = ((Float(column) + 0.5) / Float(columns) - 0.5) * (size.x - 0.45)
                for side: Float in [-1, 1] {
                    let lit = (level + column * 3 + variant + (side < 0 ? 2 : 0)) % 5
                    let glass: UInt32 = lit == 0 ? 0xB8DDE9 : (lit == 1 ? 0x86AFBD : 0x63889E)
                    mesh.add([0.89, 0.77, 0.035], [x + offset, y, z + side * size.y / 2], glass, glow: true)
                }
            }
            for row in 0..<rows {
                let offset = ((Float(row) + 0.5) / Float(rows) - 0.5) * (size.y - 0.45)
                for side: Float in [-1, 1] {
                    let lit = (level * 2 + row + variant + (side < 0 ? 1 : 0)) % 7
                    let glass: UInt32 = lit == 0 ? 0xB8DDE9 : (lit == 1 ? 0x86AFBD : 0x63889E)
                    mesh.add([0.035, 0.77, 0.89], [x + side * size.x / 2, y, z + offset], glass, glow: true)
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
