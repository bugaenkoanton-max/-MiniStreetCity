import AVFoundation
import Foundation
import GameCore

/// Small original, synthesized offline effects. No recordings, network, or third-party audio.
@MainActor
final class GameAudio {
    private enum Voice: CaseIterable { case road, heavy, rotor, pulse, impact }
    private var players: [Voice: AVAudioPlayer] = [:]
    private var prepared = false
    private var current: Voice?

    private func prepare() {
        guard !prepared else { return }
        prepared = true
        // Ambient audio respects the silent switch and other applications' playback.
        try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default)
        for voice in Voice.allCases {
            guard let player = try? AVAudioPlayer(data: Self.wave(voice)) else { continue }
            player.numberOfLoops = voice == .road || voice == .heavy || voice == .rotor ? -1 : 0
            player.enableRate = true
            player.volume = 0
            player.prepareToPlay()
            players[voice] = player
        }
    }

    func update(vehicle: VehicleID?, speed: Float, altitude: Float, playing: Bool) {
        guard playing, let vehicle else { stopLoop(); return }
        prepare()
        let voice: Voice = vehicle == .helicopter ? .rotor : (vehicle == .tank ? .heavy : .road)
        if current != voice || players[voice]?.isPlaying != true {
            stopLoop()
            current = voice
            players[voice]?.volume = 0
            players[voice]?.play()
        }
        let motion = min(1, abs(speed) / 20)
        let flight = min(1, max(0, altitude) / 12)
        let targetRate: Float = voice == .rotor ? 0.86 + 0.14 * flight : 0.80 + 0.55 * motion
        if let player = players[voice] {
            player.rate += (targetRate - player.rate) * 0.12
            let targetVolume: Float = voice == .rotor ? 0.20 + 0.08 * flight : 0.13 + 0.12 * motion
            player.volume += (targetVolume - player.volume) * 0.12
        }
    }

    func play(_ events: [GameEvent], vehicle: VehicleID?) {
        guard !events.isEmpty else { return }
        for event in events {
            guard case let .shot(_, _, hit) = event else { continue }
            prepare()
            if let shot = players[.pulse] {
                shot.stop(); shot.currentTime = 0
                shot.rate = vehicle == .tank || vehicle == .helicopter ? 0.85 : 1.25
                shot.volume = 0.26
                shot.play()
            }
            if hit, let impact = players[.impact] {
                impact.stop(); impact.currentTime = 0; impact.volume = 0.17; impact.play()
            }
        }
    }

    private func stopLoop() {
        if let current { players[current]?.stop(); players[current]?.currentTime = 0 }
        current = nil
    }

    func stop() {
        stopLoop()
        for player in players.values { player.stop(); player.currentTime = 0 }
    }

    private static func wave(_ voice: Voice) -> Data {
        let rate = 22050
        let seconds: Double = voice == .pulse ? 0.22 : (voice == .impact ? 0.35 : 1.0)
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
