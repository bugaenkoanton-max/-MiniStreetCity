"""Render the actual original and fitted Danya USDZs with a fixed camera.
No procedural substitute if import fails. Use CPU Cycles in a headless Codespace.
"""
import bpy
from mathutils import Vector
from pathlib import Path
import sys

source, candidate, dest = map(Path, sys.argv[-3:])
dest.mkdir(parents=True, exist_ok=True)

def load(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    result = bpy.ops.wm.usd_import(filepath=str(path.resolve()))
    if 'FINISHED' not in result:
        raise RuntimeError('USD import failed')
    meshes = [o for o in bpy.context.scene.objects if o.type=='MESH']
    glasses = []
    for obj in meshes:
        slots = {i for i,m in enumerate(obj.data.materials)
                 if m and ('eyeglass_frame' in m.name.lower() or 'optical_lens' in m.name.lower())}
        ids = {i for p in obj.data.polygons if p.material_index in slots for i in p.vertices}
        if ids:
            glasses.append((obj, [obj.matrix_world @ obj.data.vertices[i].co for i in ids]))
    if not glasses:
        raise RuntimeError('Imported eyewear material not found; refusing arbitrary camera')
    obj, points = max(glasses, key=lambda pair: len(pair[1]))
    lo = Vector(tuple(min(p[i] for p in points) for i in range(3)))
    hi = Vector(tuple(max(p[i] for p in points) for i in range(3)))
    center = (lo+hi)/2
    front = (obj.matrix_world.to_3x3() @ Vector((0,-1,0))).normalized()
    up = (obj.matrix_world.to_3x3() @ Vector((0,0,1))).normalized()
    right = front.cross(up).normalized()
    if abs(front.dot(up)) > .01:
        raise RuntimeError('Unexpected eyewear transform')
    width = max((p-center).dot(right) for p in points)-min((p-center).dot(right) for p in points)
    if width <= 0:
        raise RuntimeError('Empty eyewear bounds')
    return center, front, up, right, width

def aim(obj, point):
    obj.rotation_euler = (point-obj.location).to_track_quat('-Z','Y').to_euler()

def light(name, point, target, power, size):
    data=bpy.data.lights.new(name,'AREA')
    obj=bpy.data.objects.new(name,data)
    bpy.context.collection.objects.link(obj)
    obj.location=point
    aim(obj,target)
    data.energy=power
    data.shape='DISK'
    data.size=size

def render(tag, frame):
    center, front, up, right, width = frame
    target=center+up*width*.30
    scene=bpy.context.scene
    scene.render.engine='CYCLES'
    scene.cycles.device='CPU'
    scene.cycles.samples=24
    scene.cycles.use_denoising=True
    scene.render.resolution_x=640
    scene.render.resolution_y=640
    scene.render.resolution_percentage=100
    scene.render.image_settings.file_format='PNG'
    scene.world=bpy.data.worlds.new('Studio')
    scene.world.use_nodes=True
    scene.world.node_tree.nodes.get('Background').inputs[0].default_value=(.2,.2,.2,1)
    scene.world.node_tree.nodes.get('Background').inputs[1].default_value=.45
    scale=width/.13
    light('Key',target+front*.55*scale+up*.65*scale-right*.45*scale,target,30*scale**2,.5*scale)
    light('Fill',target+front*.5*scale+right*.5*scale,target,15*scale**2,.6*scale)
    light('Rim',target-front*.4*scale+up*.5*scale,target,20*scale**2,.4*scale)
    data=bpy.data.cameras.new('Portrait')
    camera=bpy.data.objects.new('Portrait',data)
    bpy.context.collection.objects.link(camera)
    scene.camera=camera
    data.type='ORTHO'
    data.ortho_scale=width*2.5
    data.clip_start=.001
    data.clip_end=100
    for view,direction in [('front',front),('three-quarter',(front*.78+right*.62).normalized())]:
        camera.location=target+direction*width*5
        aim(camera,target)
        scene.render.filepath=str((dest/f'{tag}-{view}.png').resolve())
        bpy.ops.render.render(write_still=True)

frame=load(source)
render('before',frame)
load(candidate)
render('after',frame)
print('Actual USDZ comparison rendered')
