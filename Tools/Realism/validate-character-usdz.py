"""Validate candidate USDZ structure and measure animation joints in world metres.

Run separately from bpy to avoid loading two OpenUSD runtimes into one process.
This is structural validation, not an assessment of facial likeness or seat clearance.
"""
import json
import math
from pathlib import Path
import sys
import zipfile
from pxr import Usd, UsdGeom, UsdSkel, UsdShade

NAMES = ("danya", "tolik", "roma")
JOINTS = ("Hips", "Head", "LeftLeg", "RightLeg", "LeftFoot", "RightFoot", "LeftHand", "RightHand")

def inspect(path: Path, require_hat=True):
    with zipfile.ZipFile(path) as archive:
        if archive.testzip() is not None:
            raise ValueError(f"Corrupt package: {path}")
    stage = Usd.Stage.Open(str(path))
    if not stage:
        raise ValueError(f"Cannot open {path}")
    if UsdGeom.GetStageUpAxis(stage) != UsdGeom.Tokens.y:
        raise ValueError(f"Expected Y-up stage: {path}")
    metres = UsdGeom.GetStageMetersPerUnit(stage)
    if not math.isfinite(metres) or metres <= 0:
        raise ValueError(f"Invalid unit scale: {path}")
    prims = list(stage.Traverse())
    skeletons = [UsdSkel.Skeleton(p) for p in prims if p.IsA(UsdSkel.Skeleton)]
    animations = [UsdSkel.Animation(p) for p in prims if p.IsA(UsdSkel.Animation)]
    meshes = [UsdGeom.Mesh(p) for p in prims if p.IsA(UsdGeom.Mesh)]
    materials = [str(p.GetName()) for p in prims if p.IsA(UsdShade.Material)]
    if len(skeletons) != 1 or not animations or not meshes:
        raise ValueError(f"Missing skeleton, animation or geometry: {path}")
    hat_materials = [m for m in materials if "bucket" in m.lower() and "hat" in m.lower()]
    if require_hat and not hat_materials:
        raise ValueError(f"Missing bucket hat material: {path}; materials={materials}")
    skel = skeletons[0]
    joints = [str(j) for j in skel.GetJointsAttr().Get()]
    joint_indices = {}
    for name in JOINTS:
        matches = [i for i,j in enumerate(joints) if j.split("/")[-1] == name]
        if len(matches) != 1:
            raise ValueError(f"Missing or ambiguous {name} in {path}")
        joint_indices[name] = matches[0]
    cache = UsdSkel.Cache()
    roots = [p for p in prims if p.IsA(UsdSkel.Root)]
    for root in roots:
        cache.Populate(UsdSkel.Root(root), Usd.PrimDefaultPredicate)
    query = cache.GetSkelQuery(skel)
    if not query:
        raise ValueError(f"No usable skeleton query: {path}")
    samples = {}
    for seconds in (0, 7, 14, 21, 28, 29.8, 35, 36.8):
        time = Usd.TimeCode(seconds * stage.GetTimeCodesPerSecond())
        xforms = query.ComputeJointWorldTransforms(UsdGeom.XformCache(time))
        if len(xforms) != len(joints):
            raise ValueError(f"Incomplete joint transforms: {path}")
        sample = {}
        for name, i in joint_indices.items():
            v = xforms[i].ExtractTranslation()
            xyz = [float(v[k]) * metres for k in range(3)]
            if not all(math.isfinite(v) for v in xyz):
                raise ValueError(f"Non-finite joint transform: {path}")
            sample[name] = xyz
        samples[str(seconds)] = sample
    if stage.GetEndTimeCode() / stage.GetTimeCodesPerSecond() < 36.7:
        raise ValueError(f"Truncated animation timeline: {path}")
    return {"file": path.name, "metresPerUnit": metres, "joints": len(joints),
            "meshes": len(meshes), "animations": len(animations), "hatMaterials": hat_materials,
            "timelineSeconds": stage.GetEndTimeCode() / stage.GetTimeCodesPerSecond(),
            "jointSamplesWorldMetres": samples}

if __name__ == "__main__":
    directory = Path(sys.argv[1])
    report = [inspect(directory / (name + ".usdz")) for name in NAMES]
    (directory / "usdz-validation.json").write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps(report, indent=2))
