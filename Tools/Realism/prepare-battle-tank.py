"""Convert tevy Main Battle Tank v1 LOD1 to compact, articulated game art.

After unpacking the pinned GLB with the existing Tevy GLB unpacker and
transcoding its KTX2 images, run within Blender 4.5:
blender -b -t 2 -P prepare-battle-tank.py -- input.gltf output.usdc battle-tank-tracks.json
"""
import json
import math
import sys
from collections import defaultdict
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector

SCALE = 0.455
LINK_COUNT = 40
BASIS = Matrix(((-1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))


def mesh_islands(mesh, world):
    """Recover the source plates and pin islands across duplicated UV seams."""
    points = [world @ vertex.co for vertex in mesh.vertices]
    parents = list(range(len(points)))
    cells = {}

    def root(index):
        while parents[index] != index:
            parents[index] = parents[parents[index]]
            index = parents[index]
        return index

    for index, point in enumerate(points):
        key = tuple(round(coordinate, 4) for coordinate in point)
        parents[index] = cells.setdefault(key, index)
    for edge in mesh.edges:
        first, second = edge.vertices
        parents[root(first)] = root(second)

    islands = defaultdict(list)
    faces = defaultdict(set)
    for index, point in enumerate(points):
        islands[root(index)].append(point)
    for polygon in mesh.polygons:
        faces[root(polygon.vertices[0])].add(polygon.index)
    for key, vertices in islands.items():
        low = Vector(min(vertex[axis] for vertex in vertices) for axis in range(3))
        high = Vector(max(vertex[axis] for vertex in vertices) for axis in range(3))
        yield (low + high) / 2, high - low, faces[key]


def keep_faces(mesh, indices):
    editable = bmesh.new()
    editable.from_mesh(mesh)
    rejected = [face for face in editable.faces if face.index not in indices]
    bmesh.ops.delete(editable, geom=rejected, context='FACES')
    editable.to_mesh(mesh)
    editable.free()


def belongs_to(obj, ancestor):
    while obj is not None:
        if obj == ancestor:
            return True
        obj = obj.parent
    return False


def pivot(name, position, parent=None):
    result = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(result)
    result.parent = parent
    result.location = position
    return result


def join_parts(name, objects):
    bpy.ops.object.select_all(action='DESELECT')
    for obj in objects:
        obj.select_set(True)
    first = objects[0]
    bpy.context.view_layer.objects.active = first
    if len(objects) > 1:
        bpy.ops.object.join()
    first.name = name
    first.data.name = name
    return first


def export(source, output, rig):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(source))
    bpy.context.view_layer.update()
    objects = list(bpy.context.scene.objects)
    meshes = [obj for obj in objects if obj.type == 'MESH']
    body = bpy.data.objects['body']
    turret = bpy.data.objects['turret']
    barrel = bpy.data.objects['gun']
    groups = {'tank_hull': [], 'tank_turret_geometry': [], 'tank_barrel_geometry': []}
    for obj in meshes:
        group = 'tank_hull'
        if belongs_to(obj, barrel):
            group = 'tank_barrel_geometry'
        elif belongs_to(obj, turret):
            group = 'tank_turret_geometry'
        groups[group].append(obj)

    plates = []
    pins = []
    for center, size, faces in mesh_islands(body.data, body.matrix_world):
        if abs(abs(center.x) - 1.45) < .005 and abs(size.x - .5202) < .004:
            plates.append((center, faces))
        elif any(abs(abs(center.x) - offset) < .005 for offset in (1.175, 1.725)) and abs(size.x - .07) < .004:
            pins.append((center, faces))
    assert len(plates) == 182 and len(pins) == 364, (len(plates), len(pins))
    original_track_faces = set().union(*(faces for _, faces in plates + pins))
    centers = [center for center, _ in plates if center.x > 0]
    reference = sum(centers, Vector((0, 0, 0))) / len(centers)
    centers.sort(key=lambda c: math.atan2(c.z - reference.z, c.y - reference.y))
    loop_length = sum((second-first).length for first, second in zip(centers, centers[1:] + centers[:1])) * SCALE
    neutral_plate = [(center, faces) for center, faces in plates
                     if center.x > 0 and abs(center.z - .07) < .002 and -.05 < center.y < .125]
    hinge = [faces for center, faces in pins
             if center.x > 0 and abs(center.z - .07) < .002 and abs(center.y - .0378) < .004]
    assert len(neutral_plate) == 2 and len(hinge) == 2
    link_faces = set().union(*(faces for _, faces in neutral_plate), *hinge)
    center = sum((center for center, _ in neutral_plate), Vector((0, 0, 0))) / 2
    tread_mesh = body.data.copy()
    tread_mesh.name = "tank_tread"
    keep_faces(tread_mesh, link_faces)
    tread = bpy.data.objects.new('tank_tread', tread_mesh)
    bpy.context.scene.collection.objects.link(tread)
    track_vertices = [BASIS @ (body.matrix_world @ v.co - center) for v in tread_mesh.vertices]
    assert track_vertices
    ground = center.z + min(vertex.y for vertex in track_vertices)
    normal = Matrix.Scale(SCALE, 4) @ Matrix.Translation((0, -ground, 0)) @ BASIS
    local_tread = Matrix.Scale(SCALE, 4) @ BASIS @ Matrix.Translation(-center) @ body.matrix_world
    span = max(vertex.z for vertex in track_vertices) - min(vertex.z for vertex in track_vertices)
    target_width = .92 * loop_length / LINK_COUNT
    fit = Matrix.Diagonal((1, 1, target_width / (SCALE * span), 1))
    tread_mesh.transform(fit @ local_tread)
    keep_faces(body.data, {p.index for p in body.data.polygons} - original_track_faces)

    turret_center = normal @ turret.matrix_world.translation
    barrel_center = normal @ barrel.matrix_world.translation
    barrel_object = groups['tank_barrel_geometry'][0]
    barrel_points = [normal @ barrel_object.matrix_world @ vertex.co for vertex in barrel_object.data.vertices]
    nose = min(point.z for point in barrel_points)
    muzzle = Vector((0, 0, nose - barrel_center.z))
    absolute = {'tank_turret_geometry': turret_center, 'tank_barrel_geometry': barrel_center}
    for group, parts in groups.items():
        local = Matrix.Translation(-absolute.get(group, Vector((0, 0, 0))))
        for obj in parts:
            obj.data.transform(local @ normal @ obj.matrix_world)
            obj.parent = None
            obj.matrix_world = Matrix.Identity(4)
    for obj in objects:
        if obj.type != 'MESH':
            bpy.data.objects.remove(obj, do_unlink=True)
    turret_pivot = pivot('tank_turret', turret_center)
    barrel_pivot = pivot('tank_barrel', barrel_center - turret_center, turret_pivot)
    pivot('tank_muzzle', muzzle, barrel_pivot)
    baked = {name: join_parts(name, group) for name, group in groups.items()}
    baked['tank_turret_geometry'].parent = turret_pivot
    baked['tank_barrel_geometry'].parent = barrel_pivot

    track_x = round(1.45 * SCALE, 6)
    loop = [(round((normal @ point).y, 6), round((normal @ point).z, 6)) for point in centers]
    assert len(loop) == 91 and len(set(loop)) == 91
    rig.write_text(json.dumps({'centerX': track_x, 'loopYZ': loop,
                               'muzzle': list(muzzle), 'linkCount': LINK_COUNT}, indent=2) + '\n')
    bpy.context.view_layer.update()
    triangles = sum(len(obj.data.polygons) for obj in list(baked.values()) + [tread])
    assert triangles < 16000, triangles
    print(f'Triangles {triangles}; track loop {loop_length:.5f} m; tread length {target_width:.5f} m')
    print('Turret', tuple(turret_center), 'barrel local', tuple(barrel_center - turret_center), 'muzzle', tuple(muzzle))
    output.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.usd_export(filepath=str(output), root_prim_path='/BattleTank',
                          export_animation=False, export_cameras=False, export_lights=False,
                          export_mesh_colors=False, export_custom_properties=False,
                          convert_orientation=False, export_textures=True,
                          merge_parent_xform=False, triangulate_meshes=True)


if __name__ == '__main__':
    export(*(Path(arg).resolve() for arg in sys.argv[sys.argv.index('--') + 1:]))
