"""Print bounded safe Xcode diagnostics for the public simulator job."""
from pathlib import Path
import re
import sys

FILES = frozenset("""AppDelegate GameViewController GameAudio CityHUD CityScene
CityArt CityExtras CityLandmarks CityVegetation CoastalBuildingArt
CompanionMarkersView HumanAnimation PolicePatrol StreetCarArt VehicleDamageArt
BuildingDestructionArt BossPreview BossEffectArt BossRig BentleyArt FerrariArt
CameraClearance CityLayout GameState VehicleDamage""".split())

CATEGORIES = (
    ("no such module", "missing-module"),
    ("cannot find", "unresolved-name"),
    ("cannot convert value", "type-mismatch"),
    ("cannot assign value", "type-mismatch"),
    ("has no member", "missing-member"),
    ("inaccessible due to", "access-control"),
    ("unable to type-check", "type-check-complexity"),
    ("ambiguous use", "ambiguous-use"),
    ("missing argument", "missing-argument"),
    ("extraneous argument", "extra-argument"),
    ("incorrect argument label", "argument-label"),
)
ENVIRONMENT = (
    ("unable to find a destination matching", "simulator-destination"),
    ("could not resolve package dependencies", "package-resolution"),
    ("code signing is required", "signing-config"),
    ("no space left on device", "runner-storage"),
    ("is not installed", "missing-sdk-or-toolchain"),
)

def summarize(lines, workspace):
    prefix = re.escape(str(workspace))
    swift = re.compile(
        rf"^{prefix}/(?:MiniStreetCity|GameCore)/"
        r"([A-Za-z][A-Za-z0-9]*)\.swift:([1-9][0-9]{0,5}):"
        r"([1-9][0-9]{0,4}): (?:fatal )?error: (.*)$"
    )
    esc = re.compile(r"\x1b\[[0-?]*[ -/]*[@-~]")
    seen = set()
    for raw in lines:
        line = esc.sub("", raw).rstrip("\r\n")
        match = swift.match(line)
        label = None
        if match:
            name, row, col, message = match.groups()
            if name in FILES:
                kind = next((code for part, code in CATEGORIES if part in message.lower()), "other-swift-error")
                label = f"Compiler: {name}.swift:{row}:{col} {kind}"
        elif line.startswith(("xcodebuild: error:", "error:")):
            label = next(("Build: "+code for part, code in ENVIRONMENT if part in line.lower()), None)
        if label is not None and label not in seen:
            seen.add(label)
            yield label
            if len(seen) >= 10:
                return

if __name__ == "__main__":
    with Path(sys.argv[1]).open(encoding="utf-8", errors="replace") as log:
        lines = list(summarize(log, Path(sys.argv[2])))
    print("\n".join(lines) if lines else "No allowlisted compiler location or build category found.")
