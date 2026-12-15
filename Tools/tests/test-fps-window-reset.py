#!/usr/bin/env python3
"""Exercise the production controller's clock reset without UIKit on Linux."""
import os
import subprocess
import sys
from pathlib import Path
from tempfile import TemporaryDirectory

source = (Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[2] / "MiniStreetCity/GameViewController.swift").read_text()
tick = source.index("private func tick(frameDuration:")
# The first guard deliberately returns before any simulation or timing sample.
reset = source[source.index("if resetClock {", tick):source.index("        let delta =", tick)]
resume = source[source.index("    func resumeGame()"):source.index("    private var acceptsGameplayInput")]
harness = """
import Foundation
struct SessionFrameTiming { var count = 0 }
final class Probe {
    var active = false
    var resetClock = false
    var statsTime = 0.4
    var statsFrames = 17
    var fps = 43
    var frameTiming = SessionFrameTiming(count: 22)
    var displayed = 43
    var draws = 0
    var samples = 0
    func refreshHUD() { displayed = fps; draws += 1 }
""" + resume + """
    func tick() {
        guard active else { return }
""" + reset + """
        samples += 1
    }
}
let probe = Probe()
probe.tick()
assert(probe.displayed == 43 && probe.samples == 0 && probe.draws == 0)
probe.resumeGame()
probe.tick()
assert(probe.displayed == 0 && probe.fps == 0 && probe.draws == 1)
assert(probe.samples == 0 && probe.statsTime == 0 && probe.statsFrames == 0 && probe.frameTiming.count == 0)
probe.tick()
assert(probe.samples == 1 && probe.draws == 1)
probe.resumeGame()
probe.tick()
assert(probe.samples == 1 && probe.draws == 1)
probe.fps = 55
probe.displayed = 55
probe.resetClock = true
probe.tick()
assert(probe.displayed == 0 && probe.draws == 2 && probe.samples == 1)
print("6 clock-resume checks passed")
"""
with TemporaryDirectory() as d:
    root = Path(d)
    swift = root / "main.swift"
    swift.write_text(harness)
    binary = root / "check"
    subprocess.run([os.environ.get("SWIFTC", "swiftc"), "-module-cache-path", str(root / "module-cache"), str(swift), "-o", str(binary)], check=True)
    subprocess.run([str(binary)], check=True, cwd=d)
