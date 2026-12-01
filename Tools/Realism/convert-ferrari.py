"""Convert the CC BY 4.0 three.js Ferrari 458 GLB to a phone-sized USDZ."""

import argparse
import sys
from collections import defaultdict
from pathlib import Path

import bpy
from mathutils import Matrix, Vector


def convert(source: Path, destination: Path) -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(source))
    objects = list(bpy.context.scene.objects)
    meshes = [obj for obj in objects if obj.type == "MESH"]
    corners = [obj.matrix_world @ Vector(corner) for obj in meshes for corner in obj.bound_box]
    lower = Vector(min(corner[axis] for corner in corners) for axis in range(3))
    upper = Vector(max(corner[axis] for corner in corners) for axis in range(3))
    origin = (lower + upper) * 0.5
    origin.z = lower.z
    # The GLB already points along Blender's +Y after import, which exports as game -Z.
    transform = Matrix.Translation(-origin)
    bounds = upper - lower
    if not (4.4 < bounds.y < 4.7 and 1.1 < bounds.z < 1.4):
        raise ValueError(f"Unexpected Ferrari dimensions: {bounds}")

    batches = defaultdict(list)
    source_triangles = 0
    for obj in meshes:
        source_triangles += len(obj.data.polygons)
        if len(obj.data.materials) != 1:
            raise ValueError(f"Expected one source material per mesh: {obj.name}")
        world = obj.matrix_world.copy()
        obj.parent = None
        obj.matrix_world = Matrix.Identity(4)
        obj.data = obj.data.copy()
        obj.data.transform(transform @ world)
        if len(obj.data.polygons) > 640:
            modifier = obj.modifiers.new(name="Vehicle mesh reduction", type="DECIMATE")
            modifier.ratio = 0.23
            modifier.use_collapse_triangulate = True
            bpy.context.view_layer.objects.active = obj
            bpy.ops.object.modifier_apply(modifier=modifier.name)
        batches[obj.data.materials[0].name].append(obj)

    for obj in objects:
        if obj.type != "MESH":
            bpy.data.objects.remove(obj, do_unlink=True)

    for name, batch in batches.items():
        bpy.ops.object.select_all(action="DESELECT")
        for obj in batch:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = batch[0]
        if len(batch) > 1:
            bpy.ops.object.join()
        batch[0].name = name

    exported = [obj for obj in bpy.context.scene.objects if obj.type == "MESH"]
    points = [point.co for obj in exported for point in obj.data.vertices]
    lower = Vector(min(point[axis] for point in points) for axis in range(3))
    upper = Vector(max(point[axis] for point in points) for axis in range(3))
    origin = (lower + upper) * 0.5
    origin.z = lower.z
    for obj in exported:
        obj.data.transform(Matrix.Translation(-origin))
    triangle_count = sum(len(obj.data.polygons) for obj in exported)
    print(f"Ferrari: {source_triangles} to {triangle_count} triangles, {len(exported)} material meshes")
    result = bpy.ops.wm.usd_export(
        filepath=str(destination),
        root_prim_path="/Ferrari_458",
        export_animation=False,
        export_lights=False,
        export_cameras=False,
        convert_orientation=True,
        export_global_up_selection="Y",
        export_global_forward_selection="NEGATIVE_Z",
        convert_scene_units="METERS",
        meters_per_unit=1,
        use_instancing=False,
        generate_preview_surface=True,
        triangulate_meshes=True,
    )
    if result != {"FINISHED"} or not destination.is_file():
        raise RuntimeError(f"USDZ export failed for {source}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("destination", type=Path)
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1 :])
    convert(args.source.resolve(), args.destination.resolve())
