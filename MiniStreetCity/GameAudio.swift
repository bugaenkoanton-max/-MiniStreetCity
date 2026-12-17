import AVFoundation
import Foundation
import GameCore

/// Small original, synthesized offline effects. No recordings, network, or third-party audio.
@MainActor
final class GameAudio {
    private enum Voice: Hashable { case road, heavy, rotor, pulse, impact, roar, collapse }
    private var players: [Voice: AVAudioPlayer] = [:]
    private var sessionConfigured = false
    private static let retryInterval: Double = 2
    private var elapsedPlaying: Double = 0
    private var sessionRetryAt: Double = 0
    private var voiceRetryAt: [Voice: Double] = [:]
    private var wasPlaying = true
    private var current: Voice?
    private var bossSerial=0
    private var playerStrikeSerial=0
    private var standingCount:Int?
    private var roarCooldown:Float=0

    private func prepare(_ voice: Voice) -> AVAudioPlayer? {
        if let cached = players[voice] { return cached }
        guard elapsedPlaying >= voiceRetryAt[voice, default: 0] else { return nil }
        if !sessionConfigured {
            guard elapsedPlaying >= sessionRetryAt else { return nil }
            do {
                // Respect the silent switch and other applications' playback.
                try AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default)
                sessionConfigured = true
            } catch {
                sessionRetryAt = elapsedPlaying + Self.retryInterval
                return nil
            }
        }
        // Do not synthesize unrelated sounds on the first driving/effect frame.
        guard let player = try? AVAudioPlayer(data: Self.wave(voice)) else {
            invalidate(voice)
            return nil
        }
        player.numberOfLoops = voice == .road || voice == .heavy || voice == .rotor ? -1 : 0
        player.enableRate = true
        player.volume = 0
        guard player.prepareToPlay() else {
            invalidate(voice)
            return nil
        }
        voiceRetryAt[voice] = nil
        players[voice] = player
        return player
    }

    private func allowRetry() {
        sessionRetryAt = 0
        voiceRetryAt.removeAll(keepingCapacity: true)
    }

    private func invalidate(_ voice: Voice) {
        players[voice] = nil
        voiceRetryAt[voice] = elapsedPlaying + Self.retryInterval
    }

    func update(vehicle: VehicleID?, speed: Float, altitude: Float, playing: Bool, delta: Float) {
        // Walking also stops the engine loop, but does not start a new gameplay interval.
        if playing && !wasPlaying { allowRetry() }
        if playing && delta.isFinite && delta > 0 { elapsedPlaying += Double(delta) }
        wasPlaying = playing
        guard playing, let vehicle else { stopLoop(); return }
        let voice: Voice = vehicle == .helicopter ? .rotor : (vehicle == .tank ? .heavy : .road)
        if current != voice || players[voice]?.isPlaying != true {
            stopLoop()
            guard let player = prepare(voice) else { return }
            player.volume = 0
            guard player.play() else {
                invalidate(voice)
                return
            }
            current = voice
        }
        let motion = min(1, abs(speed) / 20)
        let flight = min(1, max(0, altitude) / 12)
        let targetRate: Float = voice == .rotor ? 0.86 + 0.14 * flight : 0.80 + 0.55 * motion
        // Preserve the 60 Hz fade while keeping it consistent across frame rates.
        let blend: Float = delta == 1 / 60 ? 0.12 : 1 - pow(0.88, delta * 60)
        if let player = players[voice] {
            let oldRate = player.rate
            let nextRate = oldRate + (targetRate - oldRate) * blend
            if nextRate != oldRate { player.rate = nextRate }
            let targetVolume: Float = voice == .rotor ? 0.20 + 0.08 * flight : 0.13 + 0.12 * motion
            let oldVolume = player.volume
            let nextVolume = oldVolume + (targetVolume - oldVolume) * blend
            if nextVolume != oldVolume { player.volume = nextVolume }
        }
    }

    @discardableResult
    private func playEffect(_ voice: Voice, rate: Float = 1, volume: Float) -> Bool {
        guard let player = prepare(voice) else { return false }
        player.stop()
        player.currentTime = 0
        player.rate = rate
        player.volume = volume
        guard player.play() else {
            invalidate(voice)
            return false
        }
        return true
    }

    func play(_ events: [GameEvent], vehicle: VehicleID?) {
        guard !events.isEmpty else { return }
        for event in events {
            guard case let .shot(_, _, hit) = event else { continue }
            let rate: Float = vehicle == .tank || vehicle == .helicopter ? 0.85 : 1.25
            playEffect(.pulse, rate: rate, volume: 0.26)
            if hit { playEffect(.impact, volume: 0.17) }
        }
    }

    func updateBoss(_ mission:BossMission?, listener:SIMD2<Float>, delta:Float) {
        guard let mission else { return }
        roarCooldown=max(0,roarCooldown-delta)
        let attack=mission.attackSerial != bossSerial || mission.playerAttackSerial != playerStrikeSerial
        let destroyed=standingCount.map { mission.standingCount < $0 } ?? false
        bossSerial=mission.attackSerial;playerStrikeSerial=mission.playerAttackSerial;standingCount=mission.standingCount
        let offset=mission.position-listener
        let distance=sqrt(offset.x*offset.x+offset.y*offset.y)
        let attenuation=max(0,1-distance/95)
        guard attenuation>0.02 else { return }
        if destroyed { playEffect(.collapse, volume: 0.28 * attenuation) }
        // Keep the final strike, but don't replay a warning frozen on the result screen.
        let warning = wasPlaying && mission.warningPosition != nil
        if (attack || warning), roarCooldown <= 0,
           playEffect(.roar, rate: 0.95, volume: 0.35 * attenuation) {
            roarCooldown=3.2
        }
    }

    func resetMission() {
        stop()
        bossSerial=0;playerStrikeSerial=0;standingCount=nil;roarCooldown=0
    }

    private func stopLoop() {
        if let current { players[current]?.stop(); players[current]?.currentTime = 0 }
        current = nil
    }

    func stop() {
        allowRetry()
        stopLoop()
        for player in players.values { player.stop(); player.currentTime = 0 }
    }

    private static func wave(_ voice: Voice) -> Data {
        let rate = 22050
        let seconds: Double = voice == .roar ? 1.7 : (voice == .collapse ? 0.95 : (voice == .pulse ? 0.22 : (voice == .impact ? 0.35 : 1.0)))
        let count = Int(Double(rate) * seconds)
        var seed: UInt32 = 42
        var filtered = 0.0
        var samples = Data()
        samples.reserveCapacity(count * 2)
        for index in 0..<count {
            let t = Double(index) / Double(rate)
            let phase = 2 * Double.pi * t
            seed = seed &* 1664525 &+ 1013904223
            let noise = Double(seed >> 16) / 32768 - 1
            filtered = filtered * 0.90 + noise * 0.10
            let value: Double
            switch voice {
            case .road:
                let edge = min(1, t * 100, (seconds - t) * 100)
                value = 0.24*sin(phase*48) + 0.13*sin(phase*96) + 0.07*sin(phase*144) + filtered*0.20*edge
            case .heavy:
                let edge = min(1, t * 100, (seconds - t) * 100)
                value = 0.30*sin(phase*32) + 0.13*sin(phase*64) + 0.07*sin(phase*128) + filtered*0.26*edge
            case .rotor:
                let edge = min(1, t * 100, (seconds - t) * 100)
                let chop = pow(0.5 + 0.5*cos(phase*18), 5)
                value = 0.24*sin(phase*36)*chop + 0.16*sin(phase*54) + filtered*0.32*chop*edge
            case .pulse:
                value = (noise*0.30 + 0.38*sin(phase*75)) * exp(-t*27) * min(1,t*500)
            case .impact:
                value = (filtered*0.65 + 0.22*sin(phase*39)) * exp(-t*15) * min(1,t*300)
            case .roar:
                let envelope=min(1,t*8,(seconds-t)*2.5)
                let bend=2*Double.pi*(72*t-12*t*t)
                let rasp=0.5+0.5*sin(phase*18)
                value=envelope*(0.25*sin(bend)+0.13*sin(bend*2.03)+0.08*sin(bend*3.1)+filtered*0.55*rasp)
            case .collapse:
                let envelope=min(1,t*80)*exp(-t*3.8)
                value=envelope*(filtered*0.82+0.27*sin(phase*34)+0.10*sin(phase*61))
            }
            let clipped = max(-0.95, min(0.95, value))
            var sample = Int16(clipped * 32767).littleEndian
            withUnsafeBytes(of: &sample) { samples.append(contentsOf: $0) }
        }
        var data = Data("RIFF".utf8)
        func u32(_ x: UInt32) { var v = x.littleEndian; withUnsafeBytes(of: &v) { data.append(contentsOf: $0) } }
        func u16(_ x: UInt16) { var v = x.littleEndian; withUnsafeBytes(of: &v) { data.append(contentsOf: $0) } }
        u32(UInt32(36 + samples.count)); data.append(contentsOf: "WAVEfmt ".utf8)
        u32(16); u16(1); u16(1); u32(UInt32(rate)); u32(UInt32(rate*2)); u16(2); u16(16)
        data.append(contentsOf: "data".utf8); u32(UInt32(samples.count)); data.append(samples)
        return data
    }
}
