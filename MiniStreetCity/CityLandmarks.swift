import GameCore
import RealityKit
import UIKit
import simd

@MainActor
enum CityLandmarks {
    private static let shopLot = SIMD2<Float>(21, 21)
    private static let stationLot = SIMD2<Float>(-22, 20)

    static func isLandmarkLot(_ position: SIMD2<Float>) -> Bool {
        position == shopLot || position == stationLot
    }

    static func make() -> Entity {
        let landmarks = Entity()
        for lot in CityLayout.downtown.buildings where isLandmarkLot(lot.position) {
            let building = Entity()
            building.position = [lot.position.x, 0, lot.position.y]
            let isShop = lot.position == shopLot
            building.orientation = simd_quatf(angle: isShop ? -.pi / 2 : .pi / 2, axis: [0, 1, 0])
            if isShop {
                buildShop(in: building, frontage: lot.size.y, depth: lot.size.x)
            } else {
                buildStation(in: building, frontage: lot.size.y, depth: lot.size.x)
            }
            landmarks.addChild(building)
        }
        return landmarks
    }

    private static func buildShop(in root: Entity, frontage: Float, depth: Float) {
        let face = depth / 2
        let doorway: Float = -4
        let yellow: UInt32 = 0xFFCF39
        let red: UInt32 = 0xC72C30
        let cream: UInt32 = 0xF7E8C6
        let glass: UInt32 = 0x437C95

        root.addChild(CityArt.box([frontage, 3.85, depth], at: [0, 1.925, 0], color: cream))
        root.addChild(CityArt.box([frontage + 0.24, 0.26, depth + 0.24], at: [0, 3.81, 0], color: red))
        root.addChild(CityArt.box([frontage - 1.10, 0.16, depth - 1.10], at: [0, 3.95, 0], color: 0xE9D3A9))
        root.addChild(CityArt.box([frontage, 0.67, 0.24], at: [0, 3.30, face], color: yellow, glow: true))
        root.addChild(CityArt.box([6.75, 0.91, 0.12], at: [doorway + 1.2, 3.29, face + 0.14],
                                  color: 0xFFE271, glow: true))
        addText("LIPTON", in: root, at: [doorway + 1.2, 3.29, face + 0.23],
                size: [4.9, 0.66], tint: red)
        addText("МАГАЗИН", in: root, at: [5.35, 3.28, face + 0.15], size: [4.05, 0.34], tint: 0x602E26)

        let canopyDepth: Float = 1.55
        for stripe in 0..<16 {
            let x = -frontage / 2 + (Float(stripe) + 0.5) * (frontage / 16)
            let tint = stripe.isMultiple(of: 2) ? yellow : cream
            root.addChild(CityArt.box([frontage / 16, 0.15, canopyDepth], at: [x, 2.72, face + canopyDepth / 2],
                                      color: tint, glow: true))
            root.addChild(CityArt.box([frontage / 16, 0.18, 0.07],
                                      at: [x, 2.61, face + canopyDepth - 0.04], color: tint, glow: true))
        }

        root.addChild(CityArt.box([2.17, 2.35, 0.17], at: [doorway, 1.175, face], color: 0xA4443B))
        root.addChild(CityArt.box([1.94, 2.17, 0.11], at: [doorway, 1.105, face + 0.09], color: glass, glow: true))
        root.addChild(CityArt.box([0.06, 2.20, 0.11], at: [doorway, 1.10, face + 0.14], color: cream))
        for offset: Float in [-0.13, 0.13] {
            root.addChild(CityArt.box([0.05, 0.27, 0.07],
                                      at: [doorway + offset, 1.13, face + 0.20], color: 0xF5DB8F, glow: true))
        }

        for x: Float in [-7.2, -0.9, 2.45, 5.8] {
            root.addChild(CityArt.box([2.82, 1.72, 0.18], at: [x, 1.53, face], color: 0xA6493D))
            root.addChild(CityArt.box([2.63, 1.54, 0.11], at: [x, 1.53, face + 0.09], color: glass, glow: true))
            root.addChild(CityArt.box([2.70, 0.10, 0.22], at: [x, 0.70, face + 0.08], color: cream, glow: true))
            for offset: Float in [-0.62, -0.31, 0, 0.31, 0.62] {
                root.addChild(CityArt.box([0.17, 0.27, 0.04], at: [x + offset, 0.94, face + 0.148],
                                          color: yellow, glow: true))
                root.addChild(CityArt.box([0.15, 0.055, 0.044], at: [x + offset, 0.93, face + 0.15],
                                          color: red, glow: true))
            }
        }

        root.addChild(CityArt.box([frontage + 0.55, 0.065, 2.48], at: [0, 0.027, face + 1.03],
                                  color: 0xD6C0A3, glow: true))
        root.addChild(CityArt.box([2.65, 0.008, 1.13], at: [doorway, 0.066, face + 0.68],
                                  color: 0xECBA55, glow: true))
    }

    private static func buildStation(in root: Entity, frontage: Float, depth: Float) {
        let face = depth / 2
        let teal: UInt32 = 0x107F79
        let orange: UInt32 = 0xE7853E
        let cream: UInt32 = 0xEEF5DD

        root.addChild(CityArt.box([frontage, 3.2, depth], at: [0, 1.6, 0], color: cream))
        root.addChild(CityArt.box([frontage + 0.2, 0.34, depth + 0.23],
                                  at: [0, 3.08, 0], color: teal))
        root.addChild(CityArt.box([frontage, 0.20, 0.15], at: [0, 0.23, face], color: teal))
        root.addChild(CityArt.box([frontage, 0.06, 5.60], at: [0, 0.023, face + 2.67],
                                  color: 0xB8BAB1, glow: true))

        let canopyWidth = frontage - 1.2
        let canopyFront = face + 5.50
        root.addChild(CityArt.box([canopyWidth, 0.33, 5.82], at: [0, 3.37, face + 2.61],
                                  color: cream))
        root.addChild(CityArt.box([canopyWidth + 0.10, 0.54, 0.13], at: [0, 3.41, canopyFront],
                                  color: teal, glow: true))
        root.addChild(CityArt.box([canopyWidth + 0.13, 0.087, 0.16], at: [0, 3.16, canopyFront],
                                  color: orange, glow: true))
        root.addChild(CityArt.box([5.15, 1.11, 0.16], at: [-4.2, 4.02, canopyFront],
                                  color: teal, glow: true))
        addText("АЗС", in: root, at: [-4.2, 4.02, canopyFront + 0.13], size: [3.0, 0.67], tint: 0xFFFFFF)

        for side: Float in [-1, 1] {
            let x = side * (canopyWidth / 2 - 0.45)
            root.addChild(CityArt.box([0.28, 3.23, 0.29], at: [x, 1.61, face + 4.30], color: teal))
            root.addChild(CityArt.box([0.49, 0.31, 0.49], at: [x, 0.15, face + 4.30], color: orange))
        }

        for x: Float in [-6.15, -2.10, 1.95] {
            root.addChild(CityArt.box([1.35, 0.070, 1.15], at: [x, 0.057, face + 0.45],
                                      color: orange, glow: true))
            root.addChild(CityArt.box([0.81, 1.51, 0.62], at: [x, 0.79, face + 0.24], color: teal))
            root.addChild(CityArt.box([0.64, 0.41, 0.10], at: [x, 1.17, face + 0.56],
                                      color: 0x254651, glow: true))
            root.addChild(CityArt.box([0.42, 0.12, 0.09], at: [x, 1.24, face + 0.61],
                                      color: 0xAAF5DA, glow: true))
            root.addChild(CityArt.box([0.15, 0.59, 0.09], at: [x + 0.47, 0.79, face + 0.55],
                                      color: 0x394B48))
            root.addChild(CityArt.box([0.17, 0.23, 0.11], at: [x + 0.46, 1.04, face + 0.63],
                                      color: orange, glow: true))
        }

        root.addChild(CityArt.box([3.52, 2.18, 0.17], at: [6.2, 1.10, face], color: teal))
        root.addChild(CityArt.box([3.21, 1.65, 0.07],
                                  at: [6.2, 1.28, face + 0.11], color: 0x6D9CB1, glow: true))
        addText("МАГАЗИН", in: root, at: [6.2, 2.50, face + 0.10], size: [2.95, 0.24], tint: 0x214F58)
        for x: Float in [-8.12, -4.12, -0.08, 3.95] {
            root.addChild(CityArt.box([0.075, 0.008, 2.82], at: [x, 0.058, face + 3.00],
                                      color: 0xF8F3E5, glow: true))
        }
    }

    private static func addText(
        _ text: String, in root: Entity, at center: SIMD3<Float>,
        size: SIMD2<Float>, tint: UInt32
    ) {
        let mesh = MeshResource.generateText(
            text, extrusionDepth: 0.035, font: .systemFont(ofSize: 1, weight: .heavy)
        )
        let bounds = mesh.bounds
        guard bounds.extents.x > 0, bounds.extents.y > 0 else { return }
        let scale = min(size.x / bounds.extents.x, size.y / bounds.extents.y)
        let sign = ModelEntity(mesh: mesh, materials: [UnlitMaterial(color: CityArt.color(tint))])
        sign.scale = SIMD3(repeating: scale)
        sign.position = center - bounds.center * scale
        root.addChild(sign)
    }
}
