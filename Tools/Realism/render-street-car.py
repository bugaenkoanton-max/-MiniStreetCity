"""Render studio proof directly from a StreetMesh USDZ. Blender 4.3+, Pillow.
Usage: blender -b -P Tools/Realism/render-street-car.py -- input.usdz proof.jpg
The reader handles the restricted, triangulated Y-up schema emitted by street_mesh.
"""
import re
import sys
from pathlib import Path
from tempfile import TemporaryDirectory
from zipfile import ZipFile

import bpy
from mathutils import Vector
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from check_street_car import value

def coords(p):
    return (p[0],-p[2],p[1])

def look(obj, target):
    obj.rotation_euler=(Vector(target)-obj.location).to_track_quat('-Z','Y').to_euler()

def import_model(bundle,tmp):
    with ZipFile(bundle) as archive:
        scene=archive.read(archive.namelist()[0]).decode()
        mats={}
        for block in scene.split('def Material "')[1:]:
            name=block.split('"')[0]
            block=block.split('def Xform "')[0]
            mat=bpy.data.materials.new(name)
            mats[name]=mat
            mat.use_nodes=True
            surface=mat.node_tree.nodes.get('Principled BSDF')
            surface.inputs['Base Color'].default_value=(*value(block,'color3f inputs:diffuseColor'),1)
            for field,key in [('Metallic','metallic'),('Roughness','roughness'),('Alpha','opacity')]:
                surface.inputs[field].default_value=float(re.search(r'float inputs:'+key+r' = ([.\d]+)',block)[1])
            texture=re.search(r'asset inputs:file = @([^@]+)@',block)
            if texture:
                path=tmp/Path(texture[1]).name
                path.write_bytes(archive.read(texture[1]))
                tex=mat.node_tree.nodes.new('ShaderNodeTexImage')
                tex.image=bpy.data.images.load(str(path))
                mat.node_tree.links.new(tex.outputs['Color'],surface.inputs['Base Color'])
            if 'inputs:emissiveColor' in block:
                surface.inputs['Emission Color'].default_value=(*value(block,'color3f inputs:emissiveColor'),1)
                surface.inputs['Emission Strength'].default_value=1
    for part in scene.split('def Xform "')[2:]:
        header,*batches=part.split('def Mesh "')
        name=header.split('"')[0]
        if name in ('windshield_cracks','scuff_marks','scuff_marks_left','scuff_marks_right'):
            continue
        origin=value(header,'double3 xformOp:translate') if 'xformOp:translate' in header else (0,0,0)
        for batch in batches:
            mesh=bpy.data.meshes.new(name)
            idx=value(batch,'int[] faceVertexIndices')
            mesh.from_pydata([coords(pt) for pt in value(batch,'point3f[] points')],[],list(zip(*[iter(idx)]*3)))
            mesh.update()
            obj=bpy.data.objects.new(name,mesh)
            bpy.context.collection.objects.link(obj)
            obj.location=coords(origin)
            finish=re.search(r'rel material:binding = </\w+/Looks/(\w+)>',batch)[1]
            mesh.materials.append(mats[finish])
            for polygon in mesh.polygons:
                polygon.use_smooth=True
            mesh.normals_split_custom_set([coords(n) for n in value(batch,'normal3f[] normals')])
            if 'primvars:st =' in batch:
                uv=mesh.uv_layers.new(name='st')
                for loop,xy in zip(uv.data,value(batch,'texCoord2f[] primvars:st')):
                    loop.uv=xy

def render(bundle,output,tmp):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    import_model(bundle,tmp)
    scene=bpy.context.scene
    scene.render.engine='CYCLES'
    scene.cycles.samples=96
    scene.cycles.use_denoising=False
    scene.world=bpy.data.worlds.new('Studio')
    scene.world.use_nodes=True
    bg=scene.world.node_tree.nodes.get('Background')
    bg.inputs[0].default_value=(.49,.57,.70,1)
    bg.inputs[1].default_value=.45
    bpy.ops.mesh.primitive_plane_add(size=180,location=(0,0,-.004))
    floor=bpy.data.materials.new('Studio floor')
    floor.diffuse_color=(.22,.237,.255,1)
    bpy.context.object.data.materials.append(floor)
    for pos,light_power,size in [((-3,2.4,5.4),520,5),((3,4,2.6),240,3.8),((2.5,-3,4),630,4),((-3,-4,2.4),240,3)]:
        bpy.ops.object.light_add(type='AREA',location=pos)
        light=bpy.context.object
        look(light,(0,0,.70))
        light.data.energy=light_power
        light.data.shape='RECTANGLE'
        light.data.size=size
        light.data.size_y=size*.48
    bpy.ops.object.camera_add()
    camera=bpy.context.object
    scene.camera=camera
    jeep = bundle.stem == 'monster-jeep'
    camera.data.lens=44 if jeep else 54
    if jeep:
        scene.cycles.samples=160
    scene.render.resolution_percentage=100
    scene.render.resolution_x,scene.render.resolution_y=850,500
    sheet=Image.new('RGB',(1700,500))
    angles = [(5.1,6.7,3.2),(-5.1,-6.7,3.0)] if jeep else [(3.95,5.12,2.32),(-3.95,-5.12,2.40)]
    for i,pos in enumerate(angles):
        camera.location=pos
        look(camera,(0,0,1.18 if jeep else .68))
        path=tmp/f'view{i}.png'
        scene.render.filepath=str(path)
        bpy.ops.render.render(write_still=True)
        with Image.open(path) as frame:
            sheet.paste(frame,(850*i,0))
    sheet.save(output,quality=93,optimize=True)

if __name__=='__main__':
    bundle,output=map(Path,sys.argv[sys.argv.index('--')+1:])
    with TemporaryDirectory() as tmp:
        render(bundle,output,Path(tmp))
