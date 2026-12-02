"""Package a Blender-authored reptile and its rest-marker manifest with OpenUSD."""
import argparse
import json
from pathlib import Path
from zipfile import ZIP_STORED, ZipFile

from pxr import Gf, Sdf, Usd, UsdGeom, UsdShade, UsdSkel, UsdUtils

MARKERS = ("boss_breath_origin", "boss_left_sole", "boss_right_sole")
DORSAL_MATERIAL = "Dorsal_osteoderm"
DORSAL_ROUGHNESS = 0.75


def package(source, asset, manifest):
    stage = Usd.Stage.Open(str(source))
    UsdGeom.SetStageUpAxis(stage, UsdGeom.Tokens.y)
    UsdGeom.SetStageMetersPerUnit(stage, 1)
    stage.GetRootLayer().Save()

    skeletons = [UsdSkel.Skeleton(prim) for prim in stage.Traverse()
                 if prim.IsA(UsdSkel.Skeleton)]
    assert len(skeletons) == 1, "Expected one deformation skeleton"
    skeleton = skeletons[0]
    joints = list(skeleton.GetJointsAttr().Get())
    assert len(joints) == len(set(joints)) == 41, "Invalid skin joint paths"
    assert len({name.rsplit("/", 1)[-1] for name in joints}) == len(joints)
    rest = skeleton.GetRestTransformsAttr().Get()
    assert all(all(abs(matrix[i][j] - (i == j)) < 0.00001
                   for i in range(3) for j in range(3)) for matrix in rest), "Wrong rest basis"

    # Follow the animated USD Skel layout used by the in-game characters.
    # This clip only establishes the neutral skin. The game drives every pose.
    neutral = UsdSkel.Animation.Define(stage, skeleton.GetPath().AppendChild("Neutral"))
    neutral.CreateJointsAttr(joints)
    translations, rotations, scales = UsdSkel.DecomposeTransforms(rest)
    channels = (neutral.CreateTranslationsAttr(), neutral.CreateRotationsAttr(), neutral.CreateScalesAttr())
    for channel, values in zip(channels, (translations, rotations, scales)):
        for frame in (0, 1):
            channel.Set(values, frame)
    UsdSkel.BindingAPI.Apply(skeleton.GetPrim()).CreateAnimationSourceRel().SetTargets([neutral.GetPath()])
    stage.SetStartTimeCode(0)
    stage.SetEndTimeCode(1)
    stage.GetRootLayer().Save()

    cache = UsdGeom.XformCache()
    markers = {prim.GetName(): list(cache.GetLocalToWorldTransform(prim).ExtractTranslation())
               for prim in stage.Traverse() if prim.GetName() in MARKERS}
    assert set(markers) == set(MARKERS)
    assert abs(markers["boss_left_sole"][1]) < 0.02
    assert abs(markers["boss_right_sole"][1]) < 0.02
    assert markers["boss_breath_origin"][2] < -8

    meshes = [UsdGeom.Mesh(prim) for prim in stage.Traverse() if prim.IsA(UsdGeom.Mesh)]
    assert len(meshes) == 11
    triangle_count = 0
    dorsal_groups = set()
    for mesh in meshes:
        material, _ = UsdShade.MaterialBindingAPI(mesh).ComputeBoundMaterial()
        parent_name = mesh.GetPrim().GetParent().GetName()
        if material.GetPrim().GetName() == DORSAL_MATERIAL:
            dorsal_groups.add(parent_name)
        binding = UsdSkel.BindingAPI(mesh.GetPrim())
        assert binding.GetSkeletonRel().GetTargets() == [skeleton.GetPath()]
        counts = mesh.GetFaceVertexCountsAttr().Get()
        assert all(count == 3 for count in counts)
        triangle_count += len(counts)
        influence_count = binding.GetJointWeightsPrimvar().GetElementSize()
        weights = binding.GetJointWeightsPrimvar().GetAttr().Get()
        assert all(abs(sum(weights[start:start + influence_count]) - 1) < 0.0001
                   for start in range(0, len(weights), influence_count)), mesh.GetPath()
    assert triangle_count <= 15000
    assert dorsal_groups == {f"boss_dorsal_{index}" for index in range(8)}
    signature_matches = []
    for prim in stage.Traverse():
        if prim.IsA(UsdShade.Material):
            shader = UsdShade.Material(prim).ComputeSurfaceSource()[0]
            roughness = shader.GetInput("roughness").Get()
            color = shader.GetInput("diffuseColor")
            if roughness is not None and abs(roughness - DORSAL_ROUGHNESS) < 0.005 and not color.HasConnectedSource():
                signature_matches.append(prim.GetName())
    assert signature_matches == [DORSAL_MATERIAL], "Dorsal material signature must be unique"

    assert UsdUtils.CreateNewARKitUsdzPackage(Sdf.AssetPath(str(source)), str(asset))
    with ZipFile(asset) as archive:
        assert archive.testzip() is None
        assert all(entry.compress_type == ZIP_STORED for entry in archive.infolist())
        assert len([entry for entry in archive.namelist() if entry.endswith(".png")]) == 4
    packed = Usd.Stage.Open(str(asset))
    assert UsdGeom.GetStageUpAxis(packed) == UsdGeom.Tokens.y
    assert UsdGeom.GetStageMetersPerUnit(packed) == 1
    for prim in packed.Traverse():
        if prim.IsA(UsdShade.Shader):
            texture = UsdShade.Shader(prim).GetInput("file").Get()
            assert not texture or texture.resolvedPath, prim.GetPath()
    bounds = Gf.Range3d()
    cache = UsdGeom.XformCache()
    for prim in packed.Traverse():
        if prim.IsA(UsdGeom.Mesh):
            to_root = cache.GetLocalToWorldTransform(prim)
            for point in UsdGeom.Mesh(prim).GetPointsAttr().Get():
                bounds.UnionWith(to_root.Transform(Gf.Vec3d(point)))
    dimensions = bounds.GetSize()
    assert abs(bounds.GetMin()[1]) < 0.02 and 15 < dimensions[1] < 16
    manifest.write_text(json.dumps({
        "joints": joints, "restTranslations": [list(translation) for translation in translations],
        "anchors": markers, "heightMeters": dimensions[1],
    }, indent=2) + "\n")
    print(f"{len(joints)} skin joints, {len(meshes)} meshes, {triangle_count} triangles")
    print(f"Neutral dimensions XYZ: {dimensions} m")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("asset", type=Path)
    parser.add_argument("manifest", type=Path)
    args = parser.parse_args()
    package(args.source.resolve(), args.asset.resolve(), args.manifest.resolve())
