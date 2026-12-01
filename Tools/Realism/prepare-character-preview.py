"""Prepare an isolated candidate bundle without replacing repository assets.

Transfer the existing seat calibration by the measured change in joint position.
This is a first approximation; simulator screenshots and device playtesting must
still establish contact, steering-wheel reach and clearance.
"""
import json
import math
from pathlib import Path
import shutil
import sys
from importlib.util import spec_from_file_location, module_from_spec

spec = spec_from_file_location("usdcheck", Path(__file__).with_name("validate-character-usdz.py"))
check = module_from_spec(spec)
spec.loader.exec_module(check)
old_dir, new_dir, output = map(Path, sys.argv[1:4])
output.mkdir(parents=True, exist_ok=True)
measured = {m["name"]: m for m in json.loads((new_dir / "character-measurements.json").read_text())}
old_fit = {
    "danya": (0.528, 1.294, -0.864),
    "tolik": (0.517, 1.325, 0.920),
    "roma": (0.569, 1.426, None),
}
profiles = {}
for name, (hip, marker, side) in old_fit.items():
    before = check.inspect(old_dir / f"{name}.usdz", require_hat=False)["jointSamplesWorldMetres"]
    after = check.inspect(new_dir / f"{name}.usdz")["jointSamplesWorldMetres"]
    m = measured[name]
    if m["ageYears"] != 12 or not 1.50 <= m["heightMeters"] <= 1.60:
        raise ValueError(f"Invalid candidate measurement for {name}")
    hip += after["21"]["Hips"][1] - before["21"]["Hips"][1]
    marker += after["21"]["Head"][1] - before["21"]["Head"][1]
    if side is not None:
        side += after["28"]["Hips"][0] - before["28"]["Hips"][0]
    if not 0.30 <= hip <= 0.70 or not 0.85 <= marker <= 1.60 or (side is not None and not 0.5 <= abs(side) <= 1.2):
        raise ValueError(f"Unexpected calibrated offset: {name} {hip} {marker} {side}")
    profiles[name] = {"height": m["heightMeters"], "seatHipHeight": hip, "seatedHeight": marker,
                      "standingSideOffset": side}
    shutil.copy2(new_dir / f"{name}.usdz", output / f"{name}.usdz")
(output / "character-preview-fit.json").write_text(json.dumps(profiles, indent=2) + "\n")
print(json.dumps(profiles, indent=2))
