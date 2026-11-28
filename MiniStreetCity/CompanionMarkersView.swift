import UIKit

final class CompanionMarkersView: UIView {
    private let tolikBadge = CompanionBadge(
        name: "Толик", accent: UIColor(red: 1, green: 0.76, blue: 0.37, alpha: 1))
    private let romaBadge = CompanionBadge(
        name: "Рома", accent: UIColor(red: 0.48, green: 0.84, blue: 1, alpha: 1))
    private var tolikPoint: CGPoint?
    private var romaPoint: CGPoint?

    override init(frame: CGRect = .zero) {
        super.init(frame: frame)
        isOpaque = false
        isUserInteractionEnabled = false
        clipsToBounds = true
        layer.addSublayer(tolikBadge.leader)
        layer.addSublayer(romaBadge.leader)
        addSubview(tolikBadge)
        addSubview(romaBadge)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(tolik: CGPoint?, roma: CGPoint?) {
        guard tolikPoint != tolik || romaPoint != roma else { return }
        tolikPoint = tolik
        romaPoint = roma
        positionBadges()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        tolikBadge.leader.frame = bounds
        romaBadge.leader.frame = bounds
        positionBadges()
    }

    private func positionBadges() {
        let viewport = safeAreaLayoutGuide.layoutFrame.insetBy(dx: 6, dy: 6)
        var tolik = placement(at: tolikPoint, size: tolikBadge.bounds.size, viewport: viewport)
        var roma = placement(at: romaPoint, size: romaBadge.bounds.size, viewport: viewport)
        if let left = tolik, let right = roma, left.frame.insetBy(dx: -3, dy: -2).intersects(right.frame) {
            if left.anchor.x <= right.anchor.x {
                (tolik, roma) = separated(left, right, viewport: viewport)
            } else {
                (roma, tolik) = separated(right, left, viewport: viewport)
            }
        }
        tolikBadge.place(tolik)
        romaBadge.place(roma)
    }

    private func placement(at point: CGPoint?, size: CGSize, viewport: CGRect) -> CompanionBadge.Placement? {
        guard let point, point.x.isFinite, point.y.isFinite,
            bounds.contains(point), viewport.width >= size.width, viewport.height >= size.height
        else { return nil }

        let gap: CGFloat = 7
        let above = point.y - size.height - gap
        let preferredY = above >= viewport.minY ? above : point.y + gap
        let origin = CGPoint(
            x: min(max(viewport.minX, point.x - size.width / 2), viewport.maxX - size.width),
            y: min(max(viewport.minY, preferredY), viewport.maxY - size.height))
        return .init(anchor: point, frame: CGRect(origin: origin, size: size))
    }

    private func separated(
        _ left: CompanionBadge.Placement, _ right: CompanionBadge.Placement, viewport: CGRect
    ) -> (CompanionBadge.Placement, CompanionBadge.Placement) {
        let gap: CGFloat = 5
        let width = left.frame.width + right.frame.width + gap
        guard width <= viewport.width else { return (left, right) }
        let center = (left.anchor.x + right.anchor.x) / 2
        let start = min(max(viewport.minX, center - width / 2), viewport.maxX - width)
        var first = left
        var second = right
        first.frame.origin.x = start
        second.frame.origin.x = first.frame.maxX + gap
        return (first, second)
    }
}

private final class CompanionBadge: UIView {
    struct Placement {
        let anchor: CGPoint
        var frame: CGRect
    }

    let leader = CAShapeLayer()

    init(name: String, accent: UIColor) {
        let title = UILabel()
        title.font = .systemFont(ofSize: 13, weight: .bold)
        title.textColor = .white
        title.text = name
        let titleSize = title.intrinsicContentSize
        let width = ceil(titleSize.width) + 24
        let height: CGFloat = 23
        super.init(frame: CGRect(x: 0, y: 0, width: width, height: height))

        backgroundColor = UIColor(red: 0.06, green: 0.11, blue: 0.17, alpha: 0.96)
        layer.cornerRadius = height / 2
        layer.borderWidth = 1
        layer.borderColor = accent.cgColor
        isHidden = true

        let marker = UIView(frame: CGRect(x: 8, y: (height - 6) / 2, width: 6, height: 6))
        marker.backgroundColor = accent
        marker.layer.cornerRadius = 3
        addSubview(marker)

        title.frame = CGRect(x: 18, y: 0, width: ceil(titleSize.width), height: height)
        addSubview(title)

        leader.strokeColor = accent.cgColor
        leader.fillColor = nil
        leader.lineWidth = 1.5
        leader.lineCap = .round
        leader.isHidden = true
        leader.actions = ["path": NSNull(), "hidden": NSNull()]
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func place(_ placement: Placement?) {
        guard let placement else {
            isHidden = true
            leader.isHidden = true
            return
        }
        frame = placement.frame
        isHidden = false
        let startsAbove = frame.midY < placement.anchor.y
        let start = CGPoint(
            x: min(max(frame.minX + 8, placement.anchor.x), frame.maxX - 8),
            y: startsAbove ? frame.maxY - 1 : frame.minY + 1)
        let path = UIBezierPath()
        path.move(to: start)
        path.addLine(to: placement.anchor)
        leader.path = path.cgPath
        leader.isHidden = false
    }
}
