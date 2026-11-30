"""Normalize and batch the CC0 Innerscene sedan. Requires OpenUSD, NumPy and Pillow."""

import argparse
import io
import zipfile
from array import array
from collections import defaultdict
from pathlib import Path
from tempfile import TemporaryDirectory

import numpy as np
from PIL import Image
from pxr import Gf, Sdf, Usd, UsdGeom, UsdShade, UsdUtils, Vt


def game_axes(vector):
    # Source: Z up, -X nose. Game: Y up, -Z nose.
    return Gf.Vec3d(vector[1], vector[2], vector[0])


def srgb_to_linear(channel):
    unit = channel / 255
    return unit / 12.92 if unit <= 0.04045 else ((unit + 0.055) / 1.055) ** 2.4


def copy_material(source, target, archive):
    material = UsdShade.Material.Define(target, f"/Sedan/Looks/{source.GetPrim().GetName()}")
    shader = UsdShade.Shader.Define(target, material.GetPath().AppendChild("Surface"))
    shader.CreateIdAttr("UsdPreviewSurface")
    original, _, _ = source.ComputeSurfaceSource()
    for prop in original.GetInputs():
        name = prop.GetBaseName()
        if name == "diffuseColor":
            texture = UsdShade.Shader(prop.GetConnectedSources()[0][0].source)
            filename = texture.GetInput("file").Get().path.removeprefix("./")
            with Image.open(io.BytesIO(archive.read(filename))) as swatch:
                rgb = swatch.convert("RGB").resize((1, 1), Image.Resampling.BOX).getpixel((0, 0))
            color = Gf.Vec3f(*(srgb_to_linear(channel) for channel in rgb))
            shader.CreateInput(name, Sdf.ValueTypeNames.Color3f).Set(color)
        elif name != "specular":
            shader.CreateInput(name, prop.GetTypeName()).Set(prop.Get())
    material.CreateSurfaceOutput().ConnectToSource(shader.CreateOutput("surface", Sdf.ValueTypeNames.Token))
    return material


def wheel_name(center):
    side = "left" if center[0] < 0 else "right"
    axle = "front" if center[2] < 0 else "rear"
    return f"wheel_{axle}_{side}"


def is_rotating_wheel_part(name):
    return any(part in name for part in (
        "Center_cap", "_Lug_", "Sculpted_tyre", "Siped_tread_blocks",
        "Alloy_five_spoke_rim", "Valve_stem", "Brake_rotor_hat",
        "Ventilated_brake_rotor", "Rotor_drill_recess",
    ))


def prepare(source_path, output_path):
    source = Usd.Stage.Open(str(source_path))
    assert UsdGeom.GetStageUpAxis(source) == UsdGeom.Tokens.z
    assert UsdGeom.GetStageMetersPerUnit(source) == 1
    cache = UsdGeom.XformCache()
    bounds = UsdGeom.BBoxCache(Usd.TimeCode.Default(), [UsdGeom.Tokens.default_])
    source_bounds = bounds.ComputeWorldBound(source.GetDefaultPrim()).ComputeAlignedRange()
    center = game_axes(source_bounds.GetMidpoint())
    origin = Gf.Vec3d(center[0], source_bounds.GetMin()[2], center[2])

    meshes = [UsdGeom.Mesh(prim) for prim in source.Traverse() if prim.IsA(UsdGeom.Mesh)]
    wheel_centers = {}
    for mesh in meshes:
        part = mesh.GetPrim().GetParent()
        if "Sculpted_tyre" in part.GetName():
            box = bounds.ComputeWorldBound(mesh.GetPrim()).ComputeAlignedRange()
            pivot = game_axes(box.GetMidpoint()) - origin
            wheel_centers[wheel_name(pivot)] = pivot
    assert len(wheel_centers) == 4
    assert all(0.32 < pivot[1] < 0.42 for pivot in wheel_centers.values())

    with TemporaryDirectory() as temp, zipfile.ZipFile(source_path) as archive:
        layer_path = str(Path(temp) / "street-sedan.usdc")
        target = Usd.Stage.CreateNew(layer_path)
        UsdGeom.SetStageUpAxis(target, UsdGeom.Tokens.y)
        UsdGeom.SetStageMetersPerUnit(target, 1)
        sedan = UsdGeom.Xform.Define(target, "/Sedan")
        target.SetDefaultPrim(sedan.GetPrim())
        body = UsdGeom.Xform.Define(target, "/Sedan/Body")
        wheels = UsdGeom.Xform.Define(target, "/Sedan/Wheels")
        UsdGeom.Scope.Define(target, "/Sedan/Looks")
        for name, pivot in wheel_centers.items():
            wheel = UsdGeom.Xform.Define(target, wheels.GetPath().AppendChild(name))
            wheel.AddTranslateOp().Set(pivot)

        # Use the existing cabin geometry to locate each cushion. Seat anchors
        # denote the top of the cushion in the vehicle's coordinate system.
        seat_parts = {
            "Contoured_seat_cushion": "seat_driver",
            "Contoured_seat_cushion_001": "seat_front_passenger",
            "Contoured_seat_cushion_003": "seat_rear_passenger",
        }
        seat_centers = {}
        for mesh in meshes:
            name = seat_parts.get(mesh.GetPrim().GetParent().GetName())
            if name is None:
                continue
            cushion = bounds.ComputeWorldBound(mesh.GetPrim()).ComputeAlignedRange()
            point = game_axes(cushion.GetMidpoint()) - origin
            point[1] = cushion.GetMax()[2] - origin[1]
            seat = UsdGeom.Xform.Define(target, sedan.GetPath().AppendChild(name))
            seat.AddTranslateOp().Set(point)
            seat_centers[name] = point
        assert len(seat_centers) == len(seat_parts)

        materials = {}
        batches = defaultdict(lambda: (array("f"), array("i"), array("f")))
        for mesh in meshes:
            prim = mesh.GetPrim()
            material, _ = UsdShade.MaterialBindingAPI(prim).ComputeBoundMaterial()
            material_name = material.GetPrim().GetName()
            if material_name not in materials:
                materials[material_name] = copy_material(material, target, archive)
            group = body.GetPath()
            pivot = Gf.Vec3d(0)
            part_name = prim.GetParent().GetName()
            if part_name in seat_parts:
                name = seat_parts[part_name]
                pivot = seat_centers[name]
                group = sedan.GetPath().AppendChild(name)
            elif is_rotating_wheel_part(part_name):
                box = bounds.ComputeWorldBound(prim).ComputeAlignedRange()
                part_center = game_axes(box.GetMidpoint()) - origin
                name = wheel_name(part_center)
                pivot = wheel_centers[name]
                group = wheels.GetPath().AppendChild(name)
            points, indices, normals = batches[(group, material_name)]
            matrix = cache.GetLocalToWorldTransform(prim)
            normal_matrix = matrix.GetInverse().GetTranspose()
            point_offset = len(points) // 3
            for point in mesh.GetPointsAttr().Get():
                points.extend(game_axes(matrix.Transform(Gf.Vec3d(point))) - origin - pivot)
            assert set(mesh.GetFaceVertexCountsAttr().Get()) == {3}
            assert mesh.GetNormalsInterpolation() == UsdGeom.Tokens.faceVarying
            indices.extend(i + point_offset for i in mesh.GetFaceVertexIndicesAttr().Get())
            for normal in mesh.GetNormalsAttr().Get():
                normals.extend(game_axes(normal_matrix.TransformDir(Gf.Vec3d(normal))).GetNormalized())

        for (group, name), (points, indices, normals) in sorted(batches.items()):
            mesh = UsdGeom.Mesh.Define(target, group.AppendChild(name))
            mesh.CreateSubdivisionSchemeAttr().Set(UsdGeom.Tokens.none)
            mesh.CreatePointsAttr().Set(Vt.Vec3fArray.FromNumpy(np.asarray(points).reshape((-1, 3))))
            mesh.CreateFaceVertexIndicesAttr().Set(Vt.IntArray.FromNumpy(np.asarray(indices)))
            mesh.CreateFaceVertexCountsAttr().Set(Vt.IntArray(len(indices) // 3, 3))
            mesh.CreateNormalsAttr().Set(Vt.Vec3fArray.FromNumpy(np.asarray(normals).reshape((-1, 3))))
            mesh.SetNormalsInterpolation(UsdGeom.Tokens.faceVarying)
            mesh.CreateExtentAttr().Set(UsdGeom.PointBased.ComputeExtent(mesh.GetPointsAttr().Get()))
            UsdShade.MaterialBindingAPI.Apply(mesh.GetPrim()).Bind(materials[name])
        target.GetRootLayer().Save()
        assert UsdUtils.CreateNewARKitUsdzPackage(Sdf.AssetPath(layer_path), str(output_path))
        print(f"{len(meshes)} source meshes batched into {len(batches)} material groups")
        for name, pivot in sorted(wheel_centers.items()):
            print(name, pivot)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    prepare(args.source.resolve(), args.output.resolve())
