#!/usr/bin/env python3
"""Test the script's actual receipt checks; no Xcode or simulator required."""
from pathlib import Path
import subprocess
import sys

root = Path(__file__).resolve().parents[2]
source = (Path(sys.argv[1]) if len(sys.argv) > 1 else root / "Tools/capture-gameplay.sh").read_text()
a = source.find("# Read exactly one complete key=value field")
if a < 0:
    a = source.index("# Validate counts, not performance.")
helper = source[a:source.index("# simctl can report success", a)]
a = source.index("    # Retain screenshots and receipts even")
checks = source[a:source.index("    sleep 1", a)]
script = "set -euo pipefail\n" + helper + "\nreceipt_text=$1\nstage=$2\napp=/dev/null\nfailed=0\n" + checks + "\nexit \"$failed\"\n"
common = ("car=mustang-gt-convertible wheels=4 anchors=3 rigs=3 hdr=true cityLOD=true facadeTextures=5 "
          "clearSky=true coastalBuildings=21 cityGreenery=true vehicleArt=true helicopterAsset=light-helicopter "
          "tankAsset=battle-tank tankTrackLinks=80 gClassAsset=g-class gClassMaterials=true "
          "ladaAsset=lada ladaMaterials=true zhiguliAsset=zhiguli zhiguliMaterials=true "
          "monsterJeepAsset=monster-jeep monsterJeepMaterials=true streetWheels=true streetWheelCount=16 "
          "pedestrians=20 redPaintParts=2 bossRig=true bossAsset=boss-reptile bossImport=ok bossDorsalSlots=5 "
          "callbackSamples=18 startupSamples=12 steadySamples=6 callbackGapsOver50ms=2 "
          "startupGapsOver50ms=1 steadyGapsOver50ms=1")
stage_flags = {"driving": "seatedRigs=3", "collapse": "collisionRemoved=true rubbleVisible=true",
               "damage": "cosmeticPreview=true", "gclass": "rollingWheels=4 damageCycle=true"}

def test(stage, payload, expected):
    r = subprocess.run(["bash", "-c", script, "capture-test", payload, stage], text=True, capture_output=True)
    assert r.returncode == expected, (stage, payload, r.returncode, r.stderr)

for stage in ["walking", *stage_flags]:
    flags = stage_flags.get(stage, "")
    test(stage, f"ready {stage} {flags} {common}", 0)
for old, new in [
    ("facadeTextures=5", "facadeTextures=50"),
    ("facadeTextures=5", "oldfacadeTextures=5"),
    ("cityLOD=true", "cityLOD=trueish"),
    ("streetWheelCount=16", "streetWheelCount=160"),
    ("streetWheelCount=16", "streetWheelCount=16 streetWheelCount=0"),
    ("pedestrians=20", "oldpedestrians=20"),
    ("pedestrians=20", "pedestrians=20.5"),
    ("pedestrians=20", "pedestrians=11"),
    ("pedestrians=20", "pedestrians=00020"),
    ("redPaintParts=2", "redPaintParts=0 redPaintParts=2"),
    ("bossDorsalSlots=5", "bossDorsalSlots=99999999999999999"),
    ("bossImport=ok", "bossImport=okay"),
    ("steadySamples=6", "steadySamples=7"),
]:
    assert old in common
    test("walking", "ready walking " + common.replace(old, new), 1)
test("walking", "ready walking " + common.replace(" cityLOD", "\ncityLOD"), 1)
test("driving", "ready driving seatedRigs=30 " + common, 1)
test("damage", "ready damage cosmeticPreview=trueish " + common, 1)
test("collapse", "ready collapse collisionRemoved=true rubbleVisible=trueish " + common, 1)
test("gclass", "ready gclass rollingWheels=40 damageCycle=true " + common, 1)
test("gclass", "ready gclass " + common + " damageCycle=true rollingWheels=4", 0)
print("24 capture receipt checks passed")
