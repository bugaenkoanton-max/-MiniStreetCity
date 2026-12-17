#!/usr/bin/env bash
# Compile the unchanged app source against isolated Swift doubles. No audio device or iOS SDK.
# Usage: Tools/check-game-audio.sh [path/to/GameAudio.swift]
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
source_file="${1:-$root/MiniStreetCity/GameAudio.swift}"
work="$(mktemp -d "${TMPDIR:-/tmp}/msc-audio.XXXXXXXX")"
trap 'rm -rf "$work"' EXIT

cat > "$work/GameCore.swift" <<'SWIFT'
public enum VehicleID { case cityCar, tank, helicopter }
public enum GameEvent { case shot(Int, Int, Bool) }
public struct BossMission {
    public var attackSerial = 1, playerAttackSerial = 0, standingCount = 2
    public var warningPosition: SIMD2<Float>?
    public var position = SIMD2<Float>.zero
    public init() {}
}
SWIFT

cat > "$work/AVFoundation.swift" <<'SWIFT'
import Foundation

enum TemporaryFailure: Error { case unavailable }

@MainActor public final class AVAudioSession {
    public enum Category { case ambient }
    public enum Mode { case `default` }
    private static let instance = AVAudioSession()
    public static func sharedInstance() -> AVAudioSession { instance }
    public var failures = 0
    public private(set) var attempts = 0
    public private(set) var configured = false
    public func setCategory(_ category: Category, mode: Mode) throws {
        attempts += 1
        if failures > 0 {
            failures -= 1
            throw TemporaryFailure.unavailable
        }
        configured = true
    }
    public func reset() {
        attempts = 0
        failures = 0
        configured = false
        AVAudioPlayer.created = []
        AVAudioPlayer.initializations = 0
        AVAudioPlayer.fault = nil
        AVAudioPlayer.blockedEffect = nil
    }
}

@MainActor public final class AVAudioPlayer {
    public enum Fault: CaseIterable { case create, prepare, start }
    public static var fault: Fault?
    public static var blockedEffect: AVAudioPlayer?
    public static var created: [AVAudioPlayer] = []
    public static var initializations = 0
    public let data: Data
    public private(set) var gainWrites = 0, rateWrites = 0
    public var volume: Float = 1 { didSet { gainWrites += 1 } }
    public var rate: Float = 1 { didSet { rateWrites += 1 } }
    public var currentTime: Double = 0
    public var numberOfLoops = 0, plays = 0
    public var enableRate = false, isPlaying = false
    public init(data: Data) throws {
        Self.initializations += 1
        guard AVAudioSession.sharedInstance().configured else { throw TemporaryFailure.unavailable }
        if Self.fault == .create && Self.initializations == 1 { throw TemporaryFailure.unavailable }
        self.data = data
        Self.created.append(self)
    }
    @discardableResult public func prepareToPlay() -> Bool {
        !(Self.fault == .prepare && self === Self.created.first)
    }
    @discardableResult public func play() -> Bool {
        plays += 1
        if self === Self.blockedEffect || (Self.fault == .start && self === Self.created.first) { return false }
        isPlaying = true
        return true
    }
    public func stop() { isPlaying = false }
}
SWIFT

cat > "$work/Checks.swift" <<'SWIFT'
import AVFoundation
import GameCore
import Foundation

@main @MainActor struct Checks {
    static let session = AVAudioSession.sharedInstance()
    static var failures = 0
    static func check(_ ok: Bool, _ message: String) {
        if !ok { failures += 1; print("FAIL: " + message) }
    }
    static func drive(_ audio: GameAudio, playing: Bool = true) {
        audio.update(vehicle: .cityCar, speed: 10, altitude: 0, playing: playing, delta: 1 / 60)
    }
    static func sessionRecovery() {
        session.reset()
        let audio = GameAudio()
        session.failures = 1
        for _ in 0..<90 { drive(audio) }
        check(session.attempts == 1, "retried before cooldown")
        check(AVAudioPlayer.initializations == 0, "built players after category failed")
        for _ in 0..<60 { drive(audio) }
        let players = AVAudioPlayer.created
        let running = players.filter { $0.isPlaying && $0.numberOfLoops == -1 }
        print("after stop: attempts=\(session.attempts), players=\(players.count), loops=\(running.count)")
        check(session.attempts == 2 && players.count == 1, "session did not recover with only the requested voice")
        check(running.count == 1 && running.first?.plays == 1, "loop did not resume exactly once")
        let attempts = session.attempts, initializations = AVAudioPlayer.initializations
        audio.stop()
        drive(audio)
        check(session.attempts == attempts && AVAudioPlayer.initializations == initializations, "healthy setup was rebuilt")
    }
    static func gameplayReturn() {
        session.reset()
        let audio = GameAudio()
        session.failures = 2
        audio.play([.shot(0, 0, false)], vehicle: nil)
        for _ in 0..<60 { drive(audio, playing: false) }
        check(session.attempts == 1, "retry while inactive")
        for _ in 0..<90 { drive(audio) }
        check(session.attempts == 2, "one retry on false-to-true transition")
        audio.resetMission()
        audio.update(vehicle: nil, speed: 0, altitude: 0, playing: true, delta: 1 / 60)
        audio.play([.shot(0, 0, true)], vehicle: nil)
        let effects = AVAudioPlayer.created.filter { $0.isPlaying && $0.numberOfLoops == 0 }
        print("return and reset: attempts=\(session.attempts), effects=\(effects.count)")
        check(session.attempts == 3 && effects.count == 2, "on-foot effects did not recover")
    }
    static func playerRecovery() {
        for fault in AVAudioPlayer.Fault.allCases {
            session.reset()
            AVAudioPlayer.fault = fault
            let audio = GameAudio()
            for _ in 0..<90 { drive(audio) }
            let starts = AVAudioPlayer.created.reduce(0) { $0 + $1.plays }
            check(starts == (fault == .start ? 1 : 0), "unexpected playback attempts for \(fault)")
            audio.play([.shot(0, 0, true)], vehicle: nil)
            let effects = AVAudioPlayer.created.filter { $0.isPlaying && $0.numberOfLoops == 0 }
            check(effects.count == 2, "failed road voice silenced healthy effects")
            AVAudioPlayer.fault = nil
            audio.stop()
            for _ in 0..<90 { drive(audio) }
            let loops = AVAudioPlayer.created.filter { $0.isPlaying && $0.numberOfLoops == -1 }
            print("player \(fault): starts before stop=\(starts), total inits=\(AVAudioPlayer.initializations), resumed loops=\(loops.count)")
            check(loops.count == 1 && loops.first?.plays == 1, "expected one clean loop start after \(fault)")
            check(session.attempts == 1 && AVAudioPlayer.initializations == 4, "only replace failed voice")
            audio.play([.shot(0, 0, true)], vehicle: nil)
            check(effects.allSatisfy { $0.plays == 2 }, "recreated healthy effects")
        }
    }
    static func effectRecovery() {
        session.reset()
        let audio = GameAudio()
        drive(audio)
        audio.play([.shot(0, 0, false)], vehicle: nil)
        // The short pulse has its own sample length. Fail this effect in isolation.
        guard let pulse = AVAudioPlayer.created.first(where: { $0.data.count == 9746 }) else {
            check(false, "missing pulse")
            return
        }
        AVAudioPlayer.blockedEffect = pulse
        for _ in 0..<30 { audio.play([.shot(0, 0, true)], vehicle: nil) }
        check(pulse.plays == 2, "failed effect retried for every event")
        check(AVAudioPlayer.created.contains { $0.plays == 30 && $0.isPlaying }, "lost healthy impact")
        AVAudioPlayer.blockedEffect = nil
        drive(audio, playing: false)
        audio.update(vehicle: nil, speed: 0, altitude: 0, playing: true, delta: 1 / 60)
        audio.play([.shot(0, 0, false)], vehicle: nil)
        let recovered = AVAudioPlayer.created.filter { $0 !== pulse && $0.data.count == 9746 && $0.isPlaying }
        check(recovered.count == 1, "effect did not recover on foot")
        print("effect: failed player calls=\(pulse.plays), active replacements=\(recovered.count)")
    }
    static func missionEnd() {
        session.reset()
        let audio = GameAudio()
        var mission = BossMission()
        mission.attackSerial = 0
        mission.warningPosition = .zero
        func frame(playing: Bool) {
            audio.update(vehicle: nil, speed: 0, altitude: 0, playing: playing, delta: 1 / 60)
            audio.updateBoss(mission, listener: .zero, delta: 0.05)
        }
        frame(playing: true)
        guard let roar = AVAudioPlayer.created.first(where: { $0.data.count == 75014 }) else {
            check(false, "missing roar")
            return
        }
        check(roar.plays == 1, "first warning on foot")
        // A win or timeout can freeze the warning across several cooldowns.
        for _ in 0..<150 { frame(playing: false) }
        print("mission end: warning replays=\(roar.plays - 1)")
        check(roar.plays == 1, "repeated warning after mission end")
        let beforeRestart = roar.plays
        audio.resetMission()
        frame(playing: true)
        check(roar.plays == beforeRestart + 1, "first warning after restart")

        // A new strike can destroy the last building on the first non-playing frame.
        audio.resetMission()
        mission.warningPosition = nil
        frame(playing: true)
        let beforeStrike = roar.plays
        mission.attackSerial += 1
        mission.standingCount = 0
        frame(playing: false)
        let collapse = AVAudioPlayer.created.first { $0.data.count == 41938 }
        check(roar.plays == beforeStrike + 1 && collapse?.plays == 1, "lost final strike or collapse")
    }
    static func profile() {
        session.reset()
        let audio = GameAudio()
        drive(audio)
        check(AVAudioPlayer.created.count == 1, "first drive initialized unrelated voices")
        let road = AVAudioPlayer.created.first { $0.isPlaying }
        check(abs((road?.rate ?? 0) - 1.009) < 0.0001, "road rate")
        check(abs((road?.volume ?? 0) - 0.0228) < 0.0001, "road volume")
        audio.update(vehicle: .helicopter, speed: 0, altitude: 12, playing: true, delta: 1 / 60)
        check(road?.isPlaying == false && AVAudioPlayer.created.filter { $0.isPlaying }.count == 1, "loop switch")
        let rotor = AVAudioPlayer.created.first { $0.isPlaying }
        check(rotor?.rate == 1 && abs((rotor?.volume ?? 0) - 0.0336) < 0.0001, "rotor profile")
        audio.update(vehicle: .tank, speed: 0, altitude: 0, playing: true, delta: 1 / 60)
        var mission = BossMission()
        audio.updateBoss(mission, listener: .zero, delta: 0.1)
        mission.standingCount -= 1
        audio.updateBoss(mission, listener: .zero, delta: 0.1)
        audio.play([.shot(0, 0, true)], vehicle: nil)
        let players = AVAudioPlayer.created
        check(players.count == 7 && players.allSatisfy { $0.enableRate }, "voice inventory")
        check(players.filter { $0.numberOfLoops == -1 }.count == 3, "loop count")
        check(players.filter { $0.numberOfLoops == 0 && $0.plays == 1 }.count == 4, "one-shot voices")
        for (rate, volume): (Float, Float) in [(1.25, 0.26), (1, 0.17), (0.95, 0.35), (1, 0.28)] {
            check(players.contains { $0.isPlaying && $0.rate == rate && $0.volume == volume },
                  "missing effect profile \(rate), \(volume)")
        }
        audio.play([.shot(0, 0, false)], vehicle: .helicopter)
        check(players.contains { $0.rate == 0.85 && $0.volume == 0.26 }, "alternate pulse rate")
        audio.resetMission()
        check(players.allSatisfy { !$0.isPlaying && $0.currentTime == 0 }, "reset")
        let sizes = players.map { $0.data.count }.sorted()
        check(sizes == [9746, 15478, 41938, 44144, 44144, 44144, 75014], "WAV sizes")
        let digest = players.reduce(UInt64(14695981039346656037)) { hash, player in
            player.data.reduce(hash) { ($0 ^ UInt64($1)) &* 1099511628211 }
        }
        print("profile: WAV bytes=\(sizes), FNV-1a=\(String(digest, radix: 16))")
    }
    static func steadyEngineDoesNotRewriteUnchangedParameters() {
        session.reset()
        let audio = GameAudio()
        for _ in 0..<240 { drive(audio) }
        guard let road = AVAudioPlayer.created.first else {
            check(false, "no road player")
            return
        }
        let volume = road.volume, rate = road.rate
        let gainWrites = road.gainWrites, rateWrites = road.rateWrites
        for _ in 0..<600 { drive(audio) }
        print("settled road frame writes: gain=\(road.gainWrites - gainWrites), rate=\(road.rateWrites - rateWrites)")
        check(road.volume == volume && road.rate == rate, "settled playback profile changed")
        check(road.gainWrites == gainWrites && road.rateWrites == rateWrites, "redundant engine writes")
        audio.update(vehicle: .cityCar, speed: 0, altitude: 0, playing: true, delta: 1 / 60)
        check(road.volume < volume && road.rate < rate, "speed change did not update the engine sound")
    }
    static func main() {
        steadyEngineDoesNotRewriteUnchangedParameters()
        sessionRecovery()
        gameplayReturn()
        playerRecovery()
        effectRecovery()
        missionEnd()
        profile()
        print("GameAudio Swift doubles: \(failures) failure(s)")
        if failures != 0 { exit(1) }
    }
}
SWIFT

for module in AVFoundation GameCore; do
    swiftc -parse-as-library -module-name "$module" -emit-module \
        -emit-module-path "$work/$module.swiftmodule" -emit-object "$work/$module.swift" -o "$work/$module.o"
done
swiftc -parse-as-library -I "$work" "$source_file" "$work/Checks.swift" \
    "$work/AVFoundation.o" "$work/GameCore.o" -o "$work/check"
"$work/check"
