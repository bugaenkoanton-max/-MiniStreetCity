"""Fit an open cabin to the licensed 2019 Mustang GT mesh in Blender 4.5."""
import argparse
import bmesh
import bpy
import sys
from collections import defaultdict
from mathutils import Matrix, Vector
from pathlib import Path


def mesh_bounds(obj):
    return tuple(Vector(f(v.co[i] for v in obj.data.vertices) for i in range(3)) for f in (min, max))


def world_corners(obj):
    return [obj.matrix_world @ Vector(v) for v in obj.bound_box]


def make_empty(name, parent=None, position=(0, 0, 0)):
    obj = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = parent
    obj.location = position
    return obj


def set_material(base_name, **inputs):
    material = bpy.data.materials[base_name]
    bsdf = next(n for n in material.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    for name, value in inputs.items():
        socket = bsdf.inputs[name]
        for link in list(socket.links):
            material.node_tree.links.remove(link)
        socket.default_value = value
    return material


def apply_modifier(obj, modifier):
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier=modifier.name)


def weld_painted_surface(obj):
    # glTF UV and split-normal seams duplicate vertices. Collapse modifiers
    # can open those disconnected edges on curved hood and fender panels.
    bpy.context.view_layer.objects.active = obj
    if obj.data.has_custom_normals:
        bpy.ops.mesh.customdata_custom_splitnormals_clear()
    mesh = bmesh.new()
    mesh.from_mesh(obj.data)
    bmesh.ops.remove_doubles(mesh, verts=list(mesh.verts), dist=0.00006)
    for face in mesh.faces:
        face.smooth = True
    for edge in mesh.edges:
        edge.smooth = len(edge.link_faces) == 2 and edge.calc_face_angle(1.0) < 0.62
    mesh.to_mesh(obj.data)
    mesh.free()
    obj.data.update()


def reduce(obj, ratio):
    if len(obj.data.polygons) < 500:
        return
    if obj.data.materials[0].name == "carroserie":
        weld_painted_surface(obj)
        ratio = max(0.34, ratio)
    modifier = obj.modifiers.new(name="Mobile mesh budget", type="DECIMATE")
    modifier.ratio = ratio
    modifier.use_collapse_triangulate = True
    apply_modifier(obj, modifier)


def slice_quarter_panels(obj):
    mesh = bmesh.new()
    mesh.from_mesh(obj.data)
    cut = bmesh.ops.bisect_plane(
        mesh, geom=list(mesh.verts) + list(mesh.edges) + list(mesh.faces),
        dist=0.0001, plane_co=(0, 0, 1.035), plane_no=(0, 0, 1),
        clear_outer=True, clear_inner=False,
    )
    rim = [e for e in cut["geom_cut"] if isinstance(e, bmesh.types.BMEdge) and e.is_boundary]
    bmesh.ops.holes_fill(mesh, edges=rim)
    mesh.to_mesh(obj.data)
    mesh.free()


def import_meshes(filepath):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(filepath))
    bpy.context.view_layer.update()
    objects = sorted(set(bpy.data.objects) - before, key=lambda obj: obj.name)
    return [obj for obj in objects if obj.type == "MESH"], [obj for obj in objects if obj.type != "MESH"]


def move_to(obj, parent, transform):
    transform = transform @ obj.matrix_world
    obj.data = obj.data.copy()
    obj.parent = parent
    obj.matrix_parent_inverse = Matrix.Identity(4)
    obj.matrix_basis = Matrix.Identity(4)
    obj.data.transform(transform)
    obj.data.update()


def split_door_parts(obj, doors):
    """Assign the modeled left and right skins and mirrors to their own hinges."""
    for side, hinge in doors.items():
        part = obj.copy()
        part.data = obj.data.copy()
        bpy.context.scene.collection.objects.link(part)
        mesh = bmesh.new()
        mesh.from_mesh(part.data)
        bmesh.ops.delete(mesh, geom=[v for v in mesh.verts if v.co.x * side < 0], context="VERTS")
        mesh.to_mesh(part.data)
        mesh.free()
        part.parent = hinge
        part.data.transform(Matrix.Translation(-hinge.location))
        part.data.update()
        reduce(part, 0.24)
    bpy.data.objects.remove(obj, do_unlink=True)


def usd_compatible_materials():
    set_material("carroserie", **{"Base Color": (0.503, 0.009, 0.024, 1), "Metallic": 0.36, "Roughness": 0.32})
    set_material("gray", **{"Base Color": (0.031, 0.033, 0.039, 1), "Roughness": 0.71})
    set_material("chrome", **{"Base Color": (0.61, 0.62, 0.65, 1), "Metallic": 0.83, "Roughness": 0.26})
    set_material("black_mat", **{"Base Color": (0.029, 0.031, 0.034, 1), "Metallic": 0.26, "Roughness": 0.5})
    set_material("red_light", **{"Base Color": (0.56, 0.006, 0.012, 1), "Roughness": 0.23,
                               "Emission Color": (0.31, 0.001, 0.002, 1), "Emission Strength": 0.18})
    set_material("white_light", **{"Base Color": (0.76, 0.82, 0.89, 1), "Roughness": 0.26,
                                 "Emission Color": (0.58, 0.65, 0.75, 1), "Emission Strength": 0.16})
    glass = set_material("glass", **{"Base Color": (0.27, 0.42, 0.49, 1), "Roughness": 0.21, "Alpha": 0.2})
    lens = set_material("phare_glass", **{"Base Color": (0.59, 0.63, 0.69, 1), "Roughness": 0.17, "Alpha": 0.27})
    for material in (glass, lens):
        material.surface_render_method = "BLENDED"
    set_material("mirror", **{"Base Color": (0.38, 0.45, 0.51, 1), "Roughness": 0.17, "Metallic": 0.82})
    set_material("disqu_frein", **{"Base Color": (0.3, 0.31, 0.33, 1), "Roughness": 0.42, "Metallic": 0.7})
    set_material("yellow", **{"Base Color": (0.68, 0.18, 0.02, 1), "Roughness": 0.38, "Metallic": 0.35})


def create_car(exterior):
    meshes, old_parents = import_meshes(exterior)
    usd_compatible_materials()
    car = make_empty("Mustang")
    body = make_empty("Body", car)
    wheels = make_empty("Wheels", car)
    doors = {
        -1: make_empty("door_left", car, (-0.86, 0.635, 0.56)),
        1: make_empty("door_right", car, (0.86, 0.635, 0.56)),
    }
    corners = [corner for obj in meshes for corner in world_corners(obj)]
    low = Vector(min(v[i] for v in corners) for i in range(3))
    high = Vector(max(v[i] for v in corners) for i in range(3))
    meters = 4.78 / (high.y - low.y)
    origin_y = (high.y + low.y) / 2
    standard = Matrix((
        (-0.95 * meters, 0, 0, 0),
        (0, meters, 0, -origin_y * meters),
        (0, 0, meters, -low.z * meters),
        (0, 0, 0, 1),
    ))
    # Reverse the original left-right convention so the Z-up intermediate has
    # +Y forward and shares left/right with the cabin and final Y-up USDZ.
    standard[1][1] *= -1
    standard[1][3] *= -1
    chassis = Matrix.Translation((0, 0, -0.115)) @ standard

    wheel_parts = {}
    for tire in meshes:
        if "_pneu_" not in tire.name:
            continue
        points = [standard @ tire.matrix_world @ vertex.co for vertex in tire.data.vertices]
        lower, upper = (Vector(f(v[i] for v in points) for i in range(3)) for f in (min, max))
        center = (lower + upper) / 2
        radius = (upper.z - lower.z) / 2
        ax = "front" if center.y > 0 else "rear"
        side = "left" if center.x < 0 else "right"
        pivot = center.copy()
        pivot.z = 0.349
        mount = make_empty(f"wheel_{ax}_{side}", wheels, pivot)
        shrink = Matrix.Diagonal((1, 0.349 / radius, 0.349 / radius, 1))
        wheel_transform = shrink @ Matrix.Translation(-center) @ standard
        wheel_parts[tire.parent] = (mount, wheel_transform)

    exclude = ("toit_", "fenetre ", "glass lateral", "parbrise arr", "join parbrise arr",
               "logo avant_", "logo gt_")
    for obj in meshes:
        if obj.name.startswith(exclude):
            bpy.data.objects.remove(obj, do_unlink=True)
            continue
        part = obj
        while part.parent is not None and part.parent not in wheel_parts:
            part = part.parent
        wheel = wheel_parts.get(part.parent)
        if wheel is None and obj.name.startswith("Cube.") and obj.parent is not None:
            candidates = [p for p, (mount, _) in wheel_parts.items() if p.parent == obj.parent.parent]
            if len(candidates) == 1:
                mount, transform = wheel_parts[candidates[0]]
                move_to(obj, body, Matrix.Translation(mount.location) @ transform)
            else:
                move_to(obj, body, chassis)
        elif wheel is not None:
            move_to(obj, *wheel)
        else:
            move_to(obj, body, chassis)

        if obj.name.startswith(("porti", "Plane_")):
            split_door_parts(obj, doors)
            continue
        if obj.name.startswith("aile arri"):
            slice_quarter_panels(obj)
        reduce(obj, 0.074 if obj.name.startswith("jante") else 0.18)

    for obj in old_parents:
        bpy.data.objects.remove(obj, do_unlink=True)
    assert len(wheel_parts) == 4
    return car, body, doors


def fit_interior(source, car, body, doors):
    parts, old_parents = import_meshes(source)
    anchors = {
        "Contoured seat cushion": "seat_driver",
        "Contoured seat cushion.001": "seat_front_passenger",
        "Contoured seat cushion.003": "seat_rear_passenger",
    }
    for part in parts:
        name = part.name
        if name == "Crowned roof pressing":
            # Shape the donor roof skin into a folded-top cover that sits behind the
            # rear seat backs and closes the gap left by the removed fastback glass.
            transform = Matrix((
                (0, 1.23, 0, 0), (-0.64, 0, 0, -1.364),
                (0, 0, 0.6, 0.205), (0, 0, 0, 1),
            ))
            move_to(part, body, transform)
            for vertex in part.data.vertices:
                rearward = min(1.0, max(0.0, (-vertex.co.y - 0.85) / 1.02))
                vertex.co.x *= 1 - 0.13 * rearward
                vertex.co.z -= 0.065 * rearward
            part.data.materials.clear()
            part.data.materials.append(bpy.data.materials["black_mat"])
            continue
        if not name.startswith(("Cabin carpet", "Center console", "Contoured seat ", "Instrument panel",
                                "Steering ", "Painted door glazing lower sill")):
            bpy.data.objects.remove(part, do_unlink=True)
            continue

        offset_height = 0.08 if name == "Instrument panel" else 0
        if name == "Cabin carpet":
            offset_height = -0.245
        if name.startswith("Painted door glazing lower sill"):
            offset_height = 0.055
        # The steering rim meets Danya's hands in the seated animation.
        offset_forward = 0.167 if name.startswith("Steering ") else 0
        if name.startswith("Contoured seat ") and name.endswith((".002", ".003")):
            offset_forward = 0.10
        transform = Matrix((
            (0, 0.99, 0, 0), (-0.65, 0, 0, -0.16 + offset_forward),
            (0, 0, 1, offset_height), (0, 0, 0, 1),
        ))
        move_to(part, body, transform)
        if name.startswith("Painted door glazing lower sill"):
            part.data.materials.clear()
            part.data.materials.append(bpy.data.materials["black_mat"])
            # Keep only the front door trim on the hinged skins; rear trim belongs
            # to the quarter panel.
            if "lower sill" in name:
                lo, hi = mesh_bounds(part)
                if lo.y > -0.75:
                    hinge = doors[-1 if (lo.x + hi.x) < 0 else 1]
                    part.parent = hinge
                    part.data.transform(Matrix.Translation(-hinge.location))
        if name in ("Contoured seat back.002", "Contoured seat back.003"):
            for vertex in part.data.vertices:
                vertex.co.z = 0.69 + (vertex.co.z - 0.69) * 0.64

        if name in anchors:
            low, high = mesh_bounds(part)
            center = (low + high) / 2
            center.z = high.z
            anchor = make_empty(anchors[name], car, center)
            part.parent = anchor
            part.data.transform(Matrix.Translation(-center))
            print(anchors[name], tuple(round(v, 3) for v in center))

    for obj in old_parents:
        bpy.data.objects.remove(obj, do_unlink=True)


def batch_materials():
    by_material = defaultdict(list)
    for obj in bpy.context.scene.objects:
        if obj.type != "MESH":
            continue
        by_material[(obj.parent.name, obj.data.materials[0].name)].append(obj)

    bpy.ops.object.select_all(action="DESELECT")
    for (parent, material), objects in by_material.items():
        first = objects[0]
        for obj in objects:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = first
        if len(objects) > 1:
            bpy.ops.object.join()
        first.name = f"{parent}_{material}"
        first.select_set(False)
    triangles = 0
    for obj in bpy.context.scene.objects:
        if obj.type == "MESH":
            obj.data.calc_loop_triangles()
            triangles += len(obj.data.loop_triangles)
    print(f"{triangles} triangles in {len(by_material)} material batches")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("exterior", type=Path)
    parser.add_argument("interior", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--blend", type=Path)
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:])
    bpy.ops.wm.read_factory_settings(use_empty=True)
    car, body, doors = create_car(args.exterior)
    fit_interior(args.interior, car, body, doors)
    batch_materials()
    if args.blend:
        bpy.ops.wm.save_as_mainfile(filepath=str(args.blend))
    bpy.ops.wm.usd_export(
        filepath=str(args.output), export_animation=False, export_lights=False, export_cameras=False,
        export_global_forward_selection="NEGATIVE_Z", export_global_up_selection="Y",
        convert_orientation=True, convert_scene_units="METERS", meters_per_unit=1,
        use_instancing=False, generate_preview_surface=True, export_textures=True, usdz_downscale_size="1024",
        triangulate_meshes=True, merge_parent_xform=False,
    )


if __name__ == "__main__":
    main()
