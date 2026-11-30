"""Convert the CC0 Innerscene Palm, light asset to a mobile USDZ.

Run with Blender 4.5 LTS and pass the source GLB and destination USDZ after --.
"""

import argparse
from pathlib import Path
import sys

import bpy


def simplify(obj, ratio: float) -> None:
    bpy.context.view_layer.objects.active = obj
    modifier = obj.modifiers.new(name="Mobile geometry", type="DECIMATE")
    modifier.ratio = ratio
    bpy.ops.object.modifier_apply(modifier=modifier.name)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("destination", type=Path)
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1 :])
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(args.source))

    meshes = [obj for obj in bpy.context.scene.objects if obj.type == "MESH"]
    if len(meshes) != 65:
        raise RuntimeError("The source shape differs from the Innerscene Palm, light asset")

    bpy.ops.object.select_all(action="DESELECT")
    for obj in meshes:
        obj.select_set(True)
        if obj.data.name.startswith("Palm leaflets"):
            simplify(obj, ratio=0.55)
        elif obj.data.name.startswith("Torus"):
            simplify(obj, ratio=0.05)
        elif obj.data.name.startswith("Arching frond rachis"):
            simplify(obj, ratio=0.10)
        elif obj.data.name == "Sphere":
            simplify(obj, ratio=0.4)

    bpy.ops.object.join()
    palm = bpy.context.object
    matrix = palm.matrix_world.copy()
    palm.parent = None
    palm.matrix_world = matrix
    palm.name = "Palm"
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    palm.data.calc_loop_triangles()
    triangles = len(palm.data.loop_triangles)
    if triangles > 4500:
        raise RuntimeError(f"Tree exceeds the mobile mesh budget: {triangles} triangles")

    result = bpy.ops.wm.usd_export(
        filepath=str(args.destination),
        root_prim_path="/StreetTree",
        selected_objects_only=True,
        export_animation=False,
        export_cameras=False,
        export_lights=False,
        export_mesh_colors=False,
        export_subdivision="IGNORE",
        convert_orientation=True,
        export_global_up_selection="Y",
        export_global_forward_selection="NEGATIVE_Z",
        triangulate_meshes=True,
    )
    if result != {"FINISHED"} or not args.destination.is_file():
        raise RuntimeError(f"USDZ export failed for {args.source}")
    print(f"Exported palm with {triangles} triangles and {len(palm.data.materials)} PBR materials")


if __name__ == "__main__":
    main()
