#!/usr/bin/env python3
"""Exercise production Swift scene/controller lifecycle on Linux with API test doubles.

Run from any directory: python3 Tools/check-scene-lifecycle.py --swiftc /path/to/swiftc
This checks callback/state transitions, not real UIKit touch delivery or audio output.
"""
from argparse import ArgumentParser
from pathlib import Path
from subprocess import run
from tempfile import TemporaryDirectory

parser = ArgumentParser(description=__doc__)
parser.add_argument("--swiftc", default="swiftc")
args = parser.parse_args()
root = Path(__file__).resolve().parents[1]
controller = (root / "MiniStreetCity/GameViewController.swift").read_text()
delegate = (root / "MiniStreetCity/AppDelegate.swift").read_text()


def between(source, start, end):
    start_index = source.index(start)
    return source[start_index:source.index(end, start_index)]


# Compile the actual implementation, not a separately reimplemented lifecycle.
core = [
    between(controller, "    private var movement =", "    private var sceneSetupMilliseconds"),
    between(controller, "    func suspendGame()", "    private func connectHUD()"),
    between(controller, "    private func tick(", "\n#if DEBUG && targetEnvironment(simulator)\n    private func advanceCapture"),
    between(controller, "    private func clearInput()", "\n}\n\nprivate extension VehicleID"),
]
callbacks = delegate[delegate.index("    func sceneWillResignActive"):delegate.rfind("\n}")]
swift = r"""
import Foundation

enum VehicleID { case cityCar }
struct Car { let speed: Float = 0, altitude: Float = 0, yaw: Float = 0 }
struct Avatar { var position: SIMD2<Float> = .zero }
final class Game {
    var player = Avatar(), activeCar: Car? = nil
    var isGameOver = false, isVictory = false, bossMission: Int? = nil, drivenVehicle: VehicleID? = nil
    var deltas: [Float] = [], movements: [SIMD2<Float>] = [], interactions: [Bool] = []
    func update(deltaTime: Float, movement: SIMD2<Float>, cameraYaw: Float, fire: Bool, interact: Bool) -> [Int] {
        deltas.append(deltaTime); movements.append(movement); interactions.append(interact)
        return []
    }
}
final class Audio {
    var stops = 0, updates = 0
    func stop() { stops += 1 }
    func update(vehicle: VehicleID?, speed: Float, altitude: Float, playing: Bool, delta: Float) { updates += 1 }
    func play(_ events: [Int], vehicle: VehicleID?) {}
    func updateBoss(_ mission: Int?, listener: SIMD2<Float>, delta: Float) {}
}
final class HUD { var resets = 0; func resetInput() { resets += 1 } }
final class City {
    var draws = 0
    func draw(_ game: Game, yaw: Float, pitch: Float, delta: Float) { draws += 1 }
    func show(_ events: [Int]) {}
}
final class UIScene {}
final class Window { var rootViewController: Any? }

final class GameViewController {
    let game = Game(), gameAudio = Audio(), hud = HUD(), city = City()
    var blasterMenuOpen = false, purchaseMessageTime: Float = 0
    var hudFPS: [Int] = []
    private func refreshHUD() { hudFPS.append(fps) }
    private func refreshCompanionMarkers() {}
""" + "\n".join(core) + r"""
    func sceneFrame(_ elapsed: Double) { tick(frameDuration: elapsed) }
    func holdMoveAndInteract() {
        guard acceptsGameplayInput else { return }
        movement = [1, 0]; interactPressed = true
    }
}
final class GameWindowSceneDelegate {
    var window: Window?
""" + callbacks + r"""
}
let scene = UIScene(), delegate = GameWindowSceneDelegate(), view = GameViewController()
let window = Window()
window.rootViewController = view
delegate.window = window
delegate.sceneDidBecomeActive(scene)
view.sceneFrame(1.0/60)
precondition(view.game.deltas.isEmpty, "first launch callback advanced simulation")
for _ in 0..<40 { view.sceneFrame(1.0/60) }
precondition(view.hudFPS.last == 60, "fixture did not accumulate a visible FPS sample")
view.holdMoveAndInteract()
delegate.sceneWillResignActive(scene)
view.holdMoveAndInteract()
view.sceneFrame(600)
precondition(view.game.deltas.count == 40 && view.city.draws == 40 && view.gameAudio.updates == 40,
             "background callback advanced the game, rendering or audio")
precondition(view.hud.resets == 1 && view.gameAudio.stops == 1, "background failed to release controls or stop audio")
delegate.sceneDidBecomeActive(scene)
view.sceneFrame(.nan)
view.sceneFrame(600)
precondition(view.game.deltas.count == 40 && view.hudFPS.last == 0, "resume used stale time or FPS")
view.sceneFrame(1.0/60)
precondition(view.game.deltas.last == Float(1.0/60) && view.game.movements.last == .zero &&
             view.game.interactions.last == false, "resumed with sticky input")
view.holdMoveAndInteract()
view.sceneFrame(1.0/60)
precondition(view.game.movements.last == [1, 0] && view.game.interactions.last == true,
             "new input after resume did not reach the game")
view.sceneFrame(1.0/60)
precondition(view.game.interactions.last == false, "one-shot interaction repeated")
print("Scene lifecycle PASS: initial frame, suspend, no background steps, resume clock/FPS, stale/fresh input")
"""
with TemporaryDirectory(prefix="ministreet-lifecycle-") as temp:
    path = Path(temp)
    (path / "main.swift").write_text(swift)
    binary = path / "scene-check"
    run([args.swiftc, str(root / "GameCore/FrameTiming.swift"), str(path / "main.swift"),
         "-o", str(binary)], check=True)
    run([str(binary)], check=True)
