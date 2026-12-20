import Foundation
import Combine
import GameCore
import RealityKit
import UIKit


#if DEBUG && targetEnvironment(simulator)
import CoreFoundation

// One fixed label only, written atomically so the runner can sample a stalled app.
nonisolated func recordSimulatorCaptureCheckpoint(_ label: String) {
    guard let stage = ProcessInfo.processInfo.environment["MINISTREET_CAPTURE"] else { return }
    @Sendable func save() {
        guard let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        try? label.write(
            to: documents.appendingPathComponent("ministreet-capture-progress.txt"),
            atomically: true, encoding: .utf8
        )
    }
    if stage == "walking" { WalkingWatch.checkpoints.async(execute: save) }
    else { save() }
}

// Sample later stalls even when the main queue cannot write a checkpoint.
// All shared state is locked. The probe never drives a frame.
private final class WalkingWatch: @unchecked Sendable {
    static let checkpoints = DispatchQueue(label: "walking.checkpoints", qos: .utility)
    private static let reports = DispatchQueue(label: "walking.reports", qos: .utility)
    private let lock = NSLock()
    private var phase = "awaiting-first"
    private var entered = ProcessInfo.processInfo.systemUptime
    private var lastSlow = ""
    private var revision = 0
    private var reply = 0
    private var observers: [CFRunLoopObserver] = []
    private var loopStep = "loop-callback"
    private var loopRevision = 0

    private struct Cadence {
        let controllerStart: TimeInterval
        let viewStart: TimeInterval
        let sceneMS: Int
        let subscribed = ProcessInfo.processInfo.systemUptime
        var first: TimeInterval?
        var start: TimeInterval?
        var end: TimeInterval?
        var drawStart: TimeInterval?
        var draw = 0.0
        var inside = 0.0, outside = 0.0, longestTick = 0.0, longestGap = 0.0, lost = 0.0
        var steps = 0, caps = 0

        // Include the open interval if no further callback arrives. Format off the main thread.
        func labels(at now: TimeInterval) -> [String] {
            func band(_ value: Double) -> String {
                for s in [60, 45, 30, 15, 5, 1] where value >= Double(s) { return "ge\(s)s" }
                return value >= 0.1 ? "ge100ms" : "lt100ms"
            }
            let tick = start.map { now - $0 } ?? 0
            let gap = end.map { now - $0 } ?? 0
            // Scene construction is a subset of load. Controller properties precede viewDidLoad.
            return ["time-init-" + band(viewStart - controllerStart), "time-scene-" + band(Double(sceneMS) / 1000),
                    "time-load-" + band(subscribed - viewStart), "time-first-" + band((first ?? now) - subscribed),
                    "time-inside-" + band(inside + tick), "time-outside-" + band(outside + gap),
                    "time-tick-" + band(max(longestTick, tick)), "time-gap-" + band(max(longestGap, gap)),
                    "time-draw-" + band(draw + (drawStart.map { now - $0 } ?? 0)),
                    "time-lost-" + band(lost), "steps-\(min(steps, 13))", "caps-\(min(caps, 13))"]
        }
    }
    private var cadence: Cadence

    init(controllerStart: TimeInterval, viewStart: TimeInterval, sceneMS: Int) {
        cadence = Cadence(controllerStart: controllerStart, viewStart: viewStart, sceneMS: sceneMS)
        // Bracket other beforeWaiting observers without requesting a frame or waking the loop.
        func observe(_ activity: CFRunLoopActivity, _ step: String, order: CFIndex = 0) {
            guard let observer = CFRunLoopObserverCreateWithHandler(nil, activity.rawValue, true, order, {
                [weak self] _, _ in
                guard let self else { return }
                self.lock.withLock {
                    self.loopStep = step
                    self.loopRevision += 1
                }
            }) else { return }
            observers.append(observer)
            CFRunLoopAddObserver(CFRunLoopGetMain(), observer, CFRunLoopMode.commonModes)
        }
        observe(.beforeTimers, "loop-timers")
        observe(.beforeSources, "loop-sources")
        observe(.beforeWaiting, "loop-prewait", order: .min)
        observe(.beforeWaiting, "loop-wait", order: .max)
        observe(.afterWaiting, "loop-wake", order: .min)
    }

    deinit {
        for observer in observers { CFRunLoopObserverInvalidate(observer) }
    }

    func enter(_ name: String) {
        let now = ProcessInfo.processInfo.systemUptime
        lock.withLock {
            if now - entered >= 1 && phase != "between" { lastSlow = "slow-" + phase }
            entered = now
            phase = name
            if name == "walk-draw" { cadence.drawStart = now }
            if name == "walk-events", let start = cadence.drawStart {
                cadence.draw += now - start
                cadence.drawStart = nil
            }
            if name == "walk-suspended" { cadence.end = nil }
            if name == "between" { loopStep = "loop-exit" }
            revision += 1
        }
    }

    func tickStarted() -> Bool {
        let now = ProcessInfo.processInfo.systemUptime
        return lock.withLock {
            let gap = cadence.end.map { now - $0 } ?? 0
            cadence.outside += gap
            cadence.longestGap = max(cadence.longestGap, gap)
            cadence.end = nil
            if cadence.first == nil { cadence.first = now }
            cadence.start = now
            entered = now
            phase = "walk-callback"
            loopStep = "loop-callback"
            revision += 1
            return gap >= 1
        }
    }

    func tickReturned() {
        let now = ProcessInfo.processInfo.systemUptime
        lock.withLock {
            guard let start = cadence.start else { return }
            cadence.inside += now - start
            cadence.longestTick = max(cadence.longestTick, now - start)
            cadence.start = nil
            cadence.end = now
            phase = "between"
            loopStep = "loop-return"
        }
    }

    // Count the step before taking its gate snapshot. Resets and rejected callbacks skip this.
    func advanced(steps: Int, delta: TimeInterval) {
        lock.withLock {
            cadence.steps = steps
            if delta > 1.0 / 15.0 {
                cadence.caps += 1
                cadence.lost += delta - 1.0 / 15.0
            }
        }
    }

    // Preserve timing at the last changed milestone even if the periodic writer stalls.
    func milestone() -> @Sendable () -> [String] {
        let (timing, now) = lock.withLock { (cadence, ProcessInfo.processInfo.systemUptime) }
        return { timing.labels(at: now) }
    }

    func sample(_ round: Int = 1) {
        let (start, loopStart) = lock.withLock { (revision, loopRevision) }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.lock.withLock { self.reply = round }
        }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 3) { [weak self] in
            guard let self else { return }
            let tmp = FileManager.default.temporaryDirectory
            // Tag the measurement before sampling. An atomic rename can finish much later.
            let afterCutoff = FileManager.default.fileExists(atPath: tmp.appendingPathComponent("ministreet-walking-cutoff").path)
            let (status, timing, now) = self.lock.withLock {
                ([self.phase, self.revision == start ? "steady" : "progress",
                 self.reply == round ? "main-live" : "main-pending", self.lastSlow,
                 self.loopStep, self.loopRevision == loopStart ? "loop-still" : "loop-moving"],
                 self.cadence, ProcessInfo.processInfo.systemUptime)
            }
            // Serialize at most 42 writes independently of the sampling interval.
            Self.reports.async {
                let snapshot = status + timing.labels(at: now) + (afterCutoff ? ["after-cutoff"] : [])
                let file = tmp.appendingPathComponent("ministreet-walking-watch.txt")
                try? snapshot.joined(separator: "\n").write(to: file, atomically: true, encoding: .utf8)
            }
            // The 60 s receipt wait begins after the bounded launch command returns.
            if round < 42 { self.sample(round + 1) }
        }
    }
}
#endif

final class GameViewController: UIViewController {
#if DEBUG && targetEnvironment(simulator)
    private let controllerStart = ProcessInfo.processInfo.systemUptime
#endif
    private let arView = ARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
    private let hud = CityHUD()
    private let gameAudio = GameAudio()
    private let companionMarkers = CompanionMarkersView()
    private var game = GameState(bossMissionEnabled: true)
    private var city: CityScene!
    private var updates: (any Cancellable)?

    private var movement = SIMD2<Float>.zero
    private var fireHeld = false
    private var firePressed = false
    private var interactPressed = false
    // The window can be visible before sceneDidBecomeActive.
    private var active = false
    private var resetClock = true
    private var cameraYaw: Float = 0
    private var cameraPitch: Float = 0.28
    private var lookDelay: Float = 0
    private var statsTime: Double = 0
    private var statsFrames = 0
    private var fps = 0
    private var frameTiming = SessionFrameTiming()
    private var sceneSetupMilliseconds = 0
    private var purchaseMessageTime: Float = 0
    private var blasterMenuID: UUID?
    private var blasterMenuOpen: Bool { blasterMenuID != nil }

#if DEBUG && targetEnvironment(simulator)
    private enum CaptureStage: String {
        case walking, parked, driving, boarding, alighting, damage, boss, collapse, gclass, lada, zhiguli
        case monsterJeep = "monster-jeep"

        var inspectedVehicle: VehicleID {
            switch self {
            case .gclass: return .gelandewagen
            case .lada: return .lada
            case .zhiguli: return .zhiguli
            case .monsterJeep: return .monsterJeep
            default: return .cityCar
            }
        }

        var streetAssetName: String {
            self == .gclass ? "g-class" : rawValue
        }
    }

    private static let walkingCamera: (yaw: Float, pitch: Float) = (2.58, 0.25)
    private let captureStage = ProcessInfo.processInfo.environment["MINISTREET_CAPTURE"].flatMap(CaptureStage.init(rawValue:))
    private var captureElapsed: Float = 0
    private var captureDrivingElapsed: Float = 0
    private var captureFinished = false
    private var captureReportedFrame = false
    private var walkingCheckpoints: [String] = []
    private var walkingChecks: [String] = []
    private var walkingWatch: WalkingWatch?
    private var walkingTicks = 0
    private var walkingClamps = 0
    private var captureEntered = false
    private var captureExited = false
    private var captureDamageReady = false
    private var captureCollapseElapsed: Float = 0
    private var captureDestroyedIndex: Int?
#endif

    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .landscape }

    override func viewDidLoad() {
        super.viewDidLoad()
        let firstLoad = updates == nil
#if DEBUG && targetEnvironment(simulator)
        let viewStart = ProcessInfo.processInfo.systemUptime
        if firstLoad { recordSimulatorCaptureCheckpoint("view-loaded") }
#endif
        view.backgroundColor = CityArt.color(0xA1DAF8)
        for layer in [arView as UIView, companionMarkers, hud] {
            layer.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(layer)
            NSLayoutConstraint.activate([
                layer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                layer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                layer.topAnchor.constraint(equalTo: view.topAnchor),
                layer.bottomAnchor.constraint(equalTo: view.bottomAnchor)
            ])
        }

        installVersionLabel()
        // Reloading the controller's view reattaches the same ARView, city and subscription.
        guard firstLoad else { return }
#if DEBUG && targetEnvironment(simulator)
        if let captureStage {
            NSLog("MiniStreetCity capture startup: %@", captureStage.rawValue)
            if captureStage == .walking {
                // Build the shared immutable route graph while the scene loads.
                DispatchQueue.global(qos: .userInitiated).async { GameState.prepareWalkingRoutes() }
            }
            if captureStage == .monsterJeep { game.prepareMonsterJeepCapture() }
        }
#endif
        let setupStart = ProcessInfo.processInfo.systemUptime
#if DEBUG && targetEnvironment(simulator)
        recordSimulatorCaptureCheckpoint("scene-started")
#endif
        city = CityScene(view: arView, layout: game.layout)
        sceneSetupMilliseconds = Int((ProcessInfo.processInfo.systemUptime-setupStart)*1000)
        NSLog("MiniStreetCity scene setup: %d ms; %@",sceneSetupMilliseconds,city.startupProfile)
        connectHUD()
        refreshHUD()
        var initialCamera = (yaw: cameraYaw, pitch: cameraPitch)
#if DEBUG && targetEnvironment(simulator)
        // Seed city LOD from the walking shot without rotating the input camera.
        if captureStage == .walking { initialCamera = Self.walkingCamera }
#endif
        city.draw(game, yaw: initialCamera.yaw, pitch: initialCamera.pitch, delta: 0)
#if DEBUG && targetEnvironment(simulator)
        recordSimulatorCaptureCheckpoint("initial-draw-finished")
#endif
        refreshCompanionMarkers()
#if DEBUG && targetEnvironment(simulator)
        if captureStage == .walking {
            walkingWatch = WalkingWatch(controllerStart: controllerStart, viewStart: viewStart, sceneMS: sceneSetupMilliseconds)
            walkingWatch?.sample()
        }
#endif
        updates = arView.scene.subscribe(to: SceneEvents.Update.self) { [weak self] event in
#if DEBUG && targetEnvironment(simulator)
            if self?.active == true, self?.walkingWatch?.tickStarted() == true {
                self?.markWalking("walk-gap-1s")
            }
#endif
            self?.tick(frameDuration: event.deltaTime)
#if DEBUG && targetEnvironment(simulator)
            self?.walkingWatch?.tickReturned()
#endif
        }
    }

    private func installVersionLabel() {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        let label = UILabel()
        label.translatesAutoresizingMaskIntoConstraints = false
        label.text = "  v\(version) (\(build))  · Powered by Poly Haven  "
        label.accessibilityLabel = "Версия \(version), сборка \(build)"
        label.isAccessibilityElement = true
        label.font = .monospacedDigitSystemFont(ofSize: 11, weight: .semibold)
        label.textColor = .white
        label.backgroundColor = UIColor.black.withAlphaComponent(0.65)
        label.layer.cornerRadius = 5
        label.clipsToBounds = true
        label.isUserInteractionEnabled = false
        view.addSubview(label)
        let safe = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            label.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -12),
            label.topAnchor.constraint(equalTo: safe.topAnchor, constant: 47),
            label.heightAnchor.constraint(equalToConstant: 20)
        ])
    }

    func suspendGame() {
        active = false
#if DEBUG && targetEnvironment(simulator)
        markWalking("walk-suspended")
#endif
        gameAudio.stop()
        hud.resetInput()
    }

    func resumeGame() {
#if DEBUG && targetEnvironment(simulator)
        if !active, walkingCheckpoints.contains("walk-suspended") { markWalking("walk-resumed") }
#endif
        resetClock = true
        active = true
    }

    private var acceptsGameplayInput: Bool {
        active && !blasterMenuOpen && !game.isGameOver && !game.isVictory
    }

    private func connectHUD() {
        hud.onInputReset = { [weak self] in self?.clearInput() }
        hud.onMove = { [weak self] movement in
            guard let self, self.acceptsGameplayInput else { return }
            self.movement = movement
        }
        hud.onFire = { [weak self] held in
            guard let self, self.acceptsGameplayInput else { return }
            self.fireHeld = held
            if held { self.firePressed = true }
        }
        hud.onInteract = { [weak self] in
            guard let self, self.acceptsGameplayInput else { return }
            self.interactPressed = true
        }
        hud.onBuyLipton = { [weak self] in
            guard let self, self.acceptsGameplayInput else { return }
            if self.game.isNearWeaponShop && self.game.bossMission != nil {
                self.openBlasterShop()
                return
            }
            guard self.game.isNearWeaponShop ? self.game.buyWeapon() : self.game.buyLipton() else { return }
            self.purchaseMessageTime = 2.2
            self.refreshHUD()
        }
        hud.onLook = { [weak self] delta in
            guard let self, self.active, !self.blasterMenuOpen,
                  delta.x.isFinite, delta.y.isFinite else { return }
            self.cameraYaw = (self.cameraYaw + delta.x * 0.008).remainder(dividingBy: 2 * .pi)
            self.cameraPitch = max(0.10, min(0.65, self.cameraPitch + delta.y * 0.004))
            self.lookDelay = 1.3
        }
        hud.onRestart = { [weak self] in
            guard let self, self.active, !self.blasterMenuOpen,
                  self.game.isGameOver || self.game.isVictory else { return }
            self.restart()
        }
    }

    private func openBlasterShop() {
        guard !blasterMenuOpen, presentedViewController == nil, game.isNearWeaponShop else { return }
        let menuID = UUID()
        blasterMenuID = menuID
        hud.resetInput()
        gameAudio.stop()
        let alert = UIAlertController(title: "Бластеры", message: "Выберите экипировку против Годзиллы. Баланс: $\(game.money)", preferredStyle: .alert)
        for blaster in BossBlaster.allCases {
            let owned = game.ownedBlasters.contains(blaster)
            let title = game.selectedBlaster == blaster ? "\(blaster.displayName) · выбран" :
                "\(blaster.displayName) · \(owned ? "в наличии" : "$\(blaster.price)")"
            let action = UIAlertAction(title: title, style: .default) { [weak self] _ in
                guard let self, self.blasterMenuID == menuID else { return }
                self.blasterMenuID = nil
                self.resetClock = true
                guard self.active else { return }
                if self.game.selectBlaster(blaster) { self.purchaseMessageTime = 2.2 }
                self.refreshHUD()
            }
            action.isEnabled = game.canSelectBlaster(blaster)
            alert.addAction(action)
        }
        alert.addAction(UIAlertAction(title: "Закрыть", style: .cancel) { [weak self] _ in
            guard let self, self.blasterMenuID == menuID else { return }
            self.blasterMenuID = nil
            self.resetClock = true
        })
        present(alert, animated: true)
    }

    private func tick(frameDuration: Double) {
#if DEBUG && targetEnvironment(simulator)
        if captureStage == .walking && active && !captureFinished {
            if blasterMenuOpen { markWalking("walk-menu") }
            else if !frameDuration.isFinite || frameDuration <= 0 { markWalking("walk-invalid-delta") }
        }
#endif
        guard active, !blasterMenuOpen, frameDuration.isFinite, frameDuration > 0 else { return }
#if DEBUG && targetEnvironment(simulator)
        guard !captureFinished else { return }
        if captureStage == .walking {
            if resetClock && captureReportedFrame { markWalking("walk-reset-again") }
        }
        defer {
            if captureFinished { walkingWatch = nil }
            else { walkingWatch?.enter("between") }
        }
        if captureStage != nil && !captureReportedFrame {
            captureReportedFrame = true
            recordSimulatorCaptureCheckpoint("first-active-frame")
        }
        if resetClock { markWalking("walk-reset") }
#endif
        if resetClock {
            resetClock = false
            statsTime = 0
            statsFrames = 0
            frameTiming = SessionFrameTiming()
            if fps != 0 {
                fps = 0
                refreshHUD()
            }
            return
        }

        let delta = Float(min(frameDuration, 1.0 / 15.0))
        lookDelay = max(0, lookDelay - delta)
        purchaseMessageTime = max(0, purchaseMessageTime - delta)
        if !game.isGameOver, !game.isVictory, let car = game.activeCar,
           lookDelay == 0, abs(car.speed) > 1 {
            let difference = (car.yaw - cameraYaw).remainder(dividingBy: 2 * .pi)
            cameraYaw += difference * min(1, delta * 3)
            cameraYaw = cameraYaw.remainder(dividingBy: 2 * .pi)
        }

        var renderYaw = cameraYaw
        var renderPitch = cameraPitch
#if DEBUG && targetEnvironment(simulator)
        if let captureStage {
            advanceCapture(captureStage, delta: delta)
            switch captureStage {
            case .walking, .boss, .collapse: (renderYaw, renderPitch) = Self.walkingCamera
            case .gclass, .lada, .zhiguli, .monsterJeep:
                (renderYaw, renderPitch) = (game.vehicle(captureStage.inspectedVehicle).yaw + 2.36, 0.28)
            case .parked, .damage: (renderYaw, renderPitch) = (2.30, 0.39)
            case .driving:
                (renderYaw, renderPitch) = (game.vehicle(.cityCar).yaw + 2.12, 0.53)
            case .boarding, .alighting:
                (renderYaw, renderPitch) = (game.vehicle(.cityCar).yaw + 1.75, 0.36)
            }
            markWalking("walk-update")
        }
#endif

        let events = game.update(
            deltaTime: delta,
            movement: movement,
            cameraYaw: cameraYaw,
            fire: fireHeld || firePressed,
            interact: interactPressed
        )
        firePressed = false
        interactPressed = false

#if DEBUG && targetEnvironment(simulator)
        // Accelerate only the waiting period in the collapse fixture. The normal
        // mission step still determines HP, removal and timing of each strike.
        if captureStage == .collapse, captureDestroyedIndex == nil {
            for _ in 0..<5 {
                if let index = game.bossMission?.buildings.firstIndex(where: { $0.health == 0 }) {
                    captureDestroyedIndex = index
                    break
                }
                _ = game.update(deltaTime: delta, movement: .zero, cameraYaw: 0)
            }
            if captureDestroyedIndex == nil {
                captureDestroyedIndex = game.bossMission?.buildings.firstIndex(where: { $0.health == 0 })
            }
        }
        if captureStage == .collapse, captureDestroyedIndex != nil { captureCollapseElapsed += delta }
        markWalking("walk-draw")
#endif
        city.draw(game, yaw: renderYaw, pitch: renderPitch, delta: delta)
#if DEBUG && targetEnvironment(simulator)
        markWalking("walk-events")
        if let captureStage, captureStage != .walking {
            if captureStage == .boss { city.inspectBoss() }
            else if captureStage == .collapse {
                if let index = captureDestroyedIndex { city.inspectCollapse(index: index) }
                else { city.inspectBoss() }
            } else {
                city.inspectCar(captureStage.inspectedVehicle, yaw: renderYaw, pitch: renderPitch)
                if captureStage == .damage { captureDamageReady = city.inspectDamagePreview() }
            }
        }
#endif
        refreshCompanionMarkers()
        city.show(events)
#if DEBUG && targetEnvironment(simulator)
        markWalking("walk-audio")
#endif
        gameAudio.update(vehicle: game.drivenVehicle, speed: game.activeCar?.speed ?? 0,
                         altitude: game.activeCar?.altitude ?? 0,
                         playing: !game.isGameOver && !game.isVictory, delta: delta)
        gameAudio.play(events, vehicle: game.drivenVehicle)
        gameAudio.updateBoss(game.bossMission,listener:game.player.position,delta:delta)
#if DEBUG && targetEnvironment(simulator)
        markWalking("walk-timing")
#endif
        frameTiming.record(seconds: frameDuration)
        statsTime += frameDuration
        statsFrames += 1
        if statsTime >= 0.5 {
            fps = Int((Double(statsFrames) / statsTime).rounded())
            statsTime = 0
            statsFrames = 0
        }
#if DEBUG && targetEnvironment(simulator)
        markWalking("walk-hud")
#endif
        refreshHUD()
#if DEBUG && targetEnvironment(simulator)
        if captureStage == .walking {
            walkingTicks += 1
            if frameDuration > 1.0 / 15.0 { walkingClamps += 1 }
            walkingWatch?.advanced(steps: walkingTicks, delta: frameDuration)
        }
        if let captureStage { reportCaptureFrame(captureStage) }
#endif
    }

#if DEBUG && targetEnvironment(simulator)
    // Keep fast milestones across runner polls. Use tmp independently of the Documents receipt.
    private func markWalking(_ label: StaticString, checks: [String]? = nil) {
        guard captureStage == .walking else { return }
        let name = label.description
        walkingWatch?.enter(name)
        // Batch fixed milestones with the gate snapshot. No per-frame file writes.
        let checks = checks.map { gates in
            var labels = gates
            for n in [1, 2, 4, 8, 13, 30, 60] where walkingTicks >= n { labels.append("walk-ticks-\(n)") }
            for n in [1, 4] where walkingClamps >= n { labels.append("walk-capped-\(n)") }
            for ms in [100, 300, 600] where captureElapsed >= Float(ms) / 1000 { labels.append("walk-sim-\(ms)") }
            return labels
        }
        if !walkingCheckpoints.contains(name) {
            walkingCheckpoints.append(name)
        } else if checks == nil || checks == walkingChecks {
            return
        }
        // A bounded snapshot, not a history. Companions can stop again before timeout.
        if let checks { walkingChecks = checks }
        let labels = walkingCheckpoints + walkingChecks
        let milestone = walkingWatch?.milestone()
        WalkingWatch.checkpoints.async {
            let snapshot = (labels + (milestone?() ?? [])).joined(separator: "\n")
            let file = FileManager.default.temporaryDirectory.appendingPathComponent("ministreet-walking-checkpoints.txt")
            try? snapshot.write(to: file, atomically: true, encoding: .utf8)
        }
    }

    private func walkingReady() -> Bool {
        markWalking("walk-report")
        let elapsed = captureElapsed >= 0.85
        let strides = city.captureDriverStrideTransfers >= 2
        let position = game.player.position.y <= 19
        let companions = game.companions.allSatisfy(\.isMoving)
        let ready = elapsed && strides && position && companions
        markWalking(ready ? "walk-ready" : "walk-waiting", checks: [
            elapsed ? "walk-elapsed" : "walk-elapsed-unmet",
            strides ? "walk-strides" : "walk-strides-unmet",
            position ? "walk-position" : "walk-position-unmet",
            companions ? "walk-companions" : "walk-companions-unmet"
        ])
        return ready
    }

    private func advanceCapture(_ stage: CaptureStage, delta: Float) {
        captureElapsed += delta
        // Use the normal joystick and interaction path with a fixed input camera.
        cameraYaw = 0
        switch stage {
        case .walking:
            // Cross the gait boundary in both directions through the normal joystick path.
            movement = [0, (0.30..<0.60).contains(captureElapsed) ? 0.68 : 0.40]
        case .boss, .collapse, .gclass, .lada, .zhiguli:
            movement = .zero
        case .monsterJeep:
            if game.drivenVehicle == .monsterJeep {
                movement = [0, 0.54]
            } else {
                movement = .zero
                interactPressed = game.nearbyVehicle == .monsterJeep && game.canEnterCar
            }
        case .parked, .damage:
            movement = captureElapsed < 0.6 ? [0.2, 1] : .zero
        case .driving:
            if game.drivenVehicle == .cityCar {
                captureDrivingElapsed += delta
                movement = [0.05, 0.50]
            } else if captureElapsed >= 0.6, game.nearbyVehicle == .cityCar, game.canEnterCar {
                interactPressed = true
                movement = .zero
            } else {
                movement = [0.2, 1]
            }
        case .boarding, .alighting:
            movement = captureElapsed < 1.02 && !captureEntered ? [0.19, 1] : .zero
            if captureElapsed >= 1.02, !captureEntered, game.nearbyVehicle == .cityCar, game.canEnterCar {
                interactPressed = true
                captureEntered = true
            }
            if game.drivenVehicle == .cityCar {
                captureDrivingElapsed += delta
                if stage == .alighting, captureDrivingElapsed > 2.05, !captureExited, game.canExitCar {
                    interactPressed = true
                    captureExited = true
                }
            }
        }
    }

    private func reportCaptureFrame(_ stage: CaptureStage) {
        let message: String
        switch stage {
        case .walking where walkingReady():
            message = "ready walking companions=\(game.companions.count) strideTransfers=\(city.captureDriverStrideTransfers)"
        case .parked where captureElapsed >= 0.95 && game.nearbyVehicle == .cityCar && !game.isDriving:
            message = "ready parked"
        case .gclass, .lada, .zhiguli, .monsterJeep:
            let vehicle = stage.inspectedVehicle
            guard captureElapsed >= 0.95 else { return }
            let isDrivingJeep = game.drivenVehicle == vehicle && abs(game.vehicle(vehicle).speed) > 1
            if (stage != .monsterJeep || isDrivingJeep) && city.captureWheelsRolling(vehicle, asset: stage.streetAssetName) {
                let state = game.vehicle(vehicle)
                let restored = city.captureStreetDamageCycle(vehicle, condition: state.condition, panels: state.damagePanels)
                message = restored ? "ready \(stage.rawValue) rollingWheels=4 damageCycle=true" : "failed \(stage.rawValue) damage cycle"
            } else {
                guard captureElapsed >= 8 else { return }
                message = "failed \(stage.rawValue) rolling wheels"
            }
        case .damage where captureElapsed >= 0.95 && captureDamageReady:
            message = "ready damage cosmeticPreview=true"
        case .boss where captureElapsed >= 0.95 && (game.bossMission?.attackSerial ?? 0) > 0:
            message = "ready boss attacks=\(game.bossMission?.attackSerial ?? 0)"
        case .collapse where captureCollapseElapsed >= 1.4:
            guard let index = captureDestroyedIndex,
                  let mission = game.bossMission,
                  mission.buildings[index].health == 0,
                  game.layout.buildings.count == mission.standingCount,
                  city.captureCollapseComplete(index: index) else {
                message = "failed collapse: mission/scene mismatch"
                break
            }
            message = "ready collapse destroyed=\(index) collisionRemoved=true rubbleVisible=true"
        case .driving where captureDrivingElapsed >= 0.9 && (game.activeCar?.speed ?? 0) > 2
            && game.occupiedSeats.count == 3 && city.captureSeatedRigCount == 3:
            message = "ready driving speed=\(game.activeCar?.speed ?? 0) occupiedSeats=\(game.occupiedSeats.count)"
        case .boarding where game.drivenVehicle == .cityCar
            && city.captureDriverDoorOpenness >= 0.90 && city.captureDriverBoardingProgress > 0.42:
            message = "ready boarding door=\(city.captureDriverDoorOpenness)"
        case .alighting where captureExited && !game.isDriving
            && city.captureDriverDoorOpenness >= 0.90 && city.captureDriverBoardingProgress > 0.58:
            message = "ready alighting door=\(city.captureDriverDoorOpenness)"
        default:
            guard captureElapsed >= (stage == .collapse ? 15 : 8) else { return }
            message = "failed \(stage.rawValue): strideTransfers=\(city.captureDriverStrideTransfers) gameplay state was never reached; occupied=\(game.occupiedSeats.count) seated=\(city.captureSeatedRigCount) door=\(city.captureDriverDoorOpenness) boarding=\(city.captureDriverBoardingProgress)"
        }

        markWalking("walk-assets")
        let assets = city.captureAssetReport
        markWalking("walk-write")
        guard let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            markWalking("walk-write-failed")
            return
        }
        do {
            try FileManager.default.createDirectory(at: documents, withIntermediateDirectories: true)
            let receipt = documents.appendingPathComponent("ministreet-capture-ready.txt")
            let total=frameTiming.total, startup=frameTiming.startup, steady=frameTiming.steady
            let timing = String(format:" callbackSamples=%d callbackFPS=%.1f p95msUpper=%.1f maxFrameMs=%.1f startupSamples=%d startupMaxMs=%.1f steadySamples=%d steadyFPS=%.1f steadyP95msUpper=%.1f steadyMaxMs=%.1f",
                total.count,total.averageFPS,total.p95UpperMilliseconds,total.maximumMilliseconds,
                startup.count,startup.maximumMilliseconds,steady.count,steady.averageFPS,steady.p95UpperMilliseconds,steady.maximumMilliseconds)
            let setup = " sceneSetupMs=\(sceneSetupMilliseconds) initPhases=\(city.startupProfile)"
            try (message + " " + assets + timing + setup).write(to: receipt, atomically: true, encoding: .utf8)
            captureFinished = true
            markWalking("walk-written")
        } catch {
            markWalking("walk-write-failed")
        }
    }
#endif

    private func refreshHUD() {
        hud.setStats(
            cash: game.money, health: game.player.health, fps: fps,
            bossHealth: game.bossMission?.healthPercent ?? 0,
            cityPercent: game.bossMission?.cityPercent ?? 0,
            seconds: Int(ceil(game.bossMission?.remainingTime ?? 0)),
            bossPhase: game.bossMission?.phase ?? .initial
        )
        // A nearby vehicle lookup sweeps paths against the city and its characters.
        // Use one result for both the action button and its caption on this frame.
        let nearby = game.nearbyVehicle
        let canStop = nearby.map(game.isVehicleCruising) ?? false
        let flyingVehicle = game.drivenVehicle == .helicopter
        hud.setDriving(game.isDriving, nearby: nearby, canEnter: nearby != nil && !canStop,
                       canExit: game.canExitCar, canStop: canStop,
                       tank: game.drivenVehicle == .tank || flyingVehicle, helicopter: flyingVehicle,
                       needsLanding: flyingVehicle && (game.activeCar?.altitude ?? 0) > 0)
        let selectedVehicle = game.drivenVehicle ?? nearby
        hud.setVehicleName(selectedVehicle.map { id in
            let name = id == .cityCar ? city.primaryVehicleName : id.displayName
            return game.isDriving ? "\(name) · \(game.vehicle(id).condition)%" : name
        })
        let blasterMenu = game.isNearWeaponShop && game.bossMission != nil
        hud.setShop(nearby: game.isNearLiptonShop || game.isNearWeaponShop,
                    canBuy: blasterMenu || (game.isNearWeaponShop ? game.canBuyWeapon : game.canBuyLipton),
                    message: purchaseMessageTime > 0 ? "Готово" : nil, weapon: game.isNearWeaponShop, blasterMenu: blasterMenu)
        hud.setBlasterName(game.isDriving ? nil : game.bossMission != nil ? game.selectedBlaster.displayName : nil)
        let outcome: CityHUD.Outcome = game.isVictory ? .won : (game.isGameOver ? .lost : .playing)
        let detail: String
        switch game.bossMission?.outcome {
        case .won:
            if let mission = game.bossMission {
                detail = "Годзилла побеждена! Спасено зданий: \(mission.standingCount)/\(mission.buildings.count). Награда: $\(mission.baseReward) + $\(mission.savedBuildingBonus) = $\(mission.reward)"
            } else { detail = "Задание выполнено!" }
        case .lostCity: detail = "Все здания разрушены."
        case .lostTime: detail = "Время вышло."
        default: detail = "Здоровье закончилось."
        }
        hud.setOutcome(outcome, detail: detail)
    }

    private func refreshCompanionMarkers() {
        companionMarkers.update(
            tolik: city.marker(for: .tolik, in: arView),
            roma: city.marker(for: .roma, in: arView)
        )
    }

    private func restart() {
        // The next frame interval can include time from the previous mission.
        resetClock = true
        gameAudio.resetMission()
        hud.resetInput()
        game = GameState(bossMissionEnabled: true)
        cameraYaw = 0
        cameraPitch = 0.28
        lookDelay = 0
        purchaseMessageTime = 0
        fps = 0
        city.reset()
        city.draw(game, yaw: cameraYaw, pitch: cameraPitch, delta: 0)
        refreshCompanionMarkers()
        refreshHUD()
    }

    private func clearInput() {
        movement = .zero
        fireHeld = false
        firePressed = false
        interactPressed = false
    }
}

private extension VehicleID {
    var displayName: String {
        switch self {
        case .cityCar: "Городская машина"
        case .ferrari: "Ferrari"
        case .gelandewagen: "Гелендваген"
        case .lada: "Lada"
        case .zhiguli: "Жигули"
        case .bentley: "Bentley"
        case .monsterJeep: "Огромный джип"
        case .tank: "Танк"
        case .helicopter: "Вертолёт · отпусти газ для посадки"
        }
    }
}
