"""Import and normalize the CC BY sculpt and build the boss's game rig.

Blender 4.5+:
    blender -b -P prepare-boss-reptile.py -- source.glb intermediate.usdc
Then package the same intermediate with package-boss-reptile.py.
"""
import argparse
from collections import Counter
import math
from pathlib import Path
import re
import sys

import bpy
from mathutils import Matrix, Vector

RENAME = {
    "_rootJoint": "boss_skeleton_root",
    "T-Rex_Pelvis_01": "boss_torso",
    "T-Rex_Head_021": "boss_head",
    "T-Rex_Jew_022": "boss_jaw",
    "T-Rex_LArm1_023": "boss_left_arm",
    "T-Rex_RArm1_015": "boss_right_arm",
    "T-Rex_LLeg1_035": "boss_left_leg",
    "T-Rex_RLeg1_029": "boss_right_leg",
    "T-Rex_LLeg2_036": "boss_left_knee",
    "T-Rex_RLeg2_030": "boss_right_knee",
    "T-Rex_LLegAnkle_037": "boss_left_foot",
    "T-Rex_RLegAnkle_031": "boss_right_foot",
    "T-Rex_Tail1_02": "boss_tail",
    **{f"T-Rex_Tail{n:01d}_{n+1:02d}": f"boss_tail_joint_{n-2}" for n in range(2, 9)},
}


def mark(name, location):
    anchor = bpy.data.objects.new(name, None)
    anchor.empty_display_size = 0.05
    anchor.location = location
    bpy.context.collection.objects.link(anchor)
    return anchor


def material(name, color, roughness, specular=0.26):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*color, 1)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*color, 1)
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Specular IOR Level"].default_value = specular
    return mat


def select(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def bind(obj, rig):
    obj.parent = rig
    mod = obj.modifiers.new("Boss skin", "ARMATURE")
    mod.object = rig
    mod.use_deform_preserve_volume = True


def anatomical_rig(source, transform):
    """Keep the source centres and weights; unify each joint's rest axes."""
    names = {
        bone.name: RENAME.get(bone.name, re.sub(r"[^A-Za-z0-9_]", "_", bone.name))
        for bone in source.data.bones
    }
    armature = bpy.data.armatures.new("ReptileSkeleton")
    rig = bpy.data.objects.new("boss_skin_rig", armature)
    bpy.context.collection.objects.link(rig)
    select(rig)
    bpy.ops.object.mode_set(mode="EDIT")
    for bone in source.data.bones:
        new = armature.edit_bones.new(names[bone.name])
        new.head = transform @ (source.matrix_world @ bone.head_local)
        new.tail = new.head + Vector((0, 0.24, 0))
        if bone.parent:
            new.parent = armature.edit_bones[names[bone.parent.name]]
    bpy.ops.object.mode_set(mode="OBJECT")
    return rig, names


def set_skin_shaders(skin, eye):
    skin.name = "Scaled_reptile_hide"
    eye.name = "Amber_reptile_eyes"
    for target, roughness, specular in ((skin, 0.78, 0.25), (eye, 0.23, 0.37)):
        shader = target.node_tree.nodes.get("Principled BSDF")
        shader.inputs["Metallic"].default_value = 0
        shader.inputs["IOR"].default_value = 1.46
        shader.inputs["Roughness"].default_value = roughness
        shader.inputs["Specular IOR Level"].default_value = specular
        # Spec/gloss import adds layered specular tint. Preview Surface and
        # RealityKit share the simpler dielectric metallic/roughness model.
        for input_name in ("Specular Tint", "Roughness"):
            socket = shader.inputs[input_name]
            for link in tuple(socket.links):
                target.node_tree.links.remove(link)


def expand_accessories(mesh):
    """Give enamel and talons their own wear response."""
    base = mesh.data.materials
    base.clear()
    base.append(material("Weathered_enamel", (0.60, 0.52, 0.35), 0.44))
    base.append(material("Obsidian_keratin", (0.047, 0.035, 0.023), 0.53))
    base.append(material("Dark_mouth_tissue", (0.16, 0.050, 0.042), 0.52))
    for face in mesh.data.polygons:
        centre = face.center
        face.material_index = (
            1 if centre.y < 5.5 else
            2 if abs(centre.x) < 0.21 and centre.z < -8.2 else 0
        )


def dorsal_ridges(body, rig):
    # A ridged double row of compact osteoderms over the real skinned surface.
    # The source has a long unarmored back; these glint during existing attacks.
    slate = material("Dorsal_osteoderm", (0.087, 0.090, 0.066), 0.75)
    for index, z in enumerate((-6.1, -4.9, -3.6, -2.2, -0.7, 0.8, 2.35, 4.00)):
        vertices, faces, weights = [], [], []
        for side in (0, -1, 1):
            taper = 0.65 + 0.35 * math.sin(math.pi * (index + 1) / 9)
            x = side * 0.43 * taper
            scute_z = z + (0.19 if side else 0)
            hit, point, _, face_index = body.ray_cast(Vector((x, 24, scute_z)), Vector((0, -1, 0)))
            if not hit:
                continue
            host = Counter()
            for source_index in body.data.polygons[face_index].vertices:
                for group in body.data.vertices[source_index].groups:
                    group_name = body.vertex_groups[group.group].name
                    host[group_name] += group.weight
            bone = host.most_common(1)[0][0]
            offset = len(vertices)
            span = (0.47 if side == 0 else 0.32) * taper
            width = (0.33 if side == 0 else 0.25) * taper
            height = (0.66 if side == 0 else 0.35) * taper
            # Ring profiles make a rounded rocky ridge with an asymmetric crown.
            samples = 14
            rings = ((0.98, -0.105), (1, 0.035), (0.70, 0.37), (0.33, 0.73), (0.09, 0.98))
            for ring, (scale, rise) in enumerate(rings):
                for sample in range(samples):
                    theta = math.tau * sample / samples
                    ripple = 1 + 0.09 * math.sin(3 * theta + index) + 0.034 * math.cos(7 * theta - side)
                    vertices.append((
                        x + math.cos(theta) * width * scale * ripple + side * 0.07 * rise,
                        point.y + (rise * height if rise >= 0 else rise),
                        scute_z + math.sin(theta) * span * scale * ripple + 0.29 * rise
                    ))
            for ring in range(len(rings) - 1):
                for sample in range(samples):
                    nxt = (sample + 1) % samples
                    a, b = offset + ring * samples + sample, offset + ring * samples + nxt
                    faces.append((a, a + samples, b + samples, b))
            faces.append(tuple(offset + sample for sample in range(samples)))
            last = offset + (len(rings) - 1) * samples
            faces.append(tuple(last + sample for sample in range(samples - 1, -1, -1)))
            weights.append((bone, list(range(offset, len(vertices)))))
        if not vertices:
            raise ValueError(f"No back surface for dorsal cluster {index}")
        data = bpy.data.meshes.new(f"boss_dorsal_{index}_mesh")
        data.from_pydata(vertices, (), faces)
        data.materials.append(slate)
        data.update()
        for face in data.polygons:
            face.use_smooth = True
        dorsal = bpy.data.objects.new(f"boss_dorsal_{index}", data)
        bpy.context.collection.objects.link(dorsal)
        for bone, indices in weights:
            group = dorsal.vertex_groups.get(bone) or dorsal.vertex_groups.new(name=bone)
            group.add(indices, 1, "REPLACE")
        bind(dorsal, rig)


def make_model(source_path, output_path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(source_path))
    bpy.context.view_layer.update()
    original = next(obj for obj in bpy.context.scene.objects if obj.type == "ARMATURE")
    originals = set(bpy.context.scene.objects)
    source_meshes = sorted(
        (obj for obj in original.children if obj.type == "MESH"),
        key=lambda obj: len(obj.data.polygons),
        reverse=True,
    )
    assert len(source_meshes) == 3
    coordinates = [(obj, obj.matrix_world.copy()) for obj in source_meshes]
    ground = min((matrix @ vertex.co).z for obj, matrix in coordinates for vertex in obj.data.vertices)
    # Source axes X right, +Y forwards, +Z up. Game axes X right,
    # +Y up, -Z forwards. Vertically enlarge the stance while shortening
    # the reach relative to a uniform upscale to fit the city's boss arenas.
    transform = Matrix((
        (2.77, 0, 0, 0),
        (0, 0, 3.13, -ground * 3.13),
        (0, -2.08, 0, 0),
        (0, 0, 0, 1),
    ))
    rig, names = anatomical_rig(original, transform)
    skin, enamel, eye = source_meshes
    set_skin_shaders(skin.data.materials[0], eye.data.materials[0])
    for obj, matrix in coordinates:
        obj.modifiers.clear()
        obj.parent = None
        obj.matrix_world = Matrix.Identity(4)
        obj.data.transform(transform @ matrix)
        for group in obj.vertex_groups:
            group.name = names[group.name]
        for face in obj.data.polygons:
            face.use_smooth = True
        obj.data.update()
        bind(obj, rig)
    skin.name, enamel.name, eye.name = "boss_hide", "boss_teeth_and_claws", "boss_eyes"
    expand_accessories(enamel)
    for obj in originals.difference(source_meshes):
        bpy.data.objects.remove(obj, do_unlink=True)
    bpy.context.view_layer.update()
    dorsal_ridges(skin, rig)

    vertices = [vertex.co for obj in (skin, enamel) for vertex in obj.data.vertices]
    highest = max(v.y for v in vertices)
    # Reference points are in neutral root space, not additional renderable faces.
    muzzle = transform @ Vector((0, 4.67, 3.88))
    mark("boss_breath_origin", muzzle)
    for side, name in ((-1, "left"), (1, "right")):
        foot = [v for v in vertices if side * v.x > 0.8 and v.y < 0.36 and -4.5 < v.z < 3.5]
        min_y = min(v.y for v in foot)
        sole = [v for v in foot if v.y < min_y + 0.11]
        contact = sum(sole, Vector()) / len(sole)
        contact.y = min_y
        mark(f"boss_{name}_sole", contact)
        print(f"{name} sole: {tuple(contact)}")
    print(f"Neutral height: {highest:.3f} m; muzzle: {tuple(muzzle)}")

    # Engine coordinates are baked into mesh data and bind poses. Blender
    # exports those numerics unchanged; the packager labels the stage Y-up.
    result = bpy.ops.wm.usd_export(
        filepath=str(output_path), root_prim_path="/Boss",
        export_animation=False, export_armatures=True, export_custom_properties=False,
        export_cameras=False, export_lights=False, export_mesh_colors=False,
        convert_orientation=False, export_textures=True, triangulate_meshes=True,
        merge_parent_xform=False,
    )
    if result != {"FINISHED"} or not output_path.is_file():
        raise RuntimeError("Reptile USD export failed")


if __name__ == "__main__":
    cmd = argparse.ArgumentParser(description=__doc__)
    cmd.add_argument("source", type=Path)
    cmd.add_argument("output", type=Path)
    args = cmd.parse_args(sys.argv[sys.argv.index("--") + 1:])
    make_model(args.source, args.output)
