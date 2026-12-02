"""Package the prepared helicopter's Y-up scene and self-contained textures."""
from pathlib import Path
import sys
from zipfile import ZipFile

from pxr import Gf, Sdf, Usd, UsdGeom, UsdShade, UsdUtils, UsdValidation

source, destination = (Path(arg).resolve() for arg in sys.argv[1:])
stage = Usd.Stage.Open(str(source))
UsdGeom.SetStageUpAxis(stage, UsdGeom.Tokens.y)
UsdGeom.SetStageMetersPerUnit(stage, 1)
stage.GetRootLayer().Save()
assert UsdUtils.CreateNewARKitUsdzPackage(Sdf.AssetPath(str(source)), str(destination))

with ZipFile(destination) as archive:
    assert archive.testzip() is None
    assert len([name for name in archive.namelist() if name.endswith('.png')]) == 3
stage = Usd.Stage.Open(str(destination))
root = stage.GetDefaultPrim()
assert root.GetName() == 'LightHelicopter'
for name in ('airframe', 'glass', 'lights', 'rotor', 'tail_rotor', 'helicopter_muzzle'):
    assert root.GetChild(name), name
assert UsdGeom.GetStageUpAxis(stage) == UsdGeom.Tokens.y
assert UsdGeom.GetStageMetersPerUnit(stage) == 1
cache = UsdGeom.BBoxCache(Usd.TimeCode.Default(), [UsdGeom.Tokens.default_])
meshes = [p for p in stage.Traverse() if p.IsA(UsdGeom.Mesh)]
triangles = 0
for prim in meshes:
    counts = UsdGeom.Mesh(prim).GetFaceVertexCountsAttr().Get()
    assert all(count == 3 for count in counts), prim.GetPath()
    triangles += len(counts)
assert len(meshes) == 5 and triangles == 21926
for name in ('rotor', 'tail_rotor'):
    prim = root.GetChild(name)
    matrix = UsdGeom.Xformable(prim).GetLocalTransformation()
    position = matrix.ExtractTranslation()
    expected = Gf.Matrix4d(1).SetTranslate(position)
    assert Gf.IsClose(expected, matrix, 1e-6), (name, matrix)
    assert any(child.IsA(UsdGeom.Mesh) or any(grandchild.IsA(UsdGeom.Mesh) for grandchild in child.GetChildren()) for child in prim.GetChildren())
    print(name, 'position:', position)
for prim in stage.Traverse():
    if prim.IsA(UsdShade.Shader):
        shader = UsdShade.Shader(prim)
        if shader.GetIdAttr().Get() == 'UsdUVTexture':
            assert shader.GetInput('file').Get().resolvedPath, prim.GetPath()
for name in ('airframe', 'glass', 'lights', 'rotor', 'tail_rotor'):
    prim = root.GetChild(name)
    bounds = cache.ComputeWorldBound(prim).ComputeAlignedRange()
    print(f'{name}: {bounds.GetMin()} .. {bounds.GetMax()}')
bounds = cache.ComputeWorldBound(root).ComputeAlignedRange()
assert abs(bounds.GetMin()[1]) < 1e-5
print('overall XYZ m:', bounds.GetSize())
print('bytes', destination.stat().st_size)
validators = UsdValidation.ValidationRegistry().GetOrLoadAllValidators()
failures = UsdValidation.ValidationContext(validators).Validate(stage)
assert not failures, failures
print(f'{len(validators)} OpenUSD validators passed')
