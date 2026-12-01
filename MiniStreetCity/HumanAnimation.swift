import Foundation
import RealityKit

@MainActor
final class HumanAnimation {
    private enum Pose: String {
        case idle, walk, run, seated, enter, exit

        var loops: Bool { self != .enter && self != .exit }
    }

    let entity: Entity
    private let animator: Entity
    private let clips: [Pose: AnimationResource]
    private var pose: Pose?
    private var playback: AnimationPlaybackController?

    init?(_ name: String) {
        guard let url = Bundle.main.url(forResource: name, withExtension: "usdz"),
              let entity = try? Entity.load(contentsOf: url),
              let animator = Self.animatedEntity(in: entity),
              let source = animator.availableAnimations.first else { return nil }
        self.entity = entity
        self.animator = animator

        let ranges: [Pose: ClosedRange<TimeInterval>] = [
            .idle: 0...3.2,
            .walk: 7...(7 + 32.0 / 30),
            .run: 14...(14 + 22.0 / 30),
            .seated: name == "danya" ? 21...25 : 21...27,
            .enter: 28...29.8,
            .exit: 35...36.8,
        ]
        var clips: [Pose: AnimationResource] = [:]
        for (pose, range) in ranges {
            let view = AnimationView(
                source: source.definition, name: pose.rawValue, bindTarget: nil,
                blendLayer: 0, repeatMode: pose.loops ? .repeat : .none, fillMode: .forwards,
                trimStart: range.lowerBound, trimEnd: range.upperBound,
                trimDuration: nil, offset: 0, delay: 0, speed: 1
            )
            guard let animation = try? AnimationResource.generate(with: view) else { return nil }
            clips[pose] = animation
        }
        self.clips = clips
    }

    func update(walkingSpeed: Float, seated: Bool) {
        let next: Pose
        switch walkingSpeed {
        case _ where seated: next = .seated
        case ..<0.12: next = .idle
        case ..<2.55: next = .walk
        default: next = .run
        }
        if next != pose, let clip = clips[next] {
            playback = animator.playAnimation(clip, transitionDuration: pose == nil ? 0 : 0.22)
            pose = next
        }
        switch next {
        case .walk: playback?.speed = max(0.25, min(1.65, walkingSpeed / 1.45))
        case .run: playback?.speed = max(0.72, min(1.45, walkingSpeed / 4.1))
        default: playback?.speed = 1
        }
    }

    func startBoarding(entering: Bool) {
        let next: Pose = entering ? .enter : .exit
        guard let clip = clips[next] else { return }
        pose = next
        playback = animator.playAnimation(clip, transitionDuration: 0.10, startsPaused: true)
    }

    func advanceBoarding(to time: Float) {
        playback?.time = TimeInterval(time)
    }

    private static func animatedEntity(in entity: Entity) -> Entity? {
        if !entity.availableAnimations.isEmpty { return entity }
        for child in entity.children {
            if let animated = animatedEntity(in: child) { return animated }
        }
        return nil
    }
}
