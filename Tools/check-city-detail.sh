#!/usr/bin/env bash
# Exercise scene detail selection with the real camera math and city layout, without RealityKit.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
scene=MiniStreetCity/CityScene.swift
plants=MiniStreetCity/CityVegetation.swift

{
cat <<'SWIFT'
import Foundation

// Stand-ins for the unrelated crowd type, entity visibility and camera transform.
public struct PedestrianState { public let id: Int }
final class Entity {
    var isEnabled: Bool
    init(_ enabled: Bool = true) { isEnabled = enabled }
}
final class Camera {
    var position = SIMD3<Float>.zero
    func look(at: SIMD3<Float>, from eye: SIMD3<Float>, relativeTo: Entity) { position = eye }
    func position(relativeTo: Entity) -> SIMD3<Float> { position }
}
func simd_length_squared(_ v: SIMD2<Float>) -> Float { (v * v).sum() }
final class Ruins {
    var updates = 0
    var last: SIMD3<Float>?
    func updateDetail(viewpoint: SIMD3<Float>) { updates += 1; last = viewpoint }
}
final class Vegetation {
SWIFT
sed -n '/^    private struct Bed {/,/^    }/p; /^    func update(viewpoint:/,/^    }/p' "$plants"
cat <<'SWIFT'
    private let beds = CityPlanting.sites(in: .downtown).map {
        Bed(site: $0, near: Entity(false), far: Entity())
    }
    var levels: [Bool] { beds.map { $0.near.isEnabled } }
    var exclusive: Bool { beds.allSatisfy { $0.near.isEnabled != $0.far?.isEnabled } }
}
final class Scene {
    let root = Entity(), camera = Camera(), vegetation = Vegetation(), destructionArt = Ruins()
    let layout = CityLayout.downtown
SWIFT
sed -n '/^    private struct BuildingDetail {/,/^    private var lastDetailFocus:/p
        /^    private var cameraFocus:/,/^    private var cameraLastAltitude:/p
        /^    private func updateBuildingDetail(/,/^    }/p
        /^    private func moveCamera(/,/^    }/p
        /^    private func world(/,/^    }/p' "$scene"
cat <<'SWIFT'
    init() {
        buildingDetails = layout.buildings.filter { $0.landmark == nil }.map {
            BuildingDetail(coastalModel: CoastalBuilding(lot:$0) != nil, lot:$0, near:Entity(), far:Entity(false))
        }
    }
    var levels: [Bool] { buildingDetails.map { $0.near.isEnabled } }
    var exclusive: Bool { buildingDetails.allSatisfy { $0.near.isEnabled != $0.far.isEnabled } }
    func reset() {
SWIFT
awk '/^    func reset\(\)/ { reset=1 } /^    }/ { reset=0 }
     reset && /^        (lastDetailFocus|camera[A-Za-z]*) = nil/ { print }' "$scene"
cat <<'SWIFT'
    }
    func draw(_ focus: SIMD2<Float>, yaw: Float, altitude: Float? = nil) {
        struct Player { let position: SIMD2<Float> }
        struct Vehicle { let altitude: Float }
        let game = (player: Player(position: focus), activeCar: altitude.map(Vehicle.init), isDriving: altitude != nil)
        let pitch: Float = 0.28, delta: Float = 1/60
SWIFT
# Preserve the production frame order, including the source of the viewpoint.
sed -n '/^    func draw(_ game:/,/^    }/p' "$scene" |
    awk '/^        (moveCamera\(|let viewpoint = |updateBuildingDetail\()/ {
        print
        if ($0 ~ /moveCamera\(/ && $0 !~ /\)$/) { getline; print }
    }'
cat <<'SWIFT'
    }
}
@main enum Check {
    static func main() {
        var total = 0, failed = 0
        func check(_ ok: Bool, _ label: String) {
            total += 1
            if !ok { failed += 1 }
            print(ok ? "PASS" : "FAIL", label)
        }
        let s = Scene()
        let sites = CityPlanting.sites(in: s.layout)
        let lots = s.layout.buildings.filter { $0.landmark == nil }
        guard let palm = sites.firstIndex(where: { $0.position == [7.56, -8.3] }),
              let block = lots.firstIndex(where: { $0.position == [-20, -22] }) else {
            fatalError("Downtown palm or coastal facade fixture missing")
        }
        let street: SIMD2<Float> = [0, 33]
        s.draw(street, yaw: .pi)
        check(s.vegetation.levels[palm], "near palm at start, eye \(s.camera.position)")
        check(s.levels[block], "near coastal facade at start")
        s.draw(street, yaw: 0)
        check(!s.vegetation.levels[palm], "turn in place passes the palm exit radius")
        check(!s.levels[block], "turn in place passes the facade exit radius, eye \(s.camera.position)")
        check(s.destructionArt.last == s.camera.position, "all detail uses the current eye")
        let count = s.destructionArt.updates
        s.draw(street, yaw: 0.01)
        check(s.destructionArt.updates == count, "small movement keeps the refresh cache")
        s.draw(street, yaw: .pi)
        check(s.vegetation.levels[palm], "turning back restores the near palm")
        check(s.levels[block], "turning back restores the near facade")
        // Back away from a visible palm without rotating. The eye passes 46 m before the player.
        let walk = Scene()
        walk.draw([0, 20], yaw: 0)
        let startedNear = walk.vegetation.levels[palm]
        for frame in 1...280 { walk.draw([0, 20 + min(13, Float(frame) * 0.05)], yaw: 0) }
        check(startedNear && !walk.vegetation.levels[palm], "backing away from a visible palm passes its exit radius")
        let wall: SIMD2<Float> = [21,7]
        let clipped = Scene()
        clipped.draw(wall, yaw: 0)
        check(clipped.camera.position.z < 12 && clipped.camera.position.z > 11 &&
              clipped.destructionArt.last == clipped.camera.position, "facade clearance precedes detail selection")
        s.draw(street, yaw: 0, altitude: 60)
        check(!s.vegetation.levels.contains(true), "high viewpoint uses distant planting")
        s.reset()
        s.draw(street, yaw: .pi)
        let cold = Scene()
        cold.draw(street, yaw: .pi)
        check(s.levels == cold.levels && s.vegetation.levels == cold.vegetation.levels,
              "restart matches cold draw for all buildings and plants")
        check(s.levels.count == 34 && s.vegetation.levels.count == 50 && s.exclusive && s.vegetation.exclusive,
              "one enabled level per facade and bed")
        print("\(total-failed)/\(total) passed")
        if failed > 0 { exit(1) }
    }
}
SWIFT
} > "$tmp/Check.swift"
swiftc -parse-as-library "$tmp/Check.swift" \
    GameCore/{CityVisualPolicy,CityLayout,CityPlanting,CoastalBuilding,BossBuildingFootprint,CameraClearance}.swift \
    -o "$tmp/check"
"$tmp/check"
