#!/usr/bin/env bash
# Separate art environment; never modify bundled game assets.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
home="${MSC_ART_HOME:-$HOME/.cache/ministreetcity-art}"
usd="$home/usd/bin/python"
blender="$home/blender/bin/python"
case "${1:-help}" in
  setup)
    mkdir -p "$home"
    "${MSC_USD_PYTHON:-python3}" -m venv "$home/usd"
    "$usd" -m pip install 'numpy==2.2.6' 'usd-core==25.11'
    "$usd" -c 'from pxr import Usd, Sdf, UsdSkel; import numpy; assert hasattr(Sdf,"ZipFileWriter"); print("OpenUSD ready:", Usd.GetVersion())'
    ;;
  setup-blender)
    mkdir -p "$home"
    "${MSC_BLENDER_PYTHON:-python3.11}" -m venv "$home/blender"
    "$blender" -m pip install 'bpy==4.5.3'
    "$blender" -c 'import bpy; print("Blender ready:", bpy.app.version_string)'
    ;;
  fit-danya)
    src="$root/MiniStreetCity/danya.usdz"
    mkdir -p "$home/candidates"
    output="$(mktemp -d "$home/candidates/danya.XXXXXXXX")/danya.usdz"
    test -x "$usd" || { echo 'Run setup first' >&2; exit 1; }
    "$usd" "$root/Tools/Realism/fit-danya-glasses.py" --self-test
    "$usd" "$root/Tools/Realism/fit-danya-glasses.py" "$src" "$output"
    "$usd" - "$src" "$output" <<'PY'
import sys, hashlib, zipfile
from pxr import Usd, UsdSkel
def snapshot(path):
    stage=Usd.Stage.Open(path)
    assert stage, path
    rigs=[p for p in stage.Traverse() if p.IsA(UsdSkel.Skeleton)]
    anim=[p for p in stage.Traverse() if p.IsA(UsdSkel.Animation)]
    assert len(rigs)==1 and len(UsdSkel.Skeleton(rigs[0]).GetJointsAttr().Get())==69
    assert anim, "Missing animation"
    return [(str(p.GetPath()), [(a.GetName(), str(a.Get()), [(t,str(a.Get(t))) for t in a.GetTimeSamples()]) for a in p.GetAttributes()]) for p in rigs+anim], (stage.GetStartTimeCode(),stage.GetEndTimeCode(),stage.GetTimeCodesPerSecond())
assert snapshot(sys.argv[1])==snapshot(sys.argv[2]), "Rig or animation changed"
with zipfile.ZipFile(sys.argv[1]) as a, zipfile.ZipFile(sys.argv[2]) as b:
    assert not b.testzip()
    assert a.namelist()==b.namelist()
    for name in a.namelist()[1:]:
        assert a.read(name)==b.read(name), "Changed embedded resource: "+name
print("Candidate validated: 69 joints, unchanged authored skeleton/animation and embedded resources")
print("Candidate SHA256:",hashlib.sha256(open(sys.argv[2],"rb").read()).hexdigest())
PY
    printf 'Candidate only (not integrated): %s\n' "$output"
    ;;
  check)
    "$usd" -c 'from pxr import Usd; print("OpenUSD:",Usd.GetVersion())'
    "$blender" -c 'import bpy; print("Blender:",bpy.app.version_string)'
    ;;
  *)
    echo "Usage: bash Tools/Realism/character-workbench.sh {setup|setup-blender|fit-danya|check}"
    ;;
esac
