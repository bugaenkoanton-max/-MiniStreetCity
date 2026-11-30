import GameCore
import RealityKit
import UIKit
import simd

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
        // Keep glass distinct from matte masonry and asphalt.
        if tint == 0x8FA7B0 || tint == 0x657D89 || tint == 0x465C68 {
            return SimpleMaterial(color: color(tint), roughness: 0.24, isMetallic: true)
        }
        return SimpleMaterial(color: color(tint), roughness: 0.88, isMetallic: false)
    }

    // Imported USDZ assets, kept separate from collision and game state.
    static func imported(_ name: String, height: Float, length: Float? = nil) -> Entity? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "usdz"),
              let model = try? Entity.load(contentsOf: url) else { return nil }
        let bounds = model.visualBounds(relativeTo: model)
        let size = bounds.extents
        guard size.y > 0.001, size.z > 0.001 else { return nil }
        let wrapper = Entity()
        wrapper.addChild(model)
        let factor = length.map { $0 / max(size.x, size.z) } ?? height / size.y
        if length != nil && size.x > size.z {
            model.orientation = simd_quatf(angle: .pi / 2, axis: [0,1,0])
        }
        let b = model.visualBounds(relativeTo: wrapper)
        model.position -= SIMD3<Float>(b.center.x, b.min.y, b.center.z)
        wrapper.scale = SIMD3<Float>(repeating: factor)
        return wrapper
    }

    private static var surfaceCache: [String: TextureResource] = [:]
    private static func surfaceTexture(_ name: String) -> TextureResource? {
        if let cached = surfaceCache[name] { return cached }
        guard let url = Bundle.main.url(forResource: name, withExtension: "jpg"),
              let texture = try? TextureResource.load(contentsOf: url) else { return nil }
        surfaceCache[name] = texture
        return texture
    }

    private static func citySurface(_ tint: UInt32, glow: Bool) -> any Material {
        let name: String
        switch tint {
        case 0x353A3E, 0x30363A, 0x3B3F42, 0x404345, 0x333638, 0x383B3D: name = "asphalt"
        case 0xAAA9A4, 0xC3C0B8, 0xA7A49B: name = "concrete"
        case 0xB6AAA0, 0xC4B9A2, 0xA98F84: name = "brick"
        case 0x8E999E, 0x9A9C92: name = "concrete"
        default: return material(tint, glow: glow)
        }
        guard !glow, let texture = surfaceTexture(name) else { return material(tint, glow: glow) }
        var pbr = PhysicallyBasedMaterial()
        pbr.baseColor = .init(tint: .white, texture: .init(texture))
        pbr.roughness = .init(floatLiteral: 0.85)
        return pbr
    }

    static func city(_ layout: CityLayout) -> Entity {
        let root = Entity()
        let mesh = CityMesh()
        let treeTemplate = imported("street-tree", height: 4.2)
        let edge = layout.halfExtent
        let width = layout.roadWidth
        let roadEnd = edge * 2

        mesh.add([roadEnd + 24, 0.24, roadEnd + 24], [0, -0.19, 0], 0x727F62)
        for center in layout.roadCenters {
            mesh.add([width, 0.06, roadEnd], [center, -0.034, 0], 0x353A3E)
            mesh.add([roadEnd, 0.06, width], [0, -0.039, center], 0x353A3E)
            addSidewalks(mesh, along: center, layout: layout)
            addRoadDetails(mesh, along: center, layout: layout)
            addRoadWear(mesh, along: center, layout: layout)
            for offset: Float in stride(from: -edge + 2, through: edge - 2, by: 3.0) {
                guard layout.roadCenters.allSatisfy({ abs($0 - offset) > width / 2 + 2 }) else {
                    continue
                }
                mesh.add([0.09, 0.018, 1.36], [center, 0.008, offset], 0xD4C69D)
                mesh.add([1.36, 0.018, 0.09], [offset, 0.008, center], 0xD4C69D)
            }
            for crossing in layout.roadCenters {
                let stripeOffset = width / 2 + 0.65
                for side: Float in [-1, 1] {
                    for index in -3...3 {
                        let offset = Float(index) * width / 9
                        mesh.add([0.46, 0.018, 1.25], [center + offset, 0.012, crossing + side * stripeOffset], 0xD6D6D0)
                        mesh.add([1.25, 0.018, 0.46], [center + side * stripeOffset, 0.012, crossing + offset], 0xD6D6D0)
                    }
                    addLamp(mesh, x: center + side * (width / 2 + 0.62), z: crossing + width / 2 + 1.5)
                    let tx = center + side * (width / 2 + 2.5)
                    let tz = crossing - width / 2 - 3.3
                    if let treeTemplate {
                        let tree = treeTemplate.clone(recursive: true)
                        tree.position = [tx, 0, tz]
                        tree.orientation = simd_quatf(angle: tx * 0.13 + tz * 0.07, axis: [0,1,0])
                        root.addChild(tree)
                    } else {
                        addTree(mesh, x: tx, z: tz)
                    }
                }
            }
        }

        let facades: [UInt32] = [0xB6AAA0, 0x8E999E, 0xC4B9A2, 0x9A9C92, 0xA98F84]
        let trim: [UInt32] = [0x80766E, 0x58646C, 0x928572, 0x686D65, 0x795F57]
        for lot in layout.buildings where !CityLandmarks.isLandmarkLot(lot.position) {
            let variant = lot.style % facades.count
            addBuilding(mesh, position: lot.position, size: lot.size, height: lot.height,
                        facade: facades[variant], trim: trim[variant], variant: variant)
        }
        for side: Float in [-1, 1] {
            mesh.add([roadEnd, 0.23, 0.31], [0, 0.11, side * edge], 0x50544A)
            mesh.add([0.31, 0.23, roadEnd], [side * edge, 0.11, 0], 0x50544A)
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
                mesh.add([1.72, 0.10, end - start], [sidewalk, 0.006, middle], 0xAAA9A4)
                mesh.add([end - start, 0.10, 1.72], [middle, 0.003, sidewalk], 0xAAA9A4)
                mesh.add([0.17, 0.10, end - start], [curb, 0.004, middle], 0xC3C0B8)
                mesh.add([end - start, 0.10, 0.17], [middle, 0.002, curb], 0xC3C0B8)
            }
        }
    }

    // Details stay in the existing material batches; no extra per-frame entities.
    private static func addRoadDetails(_ mesh: CityMesh, along center: Float, layout: CityLayout) {
        let half = layout.roadWidth / 2
        let edge = layout.halfExtent
        let limits = [-edge] + layout.roadCenters + [edge]
        for index in 0..<(limits.count - 1) {
            let start = limits[index] + (index == 0 ? 0.1 : half + 1.4)
            let end = limits[index + 1] - (index == limits.count - 2 ? 0.1 : half + 1.4)
            guard end > start else { continue }
            let span = end - start
            let mid = (start + end) / 2
            for side: Float in [-1, 1] {
                let shoulder = center + side * (half - 0.38)
                mesh.add([0.09, 0.012, span], [shoulder, 0.008, mid], 0xA6AAA7)
                mesh.add([span, 0.012, 0.09], [mid, 0.008, shoulder], 0xA6AAA7)
                let gutter = center + side * (half - 0.12)
                mesh.add([0.12, 0.009, span], [gutter, 0.005, mid], 0x252B2E)
                mesh.add([span, 0.009, 0.12], [mid, 0.005, gutter], 0x252B2E)
                let sidewalk = center + side * (half + 0.95)
                for offset: Float in stride(from: start + 0.5, to: end, by: 1.6) {
                    mesh.add([1.66, 0.008, 0.026], [sidewalk, 0.060, offset], 0x858582)
                    mesh.add([0.026, 0.008, 1.66], [offset, 0.060, sidewalk], 0x858582)
                }
                let track = center + side * half * 0.55
                mesh.add([0.58, 0.004, span], [track, 0.001, mid], 0x30363A)
                mesh.add([span, 0.004, 0.58], [mid, 0.001, track], 0x30363A)
            }
        }
    }

    // Subtle surface repairs and drains, batched with existing static geometry.
    private static func addRoadWear(_ mesh: CityMesh, along center: Float, layout: CityLayout) {
        let edge = layout.halfExtent
        let half = layout.roadWidth / 2
        let wear: [UInt32] = [0x3B3F42, 0x404345, 0x333638, 0x383B3D]
        for i in 0..<240 {
            let along = -edge + 1 + Float((i * 73 + 19) % 1000) / 1000 * (edge * 2 - 2)
            let across = (Float((i * 137 + 43) % 997) / 997 - 0.5) * (layout.roadWidth - 1.2)
            guard layout.roadCenters.allSatisfy({ abs($0 - along) > half + 2 }),
                  abs(across) > 0.4,
                  abs(abs(across) - half * 0.55) > 0.5 else { continue }
            let a = 0.12 + Float(i % 9) * 0.10
            let b = 0.09 + Float(i % 6) * 0.11
            mesh.add([a, 0.003, b], [center + across, 0.000, along], wear[i % wear.count])
            mesh.add([b, 0.003, a], [along, 0.000, center + across], wear[(i + 1) % wear.count])
        }
        for along: Float in stride(from: -edge + 8, through: edge - 8, by: 13) {
            guard layout.roadCenters.allSatisfy({ abs($0 - along) > half + 2 }) else { continue }
            let gutter = center + half - 0.55
            mesh.add([0.28, 0.006, 0.55], [gutter, 0.003, along], 0x25292B)
            for bar in -2...2 {
                mesh.add([0.25, 0.007, 0.025], [gutter, 0.007, along + Float(bar) * 0.085], 0x646565)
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
        mesh.add([size.x + 1.0, 0.11, size.y + 1.0], [x, 0.01, z], 0xA7A49B)
        mesh.add([size.x, height, size.y], [x, height * 0.5, z], facade)
        mesh.add([size.x + 0.19, 0.25, size.y + 0.19], [x, height - 0.04, z], trim)
        mesh.add([size.x * 0.39, 0.45, size.y * 0.4], [x, height + 0.30, z], 0x777D80)
        mesh.add([size.x + 0.07, 0.36, size.y + 0.07], [x, 0.20, z], trim)
        // Roof parapets add silhouette without changing collision footprints.
        for side: Float in [-1, 1] {
            mesh.add([size.x + 0.14, 0.36, 0.16], [x, height + 0.18, z + side * size.y / 2], trim)
            mesh.add([0.16, 0.36, size.y], [x + side * size.x / 2, height + 0.18, z], trim)
        }
        // Recessed-looking entrance, above the existing collision footprint.
        mesh.add([1.35, 2.15, 0.065], [x, 1.12, z - size.y / 2 - 0.05], 0x353D40)
        mesh.add([1.57, 0.13, 0.14], [x, 2.26, z - size.y / 2 - 0.08], trim)

        for level in 0..<max(1, Int((height - 0.7) / 1.7)) {
            let y = 1.25 + Float(level) * 1.70
            if level > 0 && (variant == 0 || variant == 2 || variant == 4) {
                mesh.add([size.x + 0.07, 0.075, size.y + 0.07], [x, y - 0.72, z], trim)
            }
            let columns = max(2, Int(size.x / 1.7))
            let rows = max(2, Int(size.y / 1.7))
            for column in 0..<columns {
                let offset = ((Float(column) + 0.5) / Float(columns) - 0.5) * (size.x - 0.45)
                for side: Float in [-1, 1] {
                    let lit = (level + column * 3 + variant + (side < 0 ? 2 : 0)) % 5
                    let glass: UInt32 = lit == 0 ? 0x8FA7B0 : (lit == 1 ? 0x657D89 : 0x465C68)
                    let wall = z + side * size.y / 2
                    mesh.add([1.02, 0.90, 0.045], [x + offset, y, wall + side * 0.024], trim)
                    mesh.add([0.86, 0.75, 0.025], [x + offset, y, wall + side * 0.052], glass)
                    mesh.add([0.045, 0.75, 0.035], [x + offset, y, wall + side * 0.065], trim)
                    mesh.add([1.08, 0.07, 0.13], [x + offset, y - 0.46, wall + side * 0.055], trim)
                }
            }
            for row in 0..<rows {
                let offset = ((Float(row) + 0.5) / Float(rows) - 0.5) * (size.y - 0.45)
                for side: Float in [-1, 1] {
                    let lit = (level * 2 + row + variant + (side < 0 ? 1 : 0)) % 7
                    let glass: UInt32 = lit == 0 ? 0x8FA7B0 : (lit == 1 ? 0x657D89 : 0x465C68)
                    let wall = x + side * size.x / 2
                    mesh.add([0.045, 0.90, 1.02], [wall + side * 0.024, y, z + offset], trim)
                    mesh.add([0.025, 0.75, 0.86], [wall + side * 0.052, y, z + offset], glass)
                    mesh.add([0.035, 0.75, 0.045], [wall + side * 0.065, y, z + offset], trim)
                    mesh.add([0.13, 0.07, 1.08], [wall + side * 0.055, y - 0.46, z + offset], trim)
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
            var uvs: [SIMD2<Float>] = []
            var indices: [UInt32] = []

            mutating func face(center: SIMD3<Float>, u: SIMD3<Float>, v: SIMD3<Float>, normal: SIMD3<Float>) {
                let start = UInt32(positions.count)
                positions += [center - u - v, center + u - v, center + u + v, center - u + v]
                normals += [normal, normal, normal, normal]
                for p in positions.suffix(4) {
                    if abs(normal.y) > 0.5 { uvs.append([p.x / 2, p.z / 2]) }
                    else if abs(normal.x) > 0.5 { uvs.append([p.z / 2, p.y / 2]) }
                    else { uvs.append([p.x / 2, p.y / 2]) }
                }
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
                descriptor.textureCoordinates = MeshBuffers.TextureCoordinates(geometry.uvs)
                descriptor.primitives = .triangles(geometry.indices)
                guard let resource = try? MeshResource.generate(from: [descriptor]) else { return nil }
                return ModelEntity(mesh: resource, materials: [CityArt.citySurface(surface.tint, glow: surface.glow)])
            }
        }
    }
}
