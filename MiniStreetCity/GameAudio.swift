import AVFoundation
import Foundation
import GameCore

/// Small original, synthesized offline effects. No recordings, network, or third-party audio.
@MainActor
final class GameAudio {
    private enum Voice: Hashable { case road, heavy, rotor, pulse, impact, roar, collapse }
    private var players: [Voice: AVAudioPlayer] = [:]
    private enum SessionPreparation { case pending, ready, failed }
    private var preparation = SessionPreparation.pending
    private var attemptedVoices: Set<Voice> = []
    private var current: Voice?
    private var bossSerial=0
    private var playerStrikeSerial=0
    private var standingCount:Int?
    private var roarCooldown:Float=0

    private func player(for voice: Voice) -> AVAudioPlayer? {
        if preparation == .pending {
            do {
                // Ambient audio respects the silent switch and other applications' playback.
                try AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default)
                preparation = .ready
            } catch {
                preparation = .failed
            }
        }
        guard preparation == .ready else { return nil }
        if let cached = players[voice] { return cached }
        // Generate just the requested waveform. The first cue should not generate
        // the whole sound bank during the same gameplay frame.
        guard attemptedVoices.insert(voice).inserted else { return nil }
        guard let player = try? AVAudioPlayer(data: Self.wave(voice)) else { return nil }
        player.numberOfLoops = voice == .road || voice == .heavy || voice == .rotor ? -1 : 0
        player.enableRate = true
        player.volume = 0
        player.prepareToPlay()
        players[voice] = player
        return player
    }

    func update(vehicle: VehicleID?, speed: Float, altitude: Float, playing: Bool, delta: Float) {
        guard playing, let vehicle else { stopLoop(); return }
        let voice: Voice = vehicle == .helicopter ? .rotor : (vehicle == .tank ? .heavy : .road)
        guard let player = player(for: voice) else { stopLoop(); return }
        if current != voice || !player.isPlaying {
            stopLoop()
            current = voice
            player.volume = 0
            player.play()
        }
        let motion = min(1, abs(speed) / 20)
        let flight = min(1, max(0, altitude) / 12)
        let targetRate: Float = voice == .rotor ? 0.86 + 0.14 * flight : 0.80 + 0.55 * motion
        // Preserve the original 60 Hz response while keeping the same fade at other frame rates.
        let blend: Float = delta == 1 / 60 ? 0.12 : 1 - pow(0.88, delta * 60)
        player.rate += (targetRate - player.rate) * blend
        let targetVolume: Float = voice == .rotor ? 0.20 + 0.08 * flight : 0.13 + 0.12 * motion
        player.volume += (targetVolume - player.volume) * blend
    }

    func play(_ events: [GameEvent], vehicle: VehicleID?) {
        guard !events.isEmpty else { return }
        for event in events {
            guard case let .shot(_, _, hit) = event else { continue }
            if let shot = player(for: .pulse) {
                shot.stop(); shot.currentTime = 0
                shot.rate = vehicle == .tank || vehicle == .helicopter ? 0.85 : 1.25
                shot.volume = 0.26
                shot.play()
            }
            if hit, let impact = player(for: .impact) {
                impact.stop(); impact.currentTime = 0; impact.volume = 0.17; impact.play()
            }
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
        if destroyed {
            if let p=player(for: .collapse) { p.stop();p.currentTime=0;p.rate=1;p.volume=0.28*attenuation;p.play() }
        }
        // A terminal mission can retain its last warning; don't loop that cue.
        let warningActive = mission.outcome == .playing && mission.warningPosition != nil
        if (attack || warningActive),roarCooldown<=0 {
            roarCooldown=3.2
            if let p=player(for: .roar) { p.stop();p.currentTime=0;p.rate=0.95;p.volume=0.35*attenuation;p.play() }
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
        stopLoop()
        for player in players.values { player.stop(); player.currentTime = 0 }
        // A suspended or interrupted session can make initialization fail.
        // Retry failed voices at this lifecycle boundary, not every frame.
        attemptedVoices.removeAll(keepingCapacity: true)
        if preparation == .failed { preparation = .pending }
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
