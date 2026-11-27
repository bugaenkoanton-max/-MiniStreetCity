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

        mesh.add([roadEnd + 18, 0.25, roadEnd + 18], [0, -0.17, 0], 0x26374E)
        for center in layout.roadCenters {
            mesh.add([width, 0.06, roadEnd], [center, -0.034, 0], 0x151F32)
            // The perpendicular strips have slightly different heights to avoid overlapping faces.
            mesh.add([roadEnd, 0.06, width], [0, -0.039, center], 0x151F32)
            for offset: Float in stride(from: -edge + 2, through: edge - 2, by: 3.0) {
                guard layout.roadCenters.allSatisfy({ abs($0 - offset) > width / 2 + 2 }) else {
                    continue
                }
                mesh.add([0.07, 0.018, 1.40], [center, 0.008, offset], 0xD9A668, glow: true)
                mesh.add([1.40, 0.018, 0.07], [offset, 0.008, center], 0xD9A668, glow: true)
            }
            for crossing in layout.roadCenters {
                for side: Float in [-1, 1] {
                    let stripeOffset = width / 2 + 0.65
                    for index in -3...3 {
                        let offset = Float(index) * width / 9
                        mesh.add([0.44, 0.018, 1.25], [center + offset, 0.012, crossing + side * stripeOffset], 0x7290A7, glow: true)
                        mesh.add([1.25, 0.018, 0.44], [center + side * stripeOffset, 0.012, crossing + offset], 0x7290A7, glow: true)
                    }
                    addLamp(mesh, x: center + side * (width / 2 + 0.45), z: crossing + width / 2 + 2.3)
                }
            }
        }

        let facades: [UInt32] = [0x34506C, 0x476481, 0x594A68, 0x2C5965, 0x785A62]
        let trim: [UInt32] = [0x4B7491, 0x79A1AA, 0x8B6376, 0x628F87, 0xA7766B]
        for lot in layout.buildings {
            let variant = lot.style % facades.count
            addBuilding(mesh, position: lot.position, size: lot.size, height: lot.height,
                        facade: facades[variant], trim: trim[variant], variant: variant)
        }
        for side: Float in [-1, 1] {
            mesh.add([roadEnd, 0.32, 0.33], [0, 0.16, side * edge], 0x455B72)
            mesh.add([0.33, 0.32, roadEnd], [side * edge, 0.16, 0], 0x455B72)
        }
        for entity in mesh.entities() {
            root.addChild(entity)
        }
        return root
    }

    private static func addLamp(_ mesh: CityMesh, x: Float, z: Float) {
        mesh.add([0.34, 0.18, 0.34], [x, 0.09, z], 0x425E76)
        mesh.add([0.10, 3.3, 0.10], [x, 1.65, z], 0x425E76)
        mesh.add([0.58, 0.12, 0.36], [x, 3.32, z], 0x425E76)
        mesh.add([0.48, 0.05, 0.26], [x, 3.24, z], 0xFFE2AA, glow: true)
    }

    private static func addBuilding(
        _ mesh: CityMesh, position: SIMD2<Float>, size: SIMD2<Float>, height: Float,
        facade: UInt32, trim: UInt32, variant: Int
    ) {
        let x = position.x
        let z = position.y
        mesh.add([size.x + 1.0, 0.11, size.y + 1.0], [x, 0.01, z], 0x4A627A)
        mesh.add([size.x, height, size.y], [x, height * 0.5, z], facade)
        mesh.add([size.x + 0.19, 0.25, size.y + 0.19], [x, height - 0.04, z], trim)
        mesh.add([size.x * 0.39, 0.45, size.y * 0.4], [x, height + 0.30, z], 0x26374E)

        for level in 0..<max(1, Int((height - 0.7) / 1.7)) {
            let y = 0.90 + Float(level) * 1.70
            let columns = max(2, Int(size.x / 1.7))
            let rows = max(2, Int(size.y / 1.7))
            for column in 0..<columns {
                let offset = ((Float(column) + 0.5) / Float(columns) - 0.5) * (size.x - 0.45)
                for side: Float in [-1, 1] {
                    let lit = (level + column * 3 + variant + (side < 0 ? 2 : 0)) % 5
                    let glass: UInt32 = lit == 0 ? 0xF4BC7E : (lit == 1 ? 0x61B9C4 : 0x24364D)
                    mesh.add([0.72, 0.71, 0.035], [x + offset, y, z + side * size.y / 2], glass, glow: true)
                }
            }
            for row in 0..<rows {
                let offset = ((Float(row) + 0.5) / Float(rows) - 0.5) * (size.y - 0.45)
                for side: Float in [-1, 1] {
                    let lit = (level * 2 + row + variant + (side < 0 ? 1 : 0)) % 7
                    let glass: UInt32 = lit == 0 ? 0xF4BC7E : (lit == 1 ? 0x61B9C4 : 0x24364D)
                    mesh.add([0.035, 0.71, 0.72], [x + side * size.x / 2, y, z + offset], glass, glow: true)
                }
            }
        }
        if variant == 1 || variant == 3 {
            mesh.add([size.x * 0.67, 0.12, 0.04], [x, 2.08, z - size.y / 2 - 0.04], 0x6CE6D3, glow: true)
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
