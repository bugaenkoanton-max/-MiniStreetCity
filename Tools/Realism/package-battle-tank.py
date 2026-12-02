"""Package the compact tank USD and verify the app's visual rig contract.

Usage: python package-battle-tank.py input.usdc battle-tank.usdz battle-tank-tracks.json
"""
import json
import math
import sys
from pathlib import Path
from zipfile import ZipFile

from pxr import Gf, Sdf, Usd, UsdGeom, UsdShade, UsdUtils, UsdValidation

source, output, metadata = (Path(arg).resolve() for arg in sys.argv[1:])
stage = Usd.Stage.Open(str(source))
UsdGeom.SetStageUpAxis(stage, UsdGeom.Tokens.y)
UsdGeom.SetStageMetersPerUnit(stage, 1)
stage.GetRootLayer().Save()
assert UsdUtils.CreateNewARKitUsdzPackage(Sdf.AssetPath(str(source)), str(output))
with ZipFile(output) as archive:
    assert archive.testzip() is None
    assert len([name for name in archive.namelist() if name.endswith('.png')]) == 3
stage = Usd.Stage.Open(str(output))
root = stage.GetDefaultPrim()
tread = root.GetChild('tank_tread')
turret = root.GetChild('tank_turret')
barrel = turret.GetChild('tank_barrel')
muzzle = barrel.GetChild('tank_muzzle')
assert root.GetName() == 'BattleTank' and all((tread, turret, barrel, muzzle, root.GetChild('tank_hull')))
assert any(child.GetName() == "tank_tread" and child.IsA(UsdGeom.Mesh) for child in tread.GetChildren())
for prim in (tread, turret, barrel, muzzle):
    matrix = UsdGeom.Xformable(prim).GetLocalTransformation()
    position = matrix.ExtractTranslation()
    assert Gf.IsClose(Gf.Matrix4d(1).SetTranslate(position), matrix, 1e-6), prim.GetPath()
    if prim == tread:
        assert position.GetLength() < 1e-6
    print(prim.GetPath(), position)
assert UsdGeom.GetStageUpAxis(stage) == UsdGeom.Tokens.y
assert UsdGeom.GetStageMetersPerUnit(stage) == 1
rig = json.loads(metadata.read_text())
loop = rig['loopYZ']
assert len(loop) == 91 and len({tuple(sample) for sample in loop}) == 91
assert rig['linkCount'] == 40 and .65 < rig['centerX'] < .67
length = sum(math.dist(a, b) for a, b in zip(loop, loop[1:] + loop[:1]))
box = UsdGeom.BBoxCache(Usd.TimeCode.Default(), [UsdGeom.Tokens.default_])
tread_bounds = box.ComputeWorldBound(tread).ComputeAlignedRange()
assert math.isclose(tread_bounds.GetSize()[2], .92 * length / rig['linkCount'], abs_tol=.00001)
assert abs(min(sample[0] for sample in loop) + tread_bounds.GetMin()[1]) < .00001
hull = box.ComputeWorldBound(root.GetChild('tank_hull')).ComputeAlignedRange()
print(f'Hull dimensions {hull.GetSize()} m, track loop {length:.5f} m, tread dimensions {tread_bounds.GetSize()} m')
meshes = [UsdGeom.Mesh(p) for p in stage.Traverse() if p.IsA(UsdGeom.Mesh)]
counts = [mesh.GetFaceVertexCountsAttr().Get() for mesh in meshes]
assert len(meshes) == 4 and sum(map(len, counts)) == 15395
assert all(count == 3 for array in counts for count in array)
for prim in stage.Traverse():
    if prim.IsA(UsdShade.Shader):
        shader = UsdShade.Shader(prim)
        if shader.GetIdAttr().Get() == 'UsdUVTexture':
            assert shader.GetInput('file').Get().resolvedPath, prim.GetPath()
validators = UsdValidation.ValidationRegistry().GetOrLoadAllValidators()
failures = UsdValidation.ValidationContext(validators).Validate(stage)
assert not failures, failures
print(f'{len(validators)} OpenUSD validators passed; {output.stat().st_size} bytes')
