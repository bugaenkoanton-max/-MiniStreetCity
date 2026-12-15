#!/usr/bin/env python3
"""Exercise the actual CityHUD interaction labels with lightweight Linux stubs."""
import os
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory

root = Path(__file__).resolve().parents[2]
source = (root / "MiniStreetCity/CityHUD.swift").read_text()
controller = (root / "MiniStreetCity/GameViewController.swift").read_text()
assert "helicopter: flyingVehicle" in controller
assert "needsLanding: flyingVehicle && (game.activeCar?.altitude ?? 0) > 0" in controller
setter = source[source.index("    func setDriving("):source.index("    func setShop(")]
update = source[source.index("    private func updateControls()"):source.index("    private func buildLayout()")]
harness = """
import Foundation
final class Control {
    var isHidden = false
    var isEnabled = false
    var title = ""
    var icon = ""
    var accessibilityHint: String?
    func setTitle(_ title: String) { self.title = title }
    func setDisplay(title: String, icon: String) { self.title = title; self.icon = icon }
}
final class HUD {
    enum Outcome { case playing, lost }
    let fireButton = Control()
    let carButton = Control()
    let reticle = Control()
    let movementCaption = Control()
    var displayedOutcome: Outcome = .playing { didSet { updateControls() } }
    var isDriving = false, isTank = false, isHelicopter = false, needsLanding = false
    var canEnterCar = false, canExitCar = false, canStopCar = false
    func endFire() {}
""" + setter + update + """
}
let h = HUD()
h.setDriving(true, canEnter: false, canExit: true, canStop: false, tank: true, helicopter: true)
assert(h.carButton.title == "Выйти" && h.carButton.isEnabled && h.carButton.accessibilityHint == nil)
h.setDriving(true, canEnter: false, canExit: false, canStop: false, tank: true, helicopter: true, needsLanding: true)
assert(h.carButton.title == "Посадка" && !h.carButton.isEnabled && h.carButton.icon == "arrow.down.circle")
assert(h.carButton.accessibilityHint?.contains("посадки") == true && h.movementCaption.title == "Полёт")
h.setDriving(true, canEnter: false, canExit: false, canStop: false, tank: true, helicopter: true)
assert(h.carButton.title == "Выйти" && !h.carButton.isEnabled && h.carButton.accessibilityHint?.contains("свободное") == true)
h.setDriving(true, canEnter: false, canExit: false, canStop: false)
assert(h.carButton.title == "Выйти" && !h.carButton.isEnabled && h.movementCaption.title == "Руль и газ")
h.setDriving(true, canEnter: false, canExit: true, canStop: false)
assert(h.carButton.isEnabled && h.carButton.accessibilityHint == nil)
h.setDriving(false, canEnter: false, canExit: false, canStop: true)
assert(h.carButton.title == "Стоп" && h.carButton.isEnabled && h.movementCaption.title == "Движение")
h.displayedOutcome = .lost
assert(!h.carButton.isEnabled)
print("8 interaction presentation checks passed")
"""
with TemporaryDirectory() as d:
    d = Path(d)
    (d / "main.swift").write_text(harness)
    subprocess.run([os.environ.get("SWIFTC", "swiftc"), "-module-cache-path",
                    str(d / "modules"), str(d / "main.swift"), "-o", str(d / "test")], check=True)
    subprocess.run([str(d / "test")], check=True, cwd=d)
