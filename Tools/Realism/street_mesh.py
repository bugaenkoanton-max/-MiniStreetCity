"""Author and package original Y-up, wheel-rigged street assets in Blender."""
from collections import defaultdict
from io import BytesIO
from math import cos, sin, pi
from random import Random
import struct
from zipfile import ZipFile, ZipInfo

import bmesh
import bpy
from mathutils import Vector
from PIL import Image, ImageDraw

# sRGB base, metalness, roughness, opacity, optional texture.
DEFAULT_FINISHES = {
    'enamel': ('506b5c', .62, .27, 1, 'enamel'),
    'seal': ('202428', .05, .52, 1, None),
    'cladding': ('353b3c', .22, .39, 1, None),
    'satin': ('b6bdbe', .85, .26, 1, None),
    'graphite': ('535a5e', .75, .29, 1, None),
    'interior': ('594b40', .02, .76, 1, None),
    'stitch': ('93816c', .03, .76, 1, None),
    'glazing': ('647f82', .12, .12, .23, None),
    'reflector': ('d9e4e6', .66, .15, 1, None),
    'daylight': ('e7f1f0', .12, .20, 1, None),
    'ruby': ('c23432', .23, .22, 1, None),
    'amber': ('e39b44', .2, .24, 1, None),
    'tread': ('343538', 0, .85, 1, 'tread'),
    'sidewall': ('26292a', .015, .64, 1, None),
    'plate': ('d6dcd7', .17, .43, 1, 'plate'),
}

def textures(paint_rgb, plate_digit):
    rng = Random(71)
    paint = Image.new('RGB', (256, 256))
    colors = []
    for _ in range(256 * 256):
        n = int(rng.gauss(0, 2.6)) + (9 if rng.random() < .045 else 0)
        colors.append(tuple(channel+n for channel in paint_rgb))
    paint.putdata(colors)
    tread = Image.new('RGB', (256, 256))
    pixels = []
    for v in range(256):
        for u in range(256):
            groove = (u + abs(v - 128) * .53) % 32 < 5 or min(abs(v-q) for q in (54, 128, 202)) < 5
            sipe = (u - v * .33) % 16 < 1.8
            shade = (28 if groove else 44 if sipe else 56) + rng.randrange(-3, 4)
            pixels.append((shade, shade+1, shade+2))
    tread.putdata(pixels)
    plate = Image.new('RGB', (256, 64), '#e5e8dc')
    d = ImageDraw.Draw(plate)
    d.rounded_rectangle((1,1,254,62), radius=7, outline='#444c50', width=3)
    d.rectangle((5,6,24,57), fill='#284b6d')
    # Hand-drawn bitmap lettering; no font dependency.
    glyphs = ['10001 11011 10101 10101 10001 10001 10001',
              '01111 10000 10000 01110 00001 00001 11110',
              '01111 10000 10000 10000 10000 10000 01111',
              '01110 10001 10011 10101 11001 10001 01110',
              '11111 00001 00010 00100 01000 01000 01000',
              '00100 01100 00100 00100 00100 00100 01110']
    if plate_digit == 2:
        glyphs[-1] = '01110 10001 00001 00010 00100 01000 11111'
    elif plate_digit == 3:
        glyphs[-1] = '11110 00001 00001 01110 00001 00001 11110'
    for i, glyph in enumerate(glyphs):
        for row, bits in enumerate(glyph.split()):
            for col, bit in enumerate(bits):
                if bit == '1':
                    x, y = 37 + 33*i + (8 if i >= 3 else 0) + 5*col, 11 + 6*row
                    d.rectangle((x,y,x+4,y+5),fill='#263036')
    result = {}
    for key, img in [('enamel',paint), ('tread',tread), ('plate',plate)]:
        stream = BytesIO()
        img.save(stream, format='PNG')
        result[key] = stream.getvalue()
    return result

def number(value):
    return format(float(value), '.6f').rstrip('0').rstrip('.') or '0'

def tup(vector):
    return '(' + ', '.join(number(v) for v in vector) + ')'

def vec_array(values):
    return '[' + ', '.join(tup(v) for v in values) + ']'

def linear_color(rgb):
    def linear(channel):
        x = int(channel,16) / 255
        return x/12.92 if x <= .04045 else ((x+.055)/1.055)**2.4
    return tuple(linear(rgb[i:i+2]) for i in (0,2,4))

def write_aligned(archive,name,data):
    # USDZ members are stored, start on a 64-byte boundary, and use relative paths.
    entry = ZipInfo(name)
    size = (-(archive.fp.tell()+30+len(name.encode('ascii')))) % 64
    if size:
        if size < 4:
            size += 64
        entry.extra = struct.pack('<HH',0x1986,size-4)+bytes(size-4)
    archive.writestr(entry,data)

class StreetMesh:
    def __init__(self, root, origins, finishes=None):
        self.root = root
        self.origins = origins
        self.finishes = dict(DEFAULT_FINISHES if finishes is None else finishes)
        self.parts = defaultdict(lambda: defaultdict(lambda: [[], [], [], []]))
        self.group = 'trim'

    def component(self, points, faces, material, bevel=0, smooth=False, uv=None):
        mesh = bpy.data.meshes.new('piece')
        mesh.from_pydata(points, [], faces)
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        if bevel:
            bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=2,
                            affect='EDGES', clamp_overlap=True)
        for face in bm.faces:
            face.smooth = smooth or bool(bevel)
        for edge in bm.edges:
            edge.smooth = edge.is_manifold and edge.calc_face_angle(0) < .77
        bm.to_mesh(mesh)
        bm.free()
        mesh.update()
        mesh.calc_loop_triangles()
        batch = self.group
        if self.group in ('trim','carroserie'):
            batch = 'carroserie' if material == 'enamel' else 'trim'
        pos, indices, normals, uvs = self.parts[batch][material]
        offset = len(pos)
        origin = self.origins.get(batch, (0,0,0))
        for vert in mesh.vertices:
            pos.append(tuple(round(vert.co[i]-origin[i], 6) for i in range(3)))
        for tri in mesh.loop_triangles:
            # Cull bevel end triangles that collapse at the serialized precision.
            a, b, c = (Vector(pos[offset+i]) for i in tri.vertices)
            if (b-a).cross(c-a).length < 1e-9:
                continue
            for loop_id in tri.loops:
                vi = mesh.loops[loop_id].vertex_index
                xyz = mesh.vertices[vi].co
                n = mesh.corner_normals[loop_id].vector
                indices.append(vi + offset)
                normals.append(tuple(n))
                if self.finishes[material][-1]:
                    if uv:
                        uvs.append(uv(xyz, tri))
                    elif abs(n.x) > .6:
                        uvs.append((xyz.z * 1.3, xyz.y * 1.3))
                    elif abs(n.y) > .6:
                        uvs.append((xyz.x * 1.3, xyz.z * 1.3))
                    else:
                        uvs.append((xyz.x * 1.3, xyz.y * 1.3))
        bpy.data.meshes.remove(mesh)

    def extrude(self, loop, delta, mat, bevel=0, uv=None):
        loop = [Vector(p) for p in loop]
        n = len(loop)
        faces = [list(reversed(range(n))), list(range(n, 2*n))]
        faces += [(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
        self.component(loop+[p+Vector(delta) for p in loop],faces,mat,bevel,uv=uv)

    def box(self, c, size, mat, bevel=0):
        x,y,z = c
        a,b,d = (s/2 for s in size)
        self.extrude([(x-a,y-b,z-d),(x+a,y-b,z-d),(x+a,y-b,z+d),(x-a,y-b,z+d)], (0,2*b,0),mat,bevel)

    def tube(self, path, radius, mat, sides=8, closed=False):
        path = list(map(Vector, path))
        verts = []
        for i,p in enumerate(path):
            a = path[(i-1)%len(path)] if closed or i else p
            b = path[(i+1)%len(path)] if closed or i+1<len(path) else p
            axis = (b-a).normalized()
            # Use a common reference perpendicular to the path's nominal plane.
            ref = Vector((1,0,0)) if abs(axis.x)<.86 else Vector((0,1,0))
            u = axis.cross(ref).normalized()
            v = axis.cross(u)
            verts += [p+radius*(u*cos(2*pi*j/sides)+v*sin(2*pi*j/sides)) for j in range(sides)]
        faces = []
        for i in range(len(path) if closed else len(path)-1):
            for j in range(sides):
                k = (j+1)%sides
                a, b = i*sides, ((i+1)%len(path))*sides
                faces.append((a+j,a+k,b+k,b+j))
        if not closed:
            faces += [tuple(reversed(range(sides))), tuple(range(len(verts)-sides,len(verts)))]
        self.component(verts,faces,mat,smooth=True)

    def turned(self, center, axis, profile, mat, steps=40, tread=False):
        # Rotational profile of an open/closed annulus. Axial depth then radius.
        c, axis = Vector(center), Vector(axis).normalized()
        up = Vector((0,1,0)) if abs(axis.y)<.85 else Vector((0,0,1))
        across = axis.cross(up).normalized()
        points = [c+axis*d+r*(up*cos(2*pi*i/steps)+across*sin(2*pi*i/steps))
                  for d,r in profile for i in range(steps)]
        faces = []
        for k in range(len(profile)-1):
            for j in range(steps):
                n = (j+1)%steps
                faces.append((k*steps+j,k*steps+n,(k+1)*steps+n,(k+1)*steps+j))
        if tread:
            # Compute unwrapped angle per triangle to keep the tread continuous across its seam.
            from math import atan2
            def uv(p,tri):
                delta = p-c
                angle = atan2(delta.dot(across),delta.dot(up))/(2*pi) % 1
                ids = [i % steps for i in tri.vertices]
                if max(ids)-min(ids)>steps//2 and angle < .1:
                    angle += 1
                return (angle*8, .5+delta.dot(axis)/.19)
        else:
            uv = None
        self.component(points,faces,mat,smooth=True,uv=uv)

    def disk(self, c, axis, r, depth, mat, steps=32):
        a = Vector(axis)
        v = Vector((0,1,0)) if abs(a.y)<.85 else Vector((0,0,1))
        w = a.cross(v).normalized()
        ring = [Vector(c) - a*depth/2 + r*(v*cos(2*pi*i/steps)+w*sin(2*pi*i/steps)) for i in range(steps)]
        self.extrude(ring, a*depth, mat)

    def layer(self):
        lines = ['#usda 1.0', '(', f'    defaultPrim = "{self.root}"', '    metersPerUnit = 1',
                 '    upAxis = "Y"', ')', f'def Xform "{self.root}"', '{', 'def Scope "Looks"', '{']
        for name,(rgb,metal,roughness,opacity,image) in self.finishes.items():
            path = f'/{self.root}/Looks/{name}'
            lines += [f'def Material "{name}"', '{',
                      f'token outputs:surface.connect = <{path}/PBR.outputs:surface>',
                      'def Shader "PBR"', '{', 'uniform token info:id = "UsdPreviewSurface"',
                      f'color3f inputs:diffuseColor = {tup(linear_color(rgb))}',
                      f'float inputs:metallic = {number(metal)}',
                      f'float inputs:roughness = {number(roughness)}',
                      f'float inputs:opacity = {number(opacity)}']
            if image:
                lines += [f'color3f inputs:diffuseColor.connect = <{path}/Texture.outputs:rgb>']
            if name=='daylight':
                lines += ['color3f inputs:emissiveColor = (0.18, 0.20, 0.20)']
            lines += ['token outputs:surface','}']
            if image:
                lines += ['def Shader "UV"', '{','uniform token info:id = "UsdPrimvarReader_float2"',
                          'token inputs:varname = "st"', 'float2 outputs:result','}',
                          'def Shader "Texture"', '{','uniform token info:id = "UsdUVTexture"',
                          f'asset inputs:file = @textures/{image}.png@',
                          'token inputs:sourceColorSpace = "sRGB"', 'token inputs:wrapS = "repeat"',
                          'token inputs:wrapT = "repeat"',f'float2 inputs:st.connect = <{path}/UV.outputs:result>',
                          'float3 outputs:rgb','}']
            lines += ['}']
        lines += ['}']
        for part, meshes in self.parts.items():
            lines += [f'def Xform "{part}"','{']
            if part in self.origins:
                lines += [f'double3 xformOp:translate = {tup(self.origins[part])}',
                          'uniform token[] xformOpOrder = ["xformOp:translate"]']
            for mat,(points,ids,normals,uvs) in meshes.items():
                bounds = [tuple(f(p[i] for p in points) for i in range(3)) for f in (min,max)]
                lines += [f'def Mesh "{mat}_mesh" (prepend apiSchemas = ["MaterialBindingAPI"])','{',
                          'uniform token subdivisionScheme = "none"', 'bool doubleSided = true',
                          f'rel material:binding = </{self.root}/Looks/{mat}>',
                          'int[] faceVertexCounts = ['+', '.join(['3']*(len(ids)//3))+']',
                          'int[] faceVertexIndices = ['+', '.join(map(str,ids))+']',
                          'point3f[] points = '+vec_array(points), 'float3[] extent = '+vec_array(bounds),
                          'normal3f[] normals = '+vec_array(normals)+' (interpolation = "faceVarying")']
                if uvs:
                    lines += ['texCoord2f[] primvars:st = '+vec_array(uvs)+' (interpolation = "faceVarying")']
                lines += ['}']
            lines += ['}']
        return ('\n'.join([*lines,'}'])+'\n').encode()

    def save(self, destination, paint_rgb, plate_digit):
        with ZipFile(destination, 'w') as bundle:
            write_aligned(bundle, destination.stem + '.usda', self.layer())
            for name, data in textures(paint_rgb, plate_digit).items():
                write_aligned(bundle, 'textures/' + name + '.png', data)
        triangles = sum(len(mesh[1]) // 3 for part in self.parts.values() for mesh in part.values())
        print(destination, 'bytes', destination.stat().st_size, 'triangles', triangles)
