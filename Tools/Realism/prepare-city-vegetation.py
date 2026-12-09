"""Build city-vegetation.usdz from Poly Haven's 1k glTF downloads and the bundled palm.

Usage: python prepare-city-vegetation.py SOURCE_DIR OUTPUT.usdz --blender /path/to/blender
See ASSETS.md for source directory names and the shrub alpha map.
"""
import argparse
import json
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory

import numpy as np

project = Path(__file__).resolve().parents[2]


def extract(source, scratch):
    import bpy

    # Each level has one budget across all of its material groups.
    recipes = [
        ("Palm", "street-tree", None, {"Far": 1300}),
        ("Quiver", "quiver_tree_01", None, {"Near": 7200, "Far": 1050}),
        ("YoungQuiver", "quiver_tree_02", None, {"Near": 4400, "Far": 680}),
        ("ShrubA", "shrub_02", "shrub_02_a", {"Near": 1400}),
        ("ShrubB", "shrub_02", "shrub_02_c", {"Near": 1500}),
    ]
    manifest = []
    for kind, asset, object_name, levels in recipes:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        if kind == "Palm":
            bpy.ops.wm.usd_import(filepath=str(project / "MiniStreetCity/street-tree.usdz"))
        else:
            bpy.ops.import_scene.gltf(filepath=str(source / asset / (asset + ".gltf")))
        objects = [obj for obj in bpy.context.scene.objects if obj.type == "MESH"
                   and (object_name is None or obj.name == object_name)]
        if len(objects) != 1:
            raise RuntimeError(f"Unexpected mesh selection for {kind}: {[o.name for o in objects]}")
        obj = objects[0]
        transform = np.array(obj.matrix_world)
        def world(points):
            p = points @ transform[:3, :3].T + transform[:3, 3]
            return p[:, [0, 2, 1]] * [1, 1, -1]

        original = world(np.array([v.co for v in obj.data.vertices]))
        lower, upper = original.min(0), original.max(0)
        pivot = (lower + upper) / 2
        pivot[1] = lower[1]
        height = upper[1] - lower[1]
        diameter = 2 * np.linalg.norm((original - pivot)[:, [0, 2]], axis=1).max()
        unit = diameter if kind.startswith("Shrub") else height
        obj.data.calc_loop_triangles()
        count = len(obj.data.loop_triangles)
        for level, budget in levels.items():
            mod = obj.modifiers.new("Mobile silhouette", "DECIMATE")
            mod.ratio = min(1, budget / count)
            graph = bpy.context.evaluated_depsgraph_get()
            evaluated = obj.evaluated_get(graph)
            mesh = evaluated.to_mesh()
            mesh.calc_loop_triangles()
            verts = (world(np.array([v.co for v in mesh.vertices])) - pivot) / unit
            faces = np.array([t.vertices[:] for t in mesh.loop_triangles])
            verts[:, 1] -= verts[faces, 1].min()
            loops = np.array([t.loops[:] for t in mesh.loop_triangles])
            slots = np.array([t.material_index for t in mesh.loop_triangles])
            normals = np.array([n.vector[:] for n in mesh.corner_normals]) @ np.linalg.inv(transform[:3, :3])
            normals = normals[:, [0, 2, 1]] * [1, 1, -1]
            normals /= np.maximum(1e-12, np.linalg.norm(normals, axis=1, keepdims=True))
            uv_layer = mesh.uv_layers.active
            uv = np.array([v.uv[:] for v in uv_layer.data]) if uv_layer else None
            for slot in np.unique(slots):
                mat = mesh.materials[int(slot)]
                selected = (slots == slot)
                tri = faces[selected]
                # Tiny scan slivers can collapse to a line when the reducer coalesces vertices.
                pts = verts[tri]
                valid = np.linalg.norm(np.cross(pts[:, 1]-pts[:, 0], pts[:, 2]-pts[:, 0]), axis=1) > 1e-12
                indices, local_faces = np.unique(tri[valid].reshape(-1), return_inverse=True)
                corners = loops[selected][valid].reshape(-1)
                label = f"{kind}_{level}_{slot}"
                arrays = dict(points=verts[indices].astype("f"), faces=local_faces.astype("i"),
                              normals=normals[corners].astype("f"))
                if uv is not None:
                    arrays["uv"] = uv[corners].astype("f")
                np.savez(scratch / (label + ".npz"), **arrays)
                info = dict(name=label, kind=kind, level=level, asset=asset, material=mat.name)
                if kind == "Palm":
                    node = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
                    info.update(color=list(node.inputs['Base Color'].default_value[:3]),
                                roughness=node.inputs['Roughness'].default_value)
                manifest.append(info)
            evaluated.to_mesh_clear()
            obj.modifiers.remove(mod)
    (scratch / "manifest.json").write_text(json.dumps(manifest))


def package(source, output, scratch):
    from PIL import Image
    from pxr import Sdf, Tf, Usd, UsdGeom, UsdShade, Vt

    stage = Usd.Stage.CreateNew(str(scratch / "PlantLibrary.usdc"))
    UsdGeom.SetStageMetersPerUnit(stage, 1)
    UsdGeom.SetStageUpAxis(stage, UsdGeom.Tokens.y)
    stage.SetDefaultPrim(UsdGeom.Xform.Define(stage, "/PlantLibrary").GetPrim())
    materials = {}
    maps = []
    def make_material(info):
        name = info["material"]
        path = "/PlantLibrary/Looks/" + Tf.MakeValidIdentifier(name)
        mat = UsdShade.Material.Define(stage, path)
        shader = UsdShade.Shader.Define(stage, path + "/Surface")
        shader.CreateIdAttr("UsdPreviewSurface")
        mat.CreateSurfaceOutput().ConnectToSource(shader.ConnectableAPI(), "surface")
        shader.CreateInput("roughness", Sdf.ValueTypeNames.Float).Set(info.get("roughness", 0.79))
        if info["kind"] == "Palm":
            shader.CreateInput("diffuseColor", Sdf.ValueTypeNames.Color3f).Set(tuple(info["color"]))
            return mat
        reader = UsdShade.Shader.Define(stage, path + "/UV")
        reader.CreateIdAttr("UsdPrimvarReader_float2")
        reader.CreateInput("varname", Sdf.ValueTypeNames.Token).Set("st")
        reader.CreateOutput("result", Sdf.ValueTypeNames.Float2)
        folder = source / info["asset"] / "textures"
        for suffix, channel, output_type in [
            ("diff", "diffuseColor", Sdf.ValueTypeNames.Color3f),
            ("nor_gl", "normal", Sdf.ValueTypeNames.Normal3f),
            ("arm", "roughness", Sdf.ValueTypeNames.Float),
        ]:
            image = Image.open(folder / f"{name}_{suffix}_1k.jpg").convert("RGB")
            limit = 768 if channel == "diffuseColor" else 256
            image.thumbnail((limit, limit), Image.Resampling.LANCZOS)
            alpha = info["asset"] == "shrub_02" and channel == "diffuseColor"
            if alpha:
                mask = Image.open(folder / "shrub-alpha.png").convert("L")
                image.putalpha(mask.resize(image.size, Image.Resampling.LANCZOS))
            if channel == "roughness":
                image = image.getchannel("G")
            filename = name + "_" + suffix + (".png" if alpha else ".jpg")
            image.save(scratch / filename, quality=89)
            maps.append(filename)
            tex = UsdShade.Shader.Define(stage, path + "/" + channel)
            tex.CreateIdAttr("UsdUVTexture")
            tex.CreateInput("file", Sdf.ValueTypeNames.Asset).Set(Sdf.AssetPath("./" + filename))
            space = "sRGB" if channel == "diffuseColor" else "raw"
            tex.CreateInput("sourceColorSpace", Sdf.ValueTypeNames.Token).Set(space)
            for axis in ("wrapS", "wrapT"):
                tex.CreateInput(axis, Sdf.ValueTypeNames.Token).Set("repeat")
            tex.CreateInput("st", Sdf.ValueTypeNames.Float2).ConnectToSource(reader.ConnectableAPI(), "result")
            if channel == "normal":
                tex.CreateInput("scale", Sdf.ValueTypeNames.Float4).Set((2, 2, 2, 1))
                tex.CreateInput("bias", Sdf.ValueTypeNames.Float4).Set((-1, -1, -1, 0))
            out = "r" if channel == "roughness" else "rgb"
            tex.CreateOutput(out, Sdf.ValueTypeNames.Float if out == "r" else Sdf.ValueTypeNames.Float3)
            shader.CreateInput(channel, output_type).ConnectToSource(tex.ConnectableAPI(), out)
            if alpha:
                tex.CreateOutput("a", Sdf.ValueTypeNames.Float)
                shader.CreateInput("opacity", Sdf.ValueTypeNames.Float).ConnectToSource(tex.ConnectableAPI(), "a")
                shader.CreateInput("opacityThreshold", Sdf.ValueTypeNames.Float).Set(0.4)
        return mat

    counts = {}
    for info in json.loads((scratch / "manifest.json").read_text()):
        path = "/PlantLibrary/" + info["kind"] + "/" + info["kind"] + info["level"]
        UsdGeom.Xform.Define(stage, path.rsplit("/", 1)[0])
        UsdGeom.Xform.Define(stage, path)
        mesh = UsdGeom.Mesh.Define(stage, path + "/" + info["name"])
        with np.load(scratch / (info["name"] + ".npz")) as data:
            mesh.CreateSubdivisionSchemeAttr("none")
            mesh.CreateDoubleSidedAttr(True)
            mesh.CreatePointsAttr(Vt.Vec3fArray.FromNumpy(data["points"]))
            n = len(data["faces"]) // 3
            mesh.CreateFaceVertexIndicesAttr(Vt.IntArray.FromNumpy(data["faces"]))
            mesh.CreateFaceVertexCountsAttr(Vt.IntArray.FromNumpy(np.full(n, 3, dtype="i")))
            mesh.CreateNormalsAttr(Vt.Vec3fArray.FromNumpy(data["normals"]))
            mesh.SetNormalsInterpolation("faceVarying")
            if "uv" in data:
                UsdGeom.PrimvarsAPI(mesh).CreatePrimvar("st", Sdf.ValueTypeNames.TexCoord2fArray,
                    "faceVarying").Set(Vt.Vec2fArray.FromNumpy(data["uv"]))
        if info["material"] not in materials:
            materials[info["material"]] = make_material(info)
        UsdShade.MaterialBindingAPI.Apply(mesh.GetPrim()).Bind(materials[info["material"]])
        counts[path] = counts.get(path, 0) + n
    stage.GetRootLayer().Save()
    with Sdf.ZipFileWriter.CreateNew(str(output)) as z:
        for name in ["PlantLibrary.usdc", *maps]:
            z.AddFile(str(scratch / name), name)
    print(counts)


if __name__ == "__main__":
    if "--" in sys.argv:
        source, scratch = map(Path, sys.argv[sys.argv.index("--") + 1:])
        extract(source, scratch)
    else:
        parser = argparse.ArgumentParser(description=__doc__)
        parser.add_argument("source", type=Path)
        parser.add_argument("output", type=Path)
        parser.add_argument("--blender", default="blender")
        args = parser.parse_args()
        with TemporaryDirectory() as tmp:
            subprocess.run([args.blender, "-b", "-t", "2", "--python-exit-code", "1", "-P", __file__, "--",
                            str(args.source.resolve()), tmp], check=True)
            package(args.source, args.output.resolve(), Path(tmp))
