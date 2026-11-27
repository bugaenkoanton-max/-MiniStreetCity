import Combine
import GameCore
import RealityKit
import UIKit

final class GameViewController: UIViewController {
    private let arView = ARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
    private let hud = CityHUD()
    private var game = GameState()
    private var city: CityScene!
    private var updates: (any Cancellable)?

    private var movement = SIMD2<Float>.zero
    private var fireHeld = false
    private var firePressed = false
    private var interactPressed = false
    private var active = true
    private var resetClock = true
    private var cameraYaw: Float = 0
    private var cameraPitch: Float = 0.28
    private var lookDelay: Float = 0
    private var statsTime: Double = 0
    private var statsFrames = 0
    private var fps = 0

    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .landscape }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.06, green: 0.09, blue: 0.16, alpha: 1)
        for layer in [arView as UIView, hud] {
            layer.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(layer)
            NSLayoutConstraint.activate([
                layer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                layer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                layer.topAnchor.constraint(equalTo: view.topAnchor),
                layer.bottomAnchor.constraint(equalTo: view.bottomAnchor)
            ])
        }

        city = CityScene(view: arView, layout: game.layout)
        connectHUD()
        refreshHUD()
        city.draw(game, yaw: cameraYaw, pitch: cameraPitch, delta: 0)
        updates = arView.scene.subscribe(to: SceneEvents.Update.self) { [weak self] event in
            self?.tick(frameDuration: event.deltaTime)
        }
    }

    func suspendGame() {
        active = false
        hud.resetInput()
        clearInput()
    }

    func resumeGame() {
        resetClock = true
        active = true
    }

    private func connectHUD() {
        hud.onMove = { [weak self] movement in self?.movement = movement }
        hud.onFire = { [weak self] held in
            self?.fireHeld = held
            if held { self?.firePressed = true }
        }
        hud.onInteract = { [weak self] in self?.interactPressed = true }
        hud.onLook = { [weak self] delta in
            guard let self else { return }
            self.cameraYaw = (self.cameraYaw + delta.x * 0.008).remainder(dividingBy: 2 * .pi)
            self.cameraPitch = max(0.10, min(0.65, self.cameraPitch + delta.y * 0.004))
            self.lookDelay = 1.3
        }
        hud.onRestart = { [weak self] in self?.restart() }
    }

    private func tick(frameDuration: Double) {
        guard active, frameDuration.isFinite, frameDuration > 0 else { return }
        if resetClock {
            resetClock = false
            statsTime = 0
            statsFrames = 0
            return
        }

        let delta = Float(min(frameDuration, 1.0 / 15.0))
        lookDelay = max(0, lookDelay - delta)
        if game.isDriving && lookDelay == 0 && abs(game.car.speed) > 1 {
            let difference = (game.car.yaw - cameraYaw).remainder(dividingBy: 2 * .pi)
            cameraYaw += difference * min(1, delta * 3)
            cameraYaw = cameraYaw.remainder(dividingBy: 2 * .pi)
        }

        let events = game.update(
            deltaTime: delta,
            movement: movement,
            cameraYaw: cameraYaw,
            fire: fireHeld || firePressed,
            interact: interactPressed
        )
        firePressed = false
        interactPressed = false

        city.draw(game, yaw: cameraYaw, pitch: cameraPitch, delta: delta)
        city.show(events)
        statsTime += frameDuration
        statsFrames += 1
        if statsTime >= 0.5 {
            fps = Int((Double(statsFrames) / statsTime).rounded())
            statsTime = 0
            statsFrames = 0
        }
        refreshHUD()
    }

    private func refreshHUD() {
        hud.setStats(
            cash: game.money, health: game.player.health, fps: fps,
            hostiles: game.enemies.count, moneyRemaining: game.pickups.count
        )
        hud.setDriving(game.isDriving, canEnter: game.canEnterCar, canExit: game.canExitCar)
        let outcome: CityHUD.Outcome = game.isVictory ? .won : (game.isGameOver ? .lost : .playing)
        hud.setOutcome(outcome)
    }

    private func restart() {
        hud.resetInput()
        clearInput()
        game = GameState()
        cameraYaw = 0
        cameraPitch = 0.28
        lookDelay = 0
        city.reset()
        city.draw(game, yaw: cameraYaw, pitch: cameraPitch, delta: 0)
        refreshHUD()
    }

    private func clearInput() {
        movement = .zero
        fireHeld = false
        firePressed = false
        interactPressed = false
    }
}
