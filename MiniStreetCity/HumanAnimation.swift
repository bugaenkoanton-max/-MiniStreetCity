import Foundation
import GameCore
import RealityKit

@MainActor
final class HumanAnimation {
    let entity: Entity
    private let animator: Entity
    private let clips: [CharacterPose: AnimationResource]
    private var pose: CharacterPose?
    private var playback: AnimationPlaybackController?

#if DEBUG && targetEnvironment(simulator)
    private(set) var movingStrideTransfers = 0
#endif

    init?(_ name: String) {
        guard let url = Bundle.main.url(forResource: name, withExtension: "usdz"),
              let entity = try? Entity.load(contentsOf: url),
              let animator = Self.animatedEntity(in: entity),
              let source = animator.availableAnimations.first else { return nil }
        self.entity = entity
        self.animator = animator

        let ranges: [CharacterPose: ClosedRange<TimeInterval>] = [
            .idle: 0...3.2,
            .walk: 7...(7 + CharacterPose.walkDuration),
            .run: 14...(14 + CharacterPose.runDuration),
            .seated: name == "danya" ? 21...25 : 21...27,
            .enter: 28...29.8,
            .exit: 35...36.8,
        ]
        var clips: [CharacterPose: AnimationResource] = [:]
        for (pose, range) in ranges {
            let view = AnimationView(
                source: source.definition, name: pose.rawValue, bindTarget: nil,
                blendLayer: 0, repeatMode: pose == .enter || pose == .exit ? .none : .repeat, fillMode: .forwards,
                trimStart: range.lowerBound, trimEnd: range.upperBound,
                trimDuration: nil, offset: 0, delay: 0, speed: 1
            )
            guard let animation = try? AnimationResource.generate(with: view) else { return nil }
            clips[pose] = animation
        }
        self.clips = clips
    }

    func update(walkingSpeed: Float, height: Float, seated: Bool) {
        let next: CharacterPose = seated ? .seated : .onFoot(speed: walkingSpeed, previous: pose)
        if next != pose, let clip = clips[next] {
            let changesGait = (pose == .walk && next == .run) || (pose == .run && next == .walk)
            let strideTime = changesGait ? playback.flatMap { next.timeMatchingStride(of: pose, at: $0.time) } : nil
            let controller = animator.playAnimation(clip, transitionDuration: pose == nil ? 0 : 0.22)
            if let strideTime {
                controller.time = strideTime
#if DEBUG && targetEnvironment(simulator)
                if strideTime > 0, abs(controller.time - strideTime) < 1.0 / 30 {
                    movingStrideTransfers += 1
                }
#endif
            }
            playback = controller
            pose = next
        }
        if let playback {
            let rate = next.playbackRate(speed: walkingSpeed, height: height)
            if playback.speed != rate { playback.speed = rate }
        }
    }

    func startBoarding(entering: Bool) {
        let next: CharacterPose = entering ? .enter : .exit
        guard let clip = clips[next] else { return }
        pose = next
        playback = animator.playAnimation(clip, transitionDuration: 0.10, startsPaused: true)
    }

    func advanceBoarding(to time: Float) {
        playback?.time = TimeInterval(time)
    }

    func resetForMission() {
        playback?.stop()
        playback = nil
        pose = nil
    }

    private static func animatedEntity(in entity: Entity) -> Entity? {
        if !entity.availableAnimations.isEmpty { return entity }
        for child in entity.children {
            if let animated = animatedEntity(in: child) { return animated }
        }
        return nil
    }
}
