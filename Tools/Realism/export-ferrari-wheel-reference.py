"""Extract per-object provenance after the original Ferrari decimation.

Run with official Blender 4.3.2 (not a stripped distribution build).
This reference is not an asset export; it never replaces the original geometry.
"""

import argparse
import hashlib
import sys
from collections import defaultdict
from pathlib import Path

import bpy
from mathutils import Matrix, Vector


def convert(source: Path, destination: Path) -> None:
    if hashlib.sha256(source.read_bytes()).hexdigest() != "cafe3f48da6797aa9bde75ca768bc5b57db366575fd233e90df186ae988a876e":
        raise ValueError("Unexpected Ferrari source GLB hash")
    if bpy.app.version[:3] != (4, 3, 2):
        raise ValueError("Use Blender 4.3.2 for the verified reference")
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
    references = []
    source_triangles = 0
    for obj in meshes:
        source_triangles += len(obj.data.polygons)
        if len(obj.data.materials) != 1:
            raise ValueError(f"Expected one source material per mesh: {obj.name}")
        owner = obj.name
        ancestor = obj.parent
        while ancestor is not None and ancestor.name not in {'wheel_rr','wheel_rl','wheel_fl','wheel_fr'}:
            ancestor = ancestor.parent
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
        references.append((obj, owner, ancestor.name if ancestor else None, (transform @ ancestor.matrix_world.translation) if ancestor else None))
        batches[obj.data.materials[0].name].append(obj)

    import json
    verts = [v.co for obj, _, _, _ in references for v in obj.data.vertices]
    lower = Vector(min(v[i] for v in verts) for i in range(3))
    upper = Vector(max(v[i] for v in verts) for i in range(3))
    center = (lower+upper)*.5
    center.z = lower.z
    output = []
    for obj, name, wheel, pivot in references:
        obj.data.calc_loop_triangles()
        points = []
        for v in obj.data.vertices:
            p = v.co-center
            points.append([p.x,p.z,-p.y])
        piv = pivot-center if pivot is not None else None
        output.append(dict(pivot=[piv.x,piv.z,-piv.y] if piv is not None else None,name=name,wheel=wheel,material=obj.data.materials[0].name,points=points,triangles=[list(t.vertices) for t in obj.data.loop_triangles]))
    destination.write_text(json.dumps(output,separators=(',',':')))
    print("DUMP TRIANGLES",sum(len(x['triangles']) for x in output), "objects",len(output))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("destination", type=Path)
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1 :])
    convert(args.source.resolve(), args.destination.resolve())
