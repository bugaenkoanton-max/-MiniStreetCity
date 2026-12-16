#!/usr/bin/env python3
"""Check ambient audio recovery with production GameAudio and Swift doubles.

This checks retry timing and state, not AVFoundation output or iPhone audio.
Run: python3 tools/check-audio-session-recovery.py --swiftc /path/to/swiftc
"""
from argparse import ArgumentParser
from pathlib import Path
from subprocess import run
from tempfile import TemporaryDirectory

parser = ArgumentParser(description=__doc__)
parser.add_argument("--swiftc", default="swiftc")
args = parser.parse_args()
source = Path(__file__).resolve().parents[1] / "MiniStreetCity" / "GameAudio.swift"
imports = {"import AVFoundation", "import GameCore"}
lines = source.read_text(encoding="utf-8").splitlines()
if not imports.issubset(lines):
    raise SystemExit("GameAudio imports changed; review the test doubles")
production = "\n".join(line for line in lines if line not in imports) + "\n"

# Replace only unavailable modules; GameAudio's implementation is not copied.
fixture = r"""
import Foundation
@MainActor final class AVAudioSession {
 enum Category {case ambient}; enum Mode {case `default`}; enum Failure: Error {case transient}
 static let singleton = AVAudioSession()
 var calls = 0
 static func sharedInstance()->AVAudioSession {singleton}
 func setCategory(_ category: Category, mode: Mode) throws {calls += 1; if calls == 1 {throw Failure.transient}}
}
@MainActor final class AVAudioPlayer {
 static var starts = 0
 var numberOfLoops = 0, enableRate = false, isPlaying = false
 var volume: Float = 0, rate: Float = 1, currentTime: Double = 0
 init(data: Data) throws {}
 func prepareToPlay() {}
 func play() {isPlaying=true; Self.starts += 1}
 func stop() {isPlaying=false}
}
enum VehicleID {case cityCar, tank, helicopter}
enum GameEvent {case shot(Int,Int,Bool)}
struct BossMission { var attackSerial=0,playerAttackSerial=0,standingCount=0;var position=SIMD2<Float>.zero;enum Outcome {case playing};var outcome=Outcome.playing;var warningPosition: SIMD2<Float>? }
@main struct Acceptance {
 @MainActor static func main() {
   let a=GameAudio()
   func frame() { a.update(vehicle:.cityCar,speed:8,altitude:0,playing:true,delta:1/60) }
   for _ in 0..<60 {frame()}
   guard AVAudioSession.singleton.calls == 1 else {exit(2)}
   a.stop()
   frame()
   guard AVAudioSession.singleton.calls == 2 else {print("FAIL: ambient category never retried after resume");exit(3)}
   guard AVAudioPlayer.starts == 1 else {exit(4)}
   a.stop()
   for _ in 0..<60 {frame()}
   guard AVAudioSession.singleton.calls == 2, AVAudioPlayer.starts == 2 else {exit(5)}
   print("PASS: ambient failure retried after resume, no per-frame retries, road audio recovered")
 }
}
"""
with TemporaryDirectory() as scratch:
    root = Path(scratch)
    game, harness, test = root / "GameAudio.swift", root / "Fixture.swift", root / "audio-test"
    game.write_text(production, encoding="utf-8")
    harness.write_text(fixture, encoding="utf-8")
    run([args.swiftc, "-module-cache-path", str(root / "module-cache"), str(game), str(harness), "-o", str(test)], check=True, timeout=120)
    run([str(test)], check=True, timeout=30)
