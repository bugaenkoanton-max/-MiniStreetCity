import GameCore
import Metal
import RealityKit
import UIKit
import simd

@MainActor
enum CityArt {
    // Immutable mesh resources are reusable by independent ModelEntities.
    // Bound the cache so effects cannot grow it indefinitely.
    private enum Primitive: Hashable {
        case box(SIMD3<Float>, Float?)
        case sphere(Float)
    }
    private static var primitiveCache: [Primitive: MeshResource] = [:]
    private static func mesh(_ key: Primitive) -> MeshResource {
        if let cached = primitiveCache[key] { return cached }
        let resource: MeshResource
        switch key {
        case let .box(size, radius):
            if let radius { resource = .generateBox(size: size, cornerRadius: radius) }
            else { resource = .generateBox(size: size) }
        case let .sphere(radius):
            resource = .generateSphere(radius: radius)
        }
        if primitiveCache.count < 160 { primitiveCache[key] = resource }
        return resource
    }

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
            mesh: mesh(.box(size,nil)),
            materials: [material(tint, glow: glow)]
        )
        shape.position = position
        return shape
    }

    static func roundedBox(
        _ size: SIMD3<Float>, at position: SIMD3<Float>, color tint: UInt32, radius: Float
    ) -> ModelEntity {
        let shape = ModelEntity(
            mesh: mesh(.box(size,radius)),
            materials: [material(tint)]
        )
        shape.position = position
        return shape
    }

    static func sphere(radius: Float, color tint: UInt32) -> ModelEntity {
        ModelEntity(mesh: mesh(.sphere(radius)), materials: [material(tint)])
    }

    static func groundMarker(radius: Float, color tint: UInt32) -> ModelEntity {
        let marker = ModelEntity(
            mesh: mesh(.sphere(radius)),
            materials: [material(tint, glow: true)]
        )
        marker.scale.y = 0.025
        return marker
    }

    private static func material(_ tint: UInt32, glow: Bool = false) -> any Material {
        if glow { return UnlitMaterial(color: color(tint)) }
        if [0x8FA7B0, 0x657D89, 0x465C68, 0x437C95, 0x6D9CB1, 0x8CB9CC, 0x567D91].contains(tint) {
            var glass = PhysicallyBasedMaterial()
            glass.baseColor = .init(tint: color(tint))
            glass.roughness = .init(floatLiteral: 0.29)
            glass.specular = .init(floatLiteral: 0.55)
            return glass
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

    private enum SurfaceTexture: String {
        case asphalt, concrete, brick

        var metersPerTile: Float { self == .concrete ? 2.71 : 3 }

        var roughness: Float {
            switch self {
            case .asphalt: return 0.92
            case .concrete: return 0.81
            case .brick: return 0.88
            }
        }

        init?(tint: UInt32) {
            switch tint {
            case 0x353A3E, 0x30363A, 0x3B3F42, 0x404345, 0x333638, 0x383B3D:
                self = .asphalt
            case 0xAAA9A4, 0xC3C0B8, 0xA7A49B, 0x8E999E, 0x9A9C92, 0xB7D9D5, 0xF3E8CF, 0xD8E5CD, 0xB7DEDB, 0xFFF0D6, 0xDFE8CF:
                self = .concrete
            case 0xB6AAA0, 0xC4B9A2, 0xA98F84, 0xE6C9A7, 0xF2D5BA, 0xF0D3B2, 0xF2C9BA:
                self = .brick
            default: return nil
            }
        }
    }

    private static let tiledSampler: MaterialParameters.Texture.Sampler = {
        let descriptor = MTLSamplerDescriptor()
        descriptor.sAddressMode = .repeat
        descriptor.tAddressMode = .repeat
        descriptor.minFilter = .linear
        descriptor.magFilter = .linear
        descriptor.mipFilter = .linear
        descriptor.maxAnisotropy = 4
        return .init(descriptor)
    }()

    private static var surfaceCache: [String: MaterialParameters.Texture] = [:]
    private static var cityMaterialCache: [UInt32: PhysicallyBasedMaterial] = [:]
    private static let coastalFacades: [UInt32] = [0xF0D3B2,0xB7DEDB,0xFFF0D6,0xDFE8CF,0xF2C9BA]
    private static let coastalTrim: [UInt32] = [0xB88A65, 0x457F83, 0xC5A76C, 0x6A9476, 0xC17D71]
    // Reports mapped palette materials with loaded color and normal resources,
    // not a measurement of how the resulting pixels look.
    static var texturedFacadePaletteCount: Int {
        coastalFacades.filter { tint in
            guard let surface = SurfaceTexture(tint:tint) else { return false }
            return cityMaterialCache[tint] != nil &&
                surfaceCache[surface.rawValue] != nil &&
                surfaceCache[surface.rawValue+"-normal"] != nil
        }.count
    }
    private static func surfaceTexture(
        _ name: String, semantic: TextureResource.Semantic
    ) -> MaterialParameters.Texture? {
        if let cached = surfaceCache[name] { return cached }
        guard let url = Bundle.main.url(forResource: name, withExtension: "jpg"),
              let resource = try? TextureResource.load(
                  contentsOf: url, withName: name, options: .init(semantic: semantic)
              ) else { return nil }
        let texture = MaterialParameters.Texture(resource, sampler: tiledSampler)
        surfaceCache[name] = texture
        return texture
    }

    private static func citySurface(_ tint: UInt32, glow: Bool) -> any Material {
        if !glow, let cached = cityMaterialCache[tint] { return cached }
        guard !glow, let surface = SurfaceTexture(tint: tint),
              let texture = surfaceTexture(surface.rawValue, semantic: .color) else {
            return material(tint, glow: glow)
        }

        // The repaired lanes and darker wheel tracks keep the same continuous grain.
        let modulation: UIColor
        switch tint {
        case 0x30363A: modulation = color(0xECECEC)
        case 0x333638, 0x383B3D: modulation = color(0xE8E8E8)
        case 0x3B3F42, 0x404345: modulation = color(0xF6F6F6)
        case 0x8E999E: modulation = color(0xD9E5ED)
        case 0x9A9C92: modulation = color(0xEBECD8)
        case 0xB6AAA0: modulation = color(0xE8DDD1)
        case 0xA98F84: modulation = color(0xD3C6BE)
        case 0xE6C9A7: modulation = color(0xFFE7CB)
        case 0xF2D5BA: modulation = color(0xFFE4D6)
        case 0xB7D9D5: modulation = color(0xBFECE4)
        case 0xF3E8CF: modulation = color(0xFFF3D7)
        case 0xD8E5CD: modulation = color(0xDDF2D5)
        case 0xF0D3B2: modulation = color(0xFFEBCD)
        case 0xB7DEDB: modulation = color(0xBFEDE8)
        case 0xFFF0D6: modulation = color(0xFFF5DF)
        case 0xDFE8CF: modulation = color(0xE5F2D9)
        case 0xF2C9BA: modulation = color(0xFFE1D4)
        default: modulation = .white
        }
        var pbr = PhysicallyBasedMaterial()
        pbr.baseColor = .init(tint: modulation, texture: texture)
        pbr.roughness = .init(floatLiteral: surface.roughness)
        if let normal = surfaceTexture(surface.rawValue + "-normal", semantic: .normal) {
            pbr.normal = .init(texture: normal)
            cityMaterialCache[tint] = pbr
        }
        return pbr
    }

    static func city(_ layout: CityLayout) -> Entity {
        let root = Entity()
        let mesh = CityMesh()
        let treeTemplate = imported("street-tree", height: 5.1)
        let planting = Entity()
        planting.name = "city-landscaping"
        let foliageMesh = CityMesh()
        let edge = layout.halfExtent
        let width = layout.roadWidth
        let roadEnd = edge * 2

        mesh.add([roadEnd + 24, 0.24, roadEnd + 24], [0, -0.19, 0], 0x849C63)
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
                mesh.addPavement([0.09, 1.36], [center, 0.017, offset], 0xD4C69D)
                mesh.addPavement([1.36, 0.09], [offset, 0.017, center], 0xD4C69D)
            }
            for crossing in layout.roadCenters {
                let stripeOffset = width / 2 + 0.65
                for side: Float in [-1, 1] {
                    for index in -3...3 {
                        let offset = Float(index) * width / 9
                        mesh.addPavement([0.46, 1.25], [center + offset, 0.021, crossing + side * stripeOffset], 0xD6D6D0)
                        mesh.addPavement([1.25, 0.46], [center + side * stripeOffset, 0.021, crossing + offset], 0xD6D6D0)
                    }
                    // Stop bars before the crossing, on the approaching right-hand lanes.
                    let stop = width / 2 + 1.52
                    mesh.addPavement([width / 2 - 0.48, 0.24],
                        [center + side * width / 4, 0.023, crossing + side * stop], 0xE3E1D7)
                    mesh.addPavement([0.24, width / 2 - 0.48],
                        [center + side * stop, 0.023, crossing - side * width / 4], 0xE3E1D7)
                    addLamp(mesh, x: center + side * (width / 2 + 0.62), z: crossing + width / 2 + 1.5)
                    let tx = center + side * (width / 2 + 2.5)
                    let tz = crossing - width / 2 - 3.3
                    if let treeTemplate {
                        // Low planting stays within the existing palm bed.
                        mesh.add([1.45, 0.07, 1.45], [tx, -0.035, tz], 0x746648)
                        mesh.addPavement([1.22, 1.22], [tx, 0.006, tz], 0x729452)
                        for side: Float in [-1, 1] {
                            mesh.addPavement([0.29, 0.42], [tx + side * 0.42, 0.009, tz], 0xA6BB73)
                        }
                        let tree = treeTemplate.clone(recursive: true)
                        tree.position = [tx, 0, tz]
                        let variation = tx * 0.13 + tz * 0.07
                        tree.orientation = simd_quatf(angle: variation, axis: [0, 1, 0])
                        let spread = 1 + 0.12 * cos(variation * 1.7)
                        let stature = 1 + 0.20 * sin(variation)
                        tree.scale *= SIMD3<Float>(spread, stature, spread)
                        planting.addChild(tree)
                        addPlanterFoliage(foliageMesh, x: tx, z: tz, variation: variation)
                        // Low flowers inside the existing bed, never in the sidewalk route.
                        addPlanterFlowers(foliageMesh, x: tx, z: tz, variation: variation)
                    } else {
                        addTree(mesh, x: tx, z: tz)
                    }
                }
            }
        }

        for entity in foliageMesh.entities() { planting.addChild(entity) }
        root.addChild(planting)

        // Coastal Art Deco, warm plaster, muted coral and sea-glass accents.
        let facades = coastalFacades
        let trim = coastalTrim
        for (index, lot) in layout.buildings.enumerated() where lot.landmark == nil {
            let variant = lot.style % facades.count
            let buildingMesh = CityMesh()
            addBuilding(buildingMesh, position: lot.position, size: lot.size, height: lot.height,
                        facade: facades[variant], trim: trim[variant], variant: variant)
            let building = Entity()
            building.name = "mission-building-\(index)"
            let detailed = Entity()
            detailed.name = "city-near-\(index)"
            for entity in buildingMesh.entities() { detailed.addChild(entity) }
            let simplified = Entity()
            simplified.name = "city-far-\(index)"
            let distantMesh = CityMesh()
            addDistantBuilding(distantMesh, position: lot.position, size: lot.size,
                               height: lot.height, facade: facades[variant], trim: trim[variant], variant: variant)
            for entity in distantMesh.entities() { simplified.addChild(entity) }
            simplified.isEnabled = false
            building.addChild(detailed)
            building.addChild(simplified)
            root.addChild(building)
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
                mesh.addPavement([0.09, span], [shoulder, 0.014, mid], 0xA6AAA7)
                mesh.addPavement([span, 0.09], [mid, 0.014, shoulder], 0xA6AAA7)
                let gutter = center + side * (half - 0.12)
                mesh.addPavement([0.12, span], [gutter, 0.010, mid], 0x252B2E)
                mesh.addPavement([span, 0.12], [mid, 0.010, gutter], 0x252B2E)
                let sidewalk = center + side * (half + 0.95)
                for offset: Float in stride(from: start + 0.5, to: end, by: 1.6) {
                    mesh.addPavement([1.66, 0.026], [sidewalk, 0.061, offset], 0x858582)
                    mesh.addPavement([0.026, 1.66], [offset, 0.061, sidewalk], 0x858582)
                }
                // Subtle contrasting paving edge; flush with the sidewalk.
                let pavingEdge = center + side * (half + 1.68)
                mesh.addPavement([0.19, span], [pavingEdge, 0.062, mid], 0xC7B9A0)
                mesh.addPavement([span, 0.19], [mid, 0.060, pavingEdge], 0xC7B9A0)
                let track = center + side * half * 0.55
                mesh.addPavement([0.58, span], [track, 0.003, mid], 0x30363A)
                mesh.addPavement([span, 0.58], [mid, 0.003, track], 0x30363A)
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
            mesh.addPavement([a, b], [center + across, 0.002, along], wear[i % wear.count])
            mesh.addPavement([b, a], [along, 0.001, center + across], wear[(i + 1) % wear.count])
        }
        for along: Float in stride(from: -edge + 8, through: edge - 8, by: 13) {
            guard layout.roadCenters.allSatisfy({ abs($0 - along) > half + 2 }) else { continue }
            let gutter = center + half - 0.55
            mesh.add([0.28, 0.006, 0.55], [gutter, 0.003, along], 0x25292B)
            mesh.add([0.55, 0.006, 0.28], [along, 0.003, gutter], 0x25292B)
            for bar in -2...2 {
                mesh.add([0.25, 0.007, 0.025], [gutter, 0.007, along + Float(bar) * 0.085], 0x646565)
                mesh.add([0.025, 0.007, 0.25], [along + Float(bar) * 0.085, 0.007, gutter], 0x646565)
            }
        }
    }

    private static func addLamp(_ mesh: CityMesh, x: Float, z: Float) {
        mesh.add([0.24, 0.16, 0.24], [x, 0.13, z], 0x657F84)
        mesh.add([0.08, 3.1, 0.08], [x, 1.59, z], 0x52727C)
        mesh.add([0.50, 0.11, 0.22], [x - 0.15, 3.16, z], 0x52727C)
        mesh.add([0.25, 0.05, 0.15], [x - 0.3, 3.09, z], 0xFFF1BD, glow: true)
    }

    // Original low ornamental plants within the existing 1.45-metre palm beds.
    // Curved leaf geometry is batched across the city rather than separate entities.
    private static func addPlanterFoliage(_ mesh: CityMesh, x: Float, z: Float, variation: Float) {
        let palette: [UInt32] = [0x416B3F, 0x638A4D, 0x78984D]
        for cluster in 0..<4 {
            let angle = variation + Float(cluster) * .pi / 2
            let base = SIMD3<Float>(x + 0.43 * cos(angle), 0.035, z + 0.43 * sin(angle))
            for index in 0..<7 {
                let azimuth = angle + Float(index) * 2.39996
                let direction = SIMD3<Float>(cos(azimuth), 0, sin(azimuth))
                let cross = SIMD3<Float>(-direction.z, 0, direction.x)
                let length: Float = 0.13 + 0.025 * Float(index % 4)
                let height: Float = 0.19 + 0.04 * Float((cluster + index) % 3)
                let center = base + direction * (length * 0.44) + [0, height * 0.75, 0]
                let tip = base + direction * length + [0, height, 0]
                let left = center + cross * 0.041
                let right = center - cross * 0.041
                let ridge = center + [0, 0.018, 0]
                let tint = palette[(cluster + index) % palette.count]
                mesh.addTriangle(base, left, ridge, color: tint, twoSided: true)
                mesh.addTriangle(left, tip, ridge, color: tint, twoSided: true)
                mesh.addTriangle(base, ridge, right, color: tint, twoSided: true)
                mesh.addTriangle(ridge, tip, right, color: tint, twoSided: true)
            }
        }
    }

    // Small two-sided petal quads in the same three city-wide color batches.
    // No separate plant entities, no new solid geometry on navigation paths.
    private static func addPlanterFlowers(_ mesh: CityMesh, x: Float, z: Float, variation: Float) {
        let palette: [UInt32] = [0xD96E62, 0xF2D29A, 0xF2E5D9]
        for cluster in 0..<3 {
            let angle = variation + Float(cluster) * 2.39996
            let center = SIMD3<Float>(x + cos(angle)*0.48, 0.23 + Float(cluster%2)*0.055,
                                      z + sin(angle)*0.48)
            for petal in 0..<5 {
                let a = Float(petal)*2*Float.pi/5 + angle
                let d = SIMD3<Float>(cos(a),0,sin(a))
                let side = SIMD3<Float>(-d.z,0,d.x)
                let tip = center + d*0.063 + [0,0.023,0]
                let left = center+d*0.032+side*0.024
                let right = center+d*0.032-side*0.024
                let tint = palette[cluster]
                mesh.addTriangle(center,left,tip,color:tint,twoSided:true)
                mesh.addTriangle(center,tip,right,color:tint,twoSided:true)
            }
        }
    }

    private static func addTree(_ mesh: CityMesh, x: Float, z: Float) {
        mesh.add([1.55, 0.09, 1.55], [x, 0.02, z], 0x555D40)
        mesh.add([0.20, 2.45, 0.20], [x, 1.20, z], 0x64523D)
        mesh.add([1.35, 1.09, 1.15], [x, 2.45, z], 0x405735)
        mesh.add([1.78, 0.79, 1.45], [x, 2.99, z], 0x4C6038)
        mesh.add([1.04, 0.42, 0.98], [x + 0.12, 3.52, z], 0x5A6940)
    }

    // Preserve the same footprint and roof silhouette in both levels of detail.
    // Distant buildings keep matching window openings as simple batched quads,
    // without separate frames, mullions or sill boxes.
    private static func addDistantBuilding(
        _ mesh: CityMesh, position: SIMD2<Float>, size: SIMD2<Float>, height: Float,
        facade: UInt32, trim: UInt32, variant: Int
    ) {
        let x = position.x, z = position.y
        mesh.add([size.x, height, size.y], [x, height * 0.5, z], facade)
        mesh.add([size.x + 0.19, 0.25, size.y + 0.19], [x, height - 0.04, z], trim)
        let roofOffset = Float(variant - 2) * size.x * 0.07
        mesh.add([size.x * 0.37, 0.99, size.y * 0.31], [x + roofOffset, height + 0.49, z], trim)
        let modern = variant == 1 || variant == 3
        let floorHeight: Float = modern ? 3.05 : 2.75
        let floorCount = max(1, Int((height - 2.65) / floorHeight) + 1)
        let windowWidth: Float = modern ? 1.48 : 1.04
        let windowHeight: Float = modern ? 1.53 : 1.32
        let spacing: Float = modern ? 2.75 : 2.33
        let columns = max(2, Int(size.x / spacing))
        let rows = max(2, Int(size.y / spacing))
        for level in 0..<floorCount {
            let y = 1.65 + Float(level) * floorHeight
            for column in 0..<columns {
                let offset = ((Float(column) + 0.5) / Float(columns) - 0.5) * (size.x - 0.45)
                for side: Float in [-1, 1] {
                    let storefront = level == 0 && (variant == 0 || variant == 2 || variant == 4)
                    let openingWidth = storefront ? windowWidth + 0.60 : windowWidth
                    let openingHeight = storefront ? windowHeight + 0.24 : windowHeight
                    if level == 0 && side < 0 && abs(offset) < 0.9 + openingWidth / 2 { continue }
                    mesh.addPanel([openingWidth + 0.08, openingHeight + 0.08],
                                  [x + offset, y, z + side * (size.y / 2 + 0.04)],
                                  facing: [0,0,side], color: 0x567D91)
                }
            }
            for row in 0..<rows {
                let offset = ((Float(row) + 0.5) / Float(rows) - 0.5) * (size.y - 0.45)
                for side: Float in [-1, 1] {
                    mesh.addPanel([windowWidth + 0.08, windowHeight + 0.08],
                                  [x + side * (size.x / 2 + 0.04), y, z + offset],
                                  facing: [side,0,0], color: 0x567D91)
                }
            }
        }
        mesh.addPanel([1.37, 2.14], [x, 1.21, z - size.y / 2 - 0.04],
                      facing: [0,0,-1], color: 0x567D91)
    }

    /// Rebuild one band from the intact recipe with its original world-space UVs.
    static func collapseSection(lot: BuildingLot, building: Entity, level: Int) -> Entity {
        let geometry = Entity()
        if lot.landmark != nil {
            for child in building.children {
                let center = child.visualBounds(relativeTo: building).center
                let canopy = center.z > lot.size.x / 2 + 0.4 && center.y > 1.8
                let band = canopy ? 1 : (center.y > 2.98 ? 2 : 0)
                if band == level { geometry.addChild(child.clone(recursive: true)) }
            }
        } else {
            let cut = lot.height / 3
            let limits: [Float] = [-1, cut, 2 * cut, lot.height + 2]
            let mesh = CityMesh(range: limits[level]...limits[level + 1])
            let variant = lot.style % coastalFacades.count
            addBuilding(mesh, position: lot.position, size: lot.size, height: lot.height,
                        facade: coastalFacades[variant], trim: coastalTrim[variant], variant: variant)
            for surface in mesh.entities() { geometry.addChild(surface) }
        }
        let pivot = geometry.visualBounds(relativeTo: geometry).center
        let part = Entity()
        part.position = lot.landmark == nil ? pivot : building.position + building.orientation.act(pivot)
        if lot.landmark != nil { part.orientation = building.orientation }
        geometry.position = -pivot
        part.addChild(geometry)
        return part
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
        let roofOffset = Float(variant - 2) * size.x * 0.07
        mesh.add([size.x * 0.37, 0.89, size.y * 0.31], [x + roofOffset, height + 0.44, z], 0x777D80)
        mesh.add([size.x * 0.38, 0.10, size.y * 0.32], [x + roofOffset, height + 0.90, z], trim)
        mesh.add([size.x + 0.07, 0.36, size.y + 0.07], [x, 0.20, z], trim)
        // Roof parapets add silhouette without changing collision footprints.
        for side: Float in [-1, 1] {
            mesh.add([size.x + 0.14, 0.36, 0.16], [x, height + 0.18, z + side * size.y / 2], trim)
            mesh.add([0.16, 0.36, size.y], [x + side * size.x / 2, height + 0.18, z], trim)
        }
        // Art Deco horizontal bands and shallow pilasters stay within the
        // existing facade trim envelope; no new navigational obstacles.
        if variant == 0 || variant == 2 || variant == 4 {
            let bandY = max(3.1, height - 0.70)
            for side: Float in [-1, 1] {
                mesh.addPanel([size.x * 0.94, 0.20], [x, bandY, z + side * (size.y / 2 + 0.045)],
                              facing: [0,0,side], color: trim)
                mesh.addPanel([size.y * 0.94, 0.20], [x + side * (size.x / 2 + 0.045), bandY, z],
                              facing: [side,0,0], color: trim)
                for corner: Float in [-1, 1] {
                    mesh.addPanel([0.22, height - 0.8],
                        [x + corner * (size.x / 2 - 0.32), height / 2, z + side * (size.y / 2 + 0.04)],
                        facing: [0,0,side], color: trim)
                }
            }
        }
        let entrance = z - size.y / 2
        mesh.add([1.72, 2.33, 0.075], [x, 1.26, entrance - 0.049], trim)
        mesh.add([1.37, 2.14, 0.065], [x, 1.21, entrance - 0.07], 0x465C68)
        mesh.add([0.055, 2.14, 0.04], [x, 1.21, entrance - 0.112], trim)
        mesh.add([1.92, 0.13, 0.42], [x, 2.51, entrance - 0.14], trim)

        let modern = variant == 1 || variant == 3
        let floorHeight: Float = modern ? 3.05 : 2.75
        let firstWindowY: Float = 1.65
        let floorCount = max(1, Int((height - firstWindowY - 1) / floorHeight) + 1)
        let windowWidth: Float = modern ? 1.48 : 1.04
        let windowHeight: Float = modern ? 1.53 : 1.32
        let windowSpacing: Float = modern ? 2.75 : 2.33
        let columns = max(2, Int(size.x / windowSpacing))
        let rows = max(2, Int(size.y / windowSpacing))
        for level in 0..<floorCount {
            let y = firstWindowY + Float(level) * floorHeight
            if level > 0 && !modern {
                mesh.add([size.x + 0.07, 0.11, size.y + 0.07], [x, y - 1.13, z], trim)
            }
            for column in 0..<columns {
                let offset = ((Float(column) + 0.5) / Float(columns) - 0.5) * (size.x - 0.45)
                for side: Float in [-1, 1] {
                    let storefront = level == 0 && (variant == 0 || variant == 2 || variant == 4)
                    let openingWidth = storefront ? windowWidth + 0.60 : windowWidth
                    let openingHeight = storefront ? windowHeight + 0.24 : windowHeight
                    if level == 0 && side < 0 && abs(offset) < 0.9 + openingWidth / 2 { continue }
                    let lit = (level + column * 3 + variant + (side < 0 ? 2 : 0)) % 5
                    let glass: UInt32 = lit == 0 ? 0x8CB9CC : (lit == 1 ? 0x657D89 : 0x567D91)
                    let wall = SIMD3<Float>(x + offset, y, z + side * size.y / 2)
                    let normal = SIMD3<Float>(0, 0, side)
                    addWindow(mesh, at: wall, facing: normal,
                              size: [openingWidth, openingHeight], trim: trim, glass: glass)
                    if storefront {
                        mesh.addPanel([openingWidth + 0.18, 0.18],
                            wall + normal * 0.052 + [0, openingHeight / 2 + 0.24, 0],
                            facing: normal, color: trim)
                    }
                }
            }
            for row in 0..<rows {
                let offset = ((Float(row) + 0.5) / Float(rows) - 0.5) * (size.y - 0.45)
                for side: Float in [-1, 1] {
                    let lit = (level * 2 + row + variant + (side < 0 ? 1 : 0)) % 7
                    let glass: UInt32 = lit == 0 ? 0x8CB9CC : (lit == 1 ? 0x657D89 : 0x567D91)
                    addWindow(mesh, at: [x + side * size.x / 2, y, z + offset], facing: [side, 0, 0],
                              size: [windowWidth, windowHeight], trim: trim, glass: glass)
                }
            }
        }
        if modern {
            mesh.add([size.x * 0.88, 0.16, 0.19], [x, 2.91, entrance - 0.06], trim)
        }
    }

    private static func addWindow(
        _ mesh: CityMesh, at wall: SIMD3<Float>, facing normal: SIMD3<Float>,
        size: SIMD2<Float>, trim: UInt32, glass: UInt32
    ) {
        mesh.addPanel(size + [0.16, 0.16], wall + normal * 0.032, facing: normal, color: trim)
        mesh.addPanel(size, wall + normal * 0.041, facing: normal, color: glass)
        mesh.addPanel([0.045, size.y], wall + normal * 0.048, facing: normal, color: trim)
        let sillWidth = size.x + 0.20
        let sillSize: SIMD3<Float> = normal.x == 0 ? [sillWidth, 0.075, 0.17] : [0.17, 0.075, sillWidth]
        mesh.add(sillSize, wall + normal * 0.075 - [0, size.y / 2 + 0.078, 0], trim)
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
                    let plane: SIMD2<Float>
                    if abs(normal.y) > 0.5 { plane = [p.x, p.z] }
                    else if abs(normal.x) > 0.5 { plane = [p.z, p.y] }
                    else { plane = [p.x, p.y] }
                    uvs.append(plane)
                }
                indices += [start, start + 1, start + 2, start, start + 2, start + 3]
            }

            mutating func triangle(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, twoSided: Bool) {
                let cross = simd_cross(b - a, c - a)
                guard simd_length_squared(cross) > 0.000000001 else { return }
                let n = simd_normalize(cross)
                let start = UInt32(positions.count)
                positions += [a, b, c]
                normals += [n, n, n]
                uvs += [[0,0], [0,1], [1,1]]
                indices += [start, start + 1, start + 2]
                if twoSided {
                    positions += [a, c, b]
                    normals += [-n, -n, -n]
                    uvs += [[0,0], [1,1], [0,1]]
                    indices += [start + 3, start + 4, start + 5]
                }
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
        private let range: ClosedRange<Float>?

        init(range: ClosedRange<Float>? = nil) { self.range = range }


        func add(_ size: SIMD3<Float>, _ center: SIMD3<Float>, _ tint: UInt32, glow: Bool = false) {
            var size = size, center = center
            if let range {
                guard let span = DestructionVisualPolicy.clippedHeight(center: center.y, height: size.y, to: range)
                else { return }
                size.y = span.upperBound - span.lowerBound
                center.y = (span.upperBound + span.lowerBound) / 2
            }
            batches[Surface(tint: tint, glow: glow), default: Geometry()].box(size: size, center: center)
        }

        func addPavement(_ size: SIMD2<Float>, _ center: SIMD3<Float>, _ tint: UInt32) {
            batches[Surface(tint: tint, glow: false), default: Geometry()].face(
                center: center, u: [0, 0, size.y / 2], v: [size.x / 2, 0, 0], normal: [0, 1, 0]
            )
        }

        func addTriangle(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, color: UInt32, twoSided: Bool) {
            batches[Surface(tint: color, glow: false), default: Geometry()].triangle(a, b, c, twoSided: twoSided)
        }

        func addPanel(_ size: SIMD2<Float>, _ center: SIMD3<Float>, facing: SIMD3<Float>, color: UInt32) {
            var size = size, center = center
            if let range {
                guard let span = DestructionVisualPolicy.clippedHeight(center: center.y, height: size.y, to: range)
                else { return }
                size.y = span.upperBound - span.lowerBound
                center.y = (span.upperBound + span.lowerBound) / 2
            }
            let right = SIMD3<Float>(facing.z, 0, -facing.x)
            batches[Surface(tint: color, glow: false), default: Geometry()].face(
                center: center, u: right * (size.x / 2), v: [0, size.y / 2, 0], normal: facing
            )
        }

        @MainActor
        func entities() -> [ModelEntity] {
            batches.compactMap { surface, geometry in
                var descriptor = MeshDescriptor()
                descriptor.positions = MeshBuffers.Positions(geometry.positions)
                descriptor.normals = MeshBuffers.Normals(geometry.normals)
                let tileWidth = SurfaceTexture(tint: surface.tint)?.metersPerTile ?? 1
                descriptor.textureCoordinates = MeshBuffers.TextureCoordinates(geometry.uvs.map { $0 / tileWidth })
                descriptor.primitives = .triangles(geometry.indices)
                guard let resource = try? MeshResource.generate(from: [descriptor]) else { return nil }
                return ModelEntity(mesh: resource, materials: [CityArt.citySurface(surface.tint, glow: surface.glow)])
            }
        }
    }
}
