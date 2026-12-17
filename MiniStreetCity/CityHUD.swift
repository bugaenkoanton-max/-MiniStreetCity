import GameCore
import UIKit

private enum HUDPalette {
    static let panel = UIColor(red: 0.04, green: 0.08, blue: 0.13, alpha: 0.92)
    static let border = UIColor(red: 0.64, green: 0.76, blue: 0.85, alpha: 0.48)
    static let text = UIColor(red: 0.93, green: 0.96, blue: 0.99, alpha: 1)
    static let muted = UIColor(red: 0.73, green: 0.81, blue: 0.88, alpha: 1)
    static let mint = UIColor(red: 0.44, green: 0.91, blue: 0.77, alpha: 1)
    static let gold = UIColor(red: 1, green: 0.79, blue: 0.40, alpha: 1)
    static let coral = UIColor(red: 1, green: 0.56, blue: 0.43, alpha: 1)
    static let ink = UIColor(red: 0.10, green: 0.12, blue: 0.16, alpha: 1)
}

final class CityHUD: UIView {
    enum Outcome: Equatable {
        case playing
        case won
        case lost
    }

    var onMove: ((SIMD2<Float>) -> Void)?
    var onLook: ((SIMD2<Float>) -> Void)?
    var onFire: ((Bool) -> Void)?
    var onInteract: (() -> Void)?
    var onBuyLipton: (() -> Void)?
    var onRestart: (() -> Void)?
    var onInputReset: (() -> Void)?

    private let joystick = JoystickView(frame: .zero)
    private let lookSurface = CameraSwipeView(frame: .zero)
    private let reticle = AimReticle(frame: .zero)
    private let movementCaption = CaptionPill(title: "Движение")
    private let lookCaption = CaptionPill(title: "Свайп для обзора", icon: "hand.draw")
    private let vehicleCaption = CaptionPill(title: "")

    private let cashReadout = HUDReadout(title: "Деньги", icon: "banknote.fill", tint: HUDPalette.gold)
    private let healthReadout = HUDReadout(title: "Здоровье", icon: "heart.fill", tint: HUDPalette.mint)
    private let dronesReadout = HUDReadout(
        title: "Здоровье Годзиллы", icon: "heart.fill", suffix: "ГОДЗИЛЛА", tint: HUDPalette.coral)
    private let pickupsReadout = HUDReadout(
        title: "Уцелевшие здания", icon: "building.2.fill", suffix: "ГОРОД", tint: HUDPalette.gold)
    private let timerReadout = HUDReadout(title: "До конца миссии", icon: "clock.fill", tint: HUDPalette.gold)
    private let fpsReadout = HUDReadout(title: "Кадров в секунду", suffix: "FPS", tint: HUDPalette.text)

    private let fireButton = HUDButton(title: "Огонь", icon: "scope", tint: HUDPalette.coral, prominent: true)
    private let carButton = HUDButton(title: "Сесть", icon: "car.side.fill", tint: HUDPalette.mint)
    private let shopButton = UIButton(type: .system)
    private let shopMessage = UILabel()
    private let outcomeOverlay = UIView()
    private let outcomeTitle = UILabel()
    private let outcomeDetail = UILabel()
    private let restartButton = UIButton(type: .system)

    private var isDriving = false
    private var nearbyVehicle: VehicleID?
    private var isTank = false
    private var isHelicopter = false
    private var needsLanding = false
    private var canEnterCar = false
    private var canExitCar = false
    private var canStopCar = false
    private var isFireHeld = false
    private var displayedOutcome: Outcome = .playing

    override init(frame: CGRect = .zero) {
        super.init(frame: frame)
        buildLayout()
        bindControls()
        updateControls()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        return hit === self ? nil : hit
    }

    private struct StatsSnapshot {
        let cash: Int
        let health: Int
        let fps: Int
        let bossHealth: Int
        let cityPercent: Int
        let seconds: Int
        let bossPhase: BossMission.Phase
    }

    private var displayedStats: StatsSnapshot?

    func setStats(cash: Int, health: Int, fps: Int, bossHealth: Int, cityPercent: Int, seconds: Int,
                  bossPhase: BossMission.Phase = .initial) {
        // Most values are unchanged on most frames. Compare the inputs before formatting or tinting.
        let previous = displayedStats
        if previous?.cash != cash { cashReadout.update("$\(cash)") }
        if previous?.health != health {
            healthReadout.update("\(health)%")
            healthReadout.setTint(health > 25 ? HUDPalette.mint : HUDPalette.coral)
        }
        if previous?.bossHealth != bossHealth { dronesReadout.update("\(bossHealth)%") }
        if previous?.bossPhase != bossPhase {
            dronesReadout.setTint(bossPhase == .desperate ? HUDPalette.coral : (bossPhase == .aggressive ? HUDPalette.gold : HUDPalette.mint))
        }
        if previous?.cityPercent != cityPercent { pickupsReadout.update("\(cityPercent)%") }
        if previous?.seconds != seconds {
            timerReadout.update(String(format: "%02d:%02d", seconds / 60, seconds % 60))
            timerReadout.setTint(seconds <= 60 ? HUDPalette.coral : HUDPalette.gold)
        }
        if previous?.fps != fps { fpsReadout.update(fps > 0 ? String(fps) : "—") }
        displayedStats = StatsSnapshot(cash: cash, health: health, fps: fps, bossHealth: bossHealth,
                                       cityPercent: cityPercent, seconds: seconds, bossPhase: bossPhase)
    }

    func setDriving(_ driving: Bool, nearby: VehicleID?, canEnter: Bool, canExit: Bool, canStop: Bool,
                    tank: Bool = false, helicopter: Bool = false, needsLanding: Bool = false) {
        guard nearbyVehicle != nearby || isTank != tank || isDriving != driving || isHelicopter != helicopter ||
              self.needsLanding != needsLanding || canEnterCar != canEnter ||
              canExitCar != canExit || canStopCar != canStop else { return }
        // A held press belongs to the original vehicle and action.
        if carButton.isTracking, nearbyVehicle != nearby || canStopCar != canStop || isDriving != driving {
            carButton.cancelTracking(with: nil)
            carButton.isHighlighted = false
        }
        nearbyVehicle = nearby
        isDriving = driving
        isTank = tank
        isHelicopter = helicopter
        self.needsLanding = needsLanding
        canEnterCar = canEnter
        canExitCar = canExit
        canStopCar = canStop
        updateControls()
    }

    func setShop(nearby: Bool, canBuy: Bool, message: String?, weapon: Bool = false, blasterMenu: Bool = false) {
        let title = blasterMenu ? "Бластеры" : (weapon ? "Купить оружие · $\(GameState.weaponPrice)" : "Купить Lipton · $\(GameState.liptonPrice)")
        if shopButton.configuration?.title != title { shopButton.configuration?.title = title }
        if shopButton.isHidden == nearby { shopButton.isHidden = !nearby }
        if shopButton.isEnabled != canBuy { shopButton.isEnabled = canBuy }
        if shopMessage.text != message {
            shopMessage.text = message
            shopMessage.isHidden = message == nil
        }
    }

    func setBlasterName(_ name: String?) {
        fireButton.setDisplay(title: name ?? "Огонь", icon: "scope")
    }

    func setVehicleName(_ name: String?) {
        let hidden = name == nil
        if vehicleCaption.isHidden != hidden { vehicleCaption.isHidden = hidden }
        if let name { vehicleCaption.setTitle(name) }
    }

    func setOutcome(_ outcome: Outcome, detail: String = "") {
        guard displayedOutcome != outcome else { return }
        displayedOutcome = outcome
        let isPlaying = outcome == .playing

        switch outcome {
        case .playing:
            break
        case .won:
            outcomeTitle.text = "Задание выполнено"
            outcomeTitle.textColor = HUDPalette.mint
            outcomeDetail.text = detail
        case .lost:
            outcomeTitle.text = "Игра окончена"
            outcomeTitle.textColor = HUDPalette.coral
            outcomeDetail.text = detail
        }

        if !isPlaying {
            resetInput()
        }
        outcomeOverlay.isHidden = isPlaying
        updateControls()
        if !isPlaying {
            UIAccessibility.post(notification: .screenChanged, argument: outcomeTitle)
        }
    }

    func resetInput() {
        joystick.releaseTouch()
        lookSurface.releaseTouch()
        endFire()
        // Discard a pending touch-up before it can reach the next gameplay interval.
        for button in [fireButton, carButton, shopButton, restartButton] where button.isTracking {
            button.cancelTracking(with: nil)
            button.isHighlighted = false
        }
        onInputReset?()
    }

    private func updateControls() {
        let isPlaying = displayedOutcome == .playing
        let canFire = isPlaying && (!isDriving || isTank)
        if !canFire {
            endFire()
        }
        fireButton.isEnabled = canFire
        carButton.isEnabled = isPlaying && (isDriving ? canExitCar : canEnterCar || canStopCar)
        let mustLand = isDriving && isHelicopter && needsLanding
        carButton.setDisplay(
            title: mustLand ? "Посадка" : (isDriving ? "Выйти" : (canStopCar ? "Стоп" : "Сесть")),
            icon: mustLand ? "arrow.down.circle" : (isDriving ? "arrow.right.square" :
                (canStopCar ? "hand.raised.fill" : "car.side.fill"))
        )
        if mustLand {
            carButton.accessibilityHint = "Отпустите джойстик над свободным местом для посадки"
        } else if isDriving && !canExitCar {
            carButton.accessibilityHint = isHelicopter ? "Для выхода нужно свободное место рядом" :
                "Остановите машину на свободном месте"
        } else {
            carButton.accessibilityHint = nil
        }
        reticle.isHidden = !canFire
        movementCaption.setTitle(isDriving ? (isHelicopter ? "Полёт" : "Руль и газ") : "Движение")
    }

    private func buildLayout() {
        let leftReadouts = UIStackView(arrangedSubviews: [cashReadout, healthReadout])
        let rightReadouts = UIStackView(arrangedSubviews: [dronesReadout, pickupsReadout, timerReadout, fpsReadout])
        let actions = UIStackView(arrangedSubviews: [carButton, fireButton])
        for stack in [leftReadouts, rightReadouts, actions] {
            stack.spacing = 7
            stack.alignment = .center
        }
        leftReadouts.isUserInteractionEnabled = false
        rightReadouts.isUserInteractionEnabled = false

        let overlays: [UIView] = [
            lookSurface, reticle, leftReadouts, rightReadouts, movementCaption,
            joystick, lookCaption, vehicleCaption, actions, shopButton, shopMessage, outcomeOverlay,
        ]
        for overlay in overlays {
            overlay.translatesAutoresizingMaskIntoConstraints = false
            addSubview(overlay)
        }

        let safe = safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            lookSurface.topAnchor.constraint(equalTo: topAnchor),
            lookSurface.bottomAnchor.constraint(equalTo: bottomAnchor),
            lookSurface.trailingAnchor.constraint(equalTo: trailingAnchor),
            lookSurface.widthAnchor.constraint(equalTo: widthAnchor, multiplier: 0.55),

            reticle.centerXAnchor.constraint(equalTo: centerXAnchor),
            reticle.centerYAnchor.constraint(equalTo: centerYAnchor),
            reticle.widthAnchor.constraint(equalToConstant: 24),
            reticle.heightAnchor.constraint(equalToConstant: 24),

            leftReadouts.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 12),
            leftReadouts.topAnchor.constraint(equalTo: safe.topAnchor, constant: 10),
            rightReadouts.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -12),
            rightReadouts.topAnchor.constraint(equalTo: leftReadouts.topAnchor),

            movementCaption.centerXAnchor.constraint(equalTo: joystick.centerXAnchor),
            movementCaption.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -12),
            joystick.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 14),
            joystick.bottomAnchor.constraint(equalTo: movementCaption.topAnchor, constant: -5),
            joystick.widthAnchor.constraint(equalToConstant: 114),
            joystick.heightAnchor.constraint(equalTo: joystick.widthAnchor),

            actions.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -14),
            actions.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -18),
            actions.heightAnchor.constraint(equalTo: fireButton.heightAnchor),
            fireButton.widthAnchor.constraint(equalToConstant: 78),
            fireButton.heightAnchor.constraint(equalTo: fireButton.widthAnchor),
            carButton.widthAnchor.constraint(equalToConstant: 61),
            carButton.heightAnchor.constraint(equalTo: carButton.widthAnchor),
            lookCaption.trailingAnchor.constraint(equalTo: actions.leadingAnchor, constant: -13),
            lookCaption.bottomAnchor.constraint(equalTo: actions.topAnchor, constant: -7),
            vehicleCaption.trailingAnchor.constraint(equalTo: actions.trailingAnchor),
            vehicleCaption.bottomAnchor.constraint(equalTo: actions.topAnchor, constant: -7),

            shopButton.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            shopButton.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -12),
            shopButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
            shopMessage.centerXAnchor.constraint(equalTo: shopButton.centerXAnchor),
            shopMessage.bottomAnchor.constraint(equalTo: shopButton.topAnchor, constant: -6),
            shopMessage.widthAnchor.constraint(equalToConstant: 184),
            shopMessage.heightAnchor.constraint(equalToConstant: 27),

            outcomeOverlay.leadingAnchor.constraint(equalTo: leadingAnchor),
            outcomeOverlay.trailingAnchor.constraint(equalTo: trailingAnchor),
            outcomeOverlay.topAnchor.constraint(equalTo: topAnchor),
            outcomeOverlay.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

        var shopStyle = UIButton.Configuration.filled()
        shopStyle.title = "Купить Lipton · $\(GameState.liptonPrice)"
        shopStyle.image = UIImage(systemName: "cart.fill")
        shopStyle.imagePadding = 6
        shopStyle.baseBackgroundColor = HUDPalette.gold
        shopStyle.baseForegroundColor = HUDPalette.ink
        shopButton.configuration = shopStyle
        shopButton.isHidden = true
        vehicleCaption.isHidden = true
        shopMessage.isHidden = true
        shopMessage.textAlignment = .center
        shopMessage.font = .systemFont(ofSize: 14, weight: .semibold)
        shopMessage.textColor = HUDPalette.text
        shopMessage.backgroundColor = HUDPalette.panel
        shopMessage.layer.cornerRadius = 8
        shopMessage.clipsToBounds = true

        buildOutcomeCard()
    }

    private func buildOutcomeCard() {
        outcomeOverlay.backgroundColor = UIColor.black.withAlphaComponent(0.70)
        outcomeOverlay.isHidden = true
        outcomeOverlay.accessibilityViewIsModal = true

        let card = UIView()
        card.backgroundColor = HUDPalette.panel.withAlphaComponent(1)
        card.layer.cornerRadius = 20
        card.layer.borderWidth = 1
        card.layer.borderColor = HUDPalette.border.cgColor
        card.translatesAutoresizingMaskIntoConstraints = false
        outcomeOverlay.addSubview(card)

        outcomeTitle.font = .systemFont(ofSize: 25, weight: .bold)
        outcomeTitle.adjustsFontSizeToFitWidth = true
        outcomeTitle.minimumScaleFactor = 0.75
        outcomeTitle.textAlignment = .center
        outcomeTitle.accessibilityTraits.insert(.header)

        outcomeDetail.font = .systemFont(ofSize: 14, weight: .medium)
        outcomeDetail.textColor = HUDPalette.muted
        outcomeDetail.textAlignment = .center
        outcomeDetail.numberOfLines = 2

        var buttonStyle = UIButton.Configuration.filled()
        buttonStyle.title = "Играть снова"
        buttonStyle.baseBackgroundColor = HUDPalette.mint
        buttonStyle.baseForegroundColor = HUDPalette.ink
        buttonStyle.cornerStyle = .medium
        restartButton.configuration = buttonStyle

        let content = UIStackView(arrangedSubviews: [outcomeTitle, outcomeDetail, restartButton])
        content.axis = .vertical
        content.spacing = 9
        content.setCustomSpacing(15, after: outcomeDetail)
        content.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(content)

        let preferredWidth = card.widthAnchor.constraint(equalToConstant: 310)
        preferredWidth.priority = .defaultHigh
        NSLayoutConstraint.activate([
            card.centerXAnchor.constraint(equalTo: safeAreaLayoutGuide.centerXAnchor),
            card.centerYAnchor.constraint(equalTo: safeAreaLayoutGuide.centerYAnchor),
            card.leadingAnchor.constraint(greaterThanOrEqualTo: safeAreaLayoutGuide.leadingAnchor, constant: 16),
            card.trailingAnchor.constraint(lessThanOrEqualTo: safeAreaLayoutGuide.trailingAnchor, constant: -16),
            preferredWidth,
            content.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 20),
            content.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -20),
            content.topAnchor.constraint(equalTo: card.topAnchor, constant: 16),
            content.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -16),
            restartButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
        ])
    }

    private func bindControls() {
        joystick.onMove = { [weak self] direction in self?.onMove?(direction) }
        lookSurface.onDelta = { [weak self] delta in
            guard let self else { return }
            if !lookCaption.isHidden {
                lookCaption.isHidden = true
            }
            onLook?(delta)
        }

        fireButton.addTarget(self, action: #selector(beginFire), for: .touchDown)
        fireButton.addTarget(self, action: #selector(endFire), for: [.touchUpInside, .touchUpOutside, .touchCancel])
        fireButton.onAccessibleActivate = { [weak self] in
            self?.beginFire()
            self?.endFire()
        }
        carButton.addTarget(self, action: #selector(interact), for: .touchUpInside)
        shopButton.addTarget(self, action: #selector(buyLipton), for: .touchUpInside)
        restartButton.addTarget(self, action: #selector(restart), for: .touchUpInside)
    }

    @objc private func beginFire() {
        guard !isFireHeld, fireButton.isEnabled else { return }
        isFireHeld = true
        onFire?(true)
    }

    @objc private func endFire() {
        guard isFireHeld else { return }
        isFireHeld = false
        onFire?(false)
    }

    @objc private func interact() {
        onInteract?()
    }

    @objc private func buyLipton() {
        onBuyLipton?()
    }

    @objc private func restart() {
        onRestart?()
    }
}

private final class HUDReadout: UIView {
    private let valueLabel = UILabel()
    private let iconView = UIImageView()
    private let suffix: String?

    init(title: String, icon: String? = nil, suffix: String? = nil, tint: UIColor) {
        self.suffix = suffix
        super.init(frame: .zero)

        backgroundColor = HUDPalette.panel
        layer.borderColor = HUDPalette.border.cgColor
        layer.borderWidth = 1
        layer.cornerRadius = 9
        isAccessibilityElement = true
        accessibilityLabel = title
        accessibilityTraits = .updatesFrequently

        valueLabel.font = .monospacedDigitSystemFont(ofSize: 15, weight: .semibold)
        valueLabel.textColor = HUDPalette.text
        valueLabel.textAlignment = .center
        valueLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        let content = UIStackView()
        content.axis = .horizontal
        content.alignment = .center
        content.spacing = 5
        content.translatesAutoresizingMaskIntoConstraints = false
        if let icon {
            iconView.image = UIImage(
                systemName: icon, withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .semibold))
            iconView.contentMode = .scaleAspectFit
            content.addArrangedSubview(iconView)
            iconView.widthAnchor.constraint(equalToConstant: 15).isActive = true
        }
        content.addArrangedSubview(valueLabel)
        if let suffix {
            let unitLabel = UILabel()
            unitLabel.text = suffix
            unitLabel.font = .systemFont(ofSize: 9, weight: .heavy)
            unitLabel.textColor = HUDPalette.muted
            content.addArrangedSubview(unitLabel)
        }
        addSubview(content)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 32),
            content.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 9),
            content.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -9),
            content.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        setTint(tint)
        update(suffix == nil ? "0" : "—")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setTint(_ color: UIColor) {
        guard iconView.tintColor != color else { return }
        iconView.tintColor = color
    }

    func update(_ value: String) {
        guard valueLabel.text != value else { return }
        valueLabel.text = value
        accessibilityValue = value
    }
}

private final class CaptionPill: UIView {
    private let label = UILabel()

    init(title: String, icon: String? = nil) {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        backgroundColor = HUDPalette.panel
        layer.cornerRadius = 11
        label.text = title
        label.font = .systemFont(ofSize: 10, weight: .semibold)
        label.textColor = HUDPalette.muted

        let content = UIStackView()
        content.alignment = .center
        content.spacing = 4
        content.translatesAutoresizingMaskIntoConstraints = false
        if let icon {
            let image = UIImageView(
                image: UIImage(
                    systemName: icon, withConfiguration: UIImage.SymbolConfiguration(pointSize: 10, weight: .semibold)))
            image.tintColor = HUDPalette.muted
            image.contentMode = .scaleAspectFit
            content.addArrangedSubview(image)
        }
        content.addArrangedSubview(label)
        addSubview(content)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 22),
            content.centerYAnchor.constraint(equalTo: centerYAnchor),
            content.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            content.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setTitle(_ title: String) {
        guard label.text != title else { return }
        label.text = title
    }
}

private final class HUDButton: UIButton {
    var onAccessibleActivate: (() -> Void)?

    private let iconView = UIImageView()
    private let caption = UILabel()
    private let accent: UIColor
    private let prominent: Bool
    private var iconName: String?

    init(title: String, icon: String, tint: UIColor, prominent: Bool = false) {
        accent = tint
        self.prominent = prominent
        super.init(frame: .zero)
        iconView.contentMode = .scaleAspectFit
        caption.font = .systemFont(ofSize: prominent ? 12 : 10, weight: .bold)
        caption.textAlignment = .center
        caption.adjustsFontSizeToFitWidth = true
        caption.minimumScaleFactor = 0.8

        let content = UIStackView(arrangedSubviews: [iconView, caption])
        content.axis = .vertical
        content.alignment = .center
        content.spacing = 4
        content.isUserInteractionEnabled = false
        content.accessibilityElementsHidden = true
        content.translatesAutoresizingMaskIntoConstraints = false
        addSubview(content)

        let iconSize: CGFloat = prominent ? 26 : 19
        NSLayoutConstraint.activate([
            content.centerXAnchor.constraint(equalTo: centerXAnchor),
            content.centerYAnchor.constraint(equalTo: centerYAnchor),
            content.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -10),
            iconView.widthAnchor.constraint(equalToConstant: iconSize + 4),
            iconView.heightAnchor.constraint(equalToConstant: iconSize),
        ])

        layer.borderWidth = prominent ? 2 : 1
        setDisplay(title: title, icon: icon)
        updateStyle()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isHighlighted: Bool {
        didSet { updateStyle() }
    }

    override var isEnabled: Bool {
        didSet { updateStyle() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = bounds.height / 2
    }

    override func accessibilityActivate() -> Bool {
        if let onAccessibleActivate, isEnabled {
            onAccessibleActivate()
            return true
        }
        return super.accessibilityActivate()
    }

    func setDisplay(title: String, icon: String) {
        if caption.text != title {
            caption.text = title
            accessibilityLabel = title
        }
        if iconName != icon {
            iconName = icon
            let configuration = UIImage.SymbolConfiguration(pointSize: prominent ? 23 : 17, weight: .semibold)
            iconView.image = UIImage(systemName: icon, withConfiguration: configuration)
        }
    }

    private func updateStyle() {
        let foreground: UIColor
        if !isEnabled {
            foreground = HUDPalette.muted.withAlphaComponent(0.64)
            backgroundColor = HUDPalette.panel.withAlphaComponent(0.62)
            layer.borderColor = HUDPalette.border.cgColor
        } else if prominent {
            foreground = HUDPalette.ink
            backgroundColor = isHighlighted ? HUDPalette.text : accent
            layer.borderColor = HUDPalette.text.withAlphaComponent(0.76).cgColor
        } else {
            foreground = isHighlighted ? HUDPalette.ink : accent
            backgroundColor = isHighlighted ? accent : HUDPalette.panel
            layer.borderColor = accent.withAlphaComponent(0.86).cgColor
        }
        iconView.tintColor = foreground
        caption.textColor = foreground
    }
}

private final class AimReticle: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        isUserInteractionEnabled = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draw(_ rect: CGRect) {
        let middle = CGPoint(x: bounds.midX, y: bounds.midY)
        let ring = UIBezierPath(arcCenter: middle, radius: 5, startAngle: 0, endAngle: .pi * 2, clockwise: true)
        ring.lineWidth = 2.5
        UIColor.black.withAlphaComponent(0.63).setStroke()
        ring.stroke()
        ring.lineWidth = 1
        HUDPalette.text.withAlphaComponent(0.80).setStroke()
        ring.stroke()
    }
}

private final class JoystickView: UIView {
    var onMove: ((SIMD2<Float>) -> Void)?

    private var activeTouch: UITouch?
    private var thumbOffset = CGPoint.zero
    private let travel: CGFloat = 34

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        hypot(point.x - bounds.midX, point.y - bounds.midY) <= bounds.width / 2
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard activeTouch == nil, let touch = touches.first else { return }
        activeTouch = touch
        update(with: touch.location(in: self))
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let activeTouch, touches.contains(activeTouch) else { return }
        update(with: activeTouch.location(in: self))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let activeTouch, touches.contains(activeTouch) else { return }
        releaseTouch()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchesEnded(touches, with: event)
    }

    func releaseTouch() {
        activeTouch = nil
        thumbOffset = .zero
        onMove?(.zero)
        setNeedsDisplay()
    }

    private func update(with point: CGPoint) {
        let dx = point.x - bounds.midX
        let dy = point.y - bounds.midY
        let distance = hypot(dx, dy)
        let scale = distance > travel ? travel / distance : 1
        thumbOffset = CGPoint(x: dx * scale, y: dy * scale)

        let magnitude = min(distance / travel, 1)
        let deadZone: CGFloat = 0.10
        if magnitude > deadZone {
            let outputScale = (magnitude - deadZone) / ((1 - deadZone) * distance)
            onMove?(SIMD2(Float(dx * outputScale), Float(-dy * outputScale)))
        } else {
            onMove?(.zero)
        }
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let outer = UIBezierPath(ovalIn: bounds.insetBy(dx: 2, dy: 2))
        HUDPalette.panel.withAlphaComponent(0.78).setFill()
        outer.fill()
        HUDPalette.border.setStroke()
        outer.lineWidth = 1.2
        outer.stroke()

        let inner = UIBezierPath(ovalIn: bounds.insetBy(dx: 11, dy: 11))
        HUDPalette.mint.withAlphaComponent(0.25).setStroke()
        inner.lineWidth = 1
        inner.stroke()

        let marks = UIBezierPath()
        for direction in [
            CGPoint(x: 1, y: 0), CGPoint(x: -1, y: 0),
            CGPoint(x: 0, y: 1), CGPoint(x: 0, y: -1),
        ] {
            marks.move(to: CGPoint(x: center.x + direction.x * 45, y: center.y + direction.y * 45))
            marks.addLine(to: CGPoint(x: center.x + direction.x * 51, y: center.y + direction.y * 51))
        }
        HUDPalette.mint.withAlphaComponent(0.64).setStroke()
        marks.lineWidth = 2
        marks.lineCapStyle = .round
        marks.stroke()

        let thumbCenter = CGPoint(x: center.x + thumbOffset.x, y: center.y + thumbOffset.y)
        let thumb = UIBezierPath(ovalIn: CGRect(x: thumbCenter.x - 20, y: thumbCenter.y - 20, width: 40, height: 40))
        HUDPalette.mint.withAlphaComponent(activeTouch == nil ? 0.27 : 0.86).setFill()
        HUDPalette.mint.withAlphaComponent(0.82).setStroke()
        thumb.lineWidth = 1.2
        thumb.fill()
        thumb.stroke()
    }
}

private final class CameraSwipeView: UIView {
    var onDelta: ((SIMD2<Float>) -> Void)?

    private var activeTouch: UITouch?
    private var previousPoint: CGPoint?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard activeTouch == nil, let touch = touches.first else { return }
        activeTouch = touch
        previousPoint = touch.location(in: self)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let activeTouch, touches.contains(activeTouch) else { return }
        update(with: activeTouch)
    }

    private func update(with touch: UITouch) {
        guard let previousPoint else { return }
        let point = touch.location(in: self)
        self.previousPoint = point
        if point != previousPoint {
            onDelta?(SIMD2(Float(point.x - previousPoint.x), Float(point.y - previousPoint.y)))
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let activeTouch, touches.contains(activeTouch) else { return }
        // A quick swipe can deliver its last displacement only at lift-off.
        update(with: activeTouch)
        releaseTouch()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let activeTouch, touches.contains(activeTouch) else { return }
        releaseTouch()
    }

    func releaseTouch() {
        activeTouch = nil
        previousPoint = nil
    }
}
