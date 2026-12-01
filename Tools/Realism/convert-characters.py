"""Convert the game's authored GLB character timelines to offline RealityKit assets."""

import argparse
import math
from pathlib import Path
import sys

import bpy
from mathutils import Matrix


def export_character(source: Path, destination: Path) -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = 30
    scene.frame_start = 0
    bpy.ops.import_scene.gltf(filepath=str(source))

    armatures = [obj for obj in scene.objects if obj.type == "ARMATURE"]
    if len(armatures) != 1 or not bpy.data.actions:
        raise RuntimeError(f"Expected one animated character in {source}")

    # glTF +Z faces Blender -Y. The USD exporter maps Blender +Y to game -Z.
    turn = Matrix.Rotation(math.pi, 4, "Z")
    for obj in scene.objects:
        if obj.parent is None:
            obj.matrix_world = turn @ obj.matrix_world

    scene.frame_end = max(round(action.frame_range[1]) for action in bpy.data.actions)
    result = bpy.ops.wm.usd_export(
        filepath=str(destination),
        root_prim_path="/Character",
        export_animation=True,
        export_armatures=True,
        export_shapekeys=True,
        export_lights=False,
        export_cameras=False,
        export_mesh_colors=False,
        export_subdivision="IGNORE",
        convert_orientation=True,
        export_global_up_selection="Y",
        export_global_forward_selection="NEGATIVE_Z",
        usdz_downscale_size="1024",
    )
    if result != {"FINISHED"} or not destination.is_file():
        raise RuntimeError(f"USDZ export failed for {source}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path, help="Directory with character GLB source files")
    parser.add_argument("destination", type=Path, help="Directory for generated USDZ packages")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else sys.argv[1:])
    args.destination.mkdir(parents=True, exist_ok=True)
    for name in ("danya", "tolik", "roma"):
        export_character(args.source / f"{name}.glb", args.destination / f"{name}.usdz")


if __name__ == "__main__":
    main()
