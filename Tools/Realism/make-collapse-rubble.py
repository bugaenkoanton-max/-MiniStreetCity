"""Build the original fractured masonry and exposed reinforcement for a 16 m lot."""
from pathlib import Path
from tempfile import TemporaryDirectory

import numpy as np
from pxr import Gf, Sdf, Usd, UsdGeom, UsdShade, Vt

assets = Path(__file__).resolve().parents[2] / "MiniStreetCity"
rng = np.random.default_rng(73085)
batches = {name: [] for name in ("Foundation", "Large_facing", "Masonry", "Facing", "Rebar", "Loose_fragment")}

def triangle(name, a, b, c):
    batches[name].append([a, b, c])

def slab(name, x, z, radius, depth, elevation, tilt):
    count = int(rng.integers(5, 9))
    angles = np.arange(count) * (2 * np.pi / count) + rng.uniform(-.21, .21, count)
    shape = rng.uniform(.68, 1, count)
    ring = np.column_stack((np.cos(angles), np.sin(angles))) * shape[:, None] * radius
    top = np.column_stack((ring[:, 0], elevation + ring @ tilt + rng.uniform(-.06,.06,count), ring[:,1]))
    top += [x, 0, z]
    bottom = top.copy()
    bottom[:, [0, 2]] += rng.uniform(-.10, .10, (count, 2)) * min(radius)
    bottom[:, 1] -= depth * rng.uniform(.76, 1.1, count)
    bottom[:, 1] = np.maximum(bottom[:, 1], .015)
    top[:, 1] = np.maximum(top[:, 1], bottom[:, 1] + .07)
    center = top.mean(0) + [0, .05, 0]
    lip = top + (center - top) * rng.uniform(.04, .13, (count, 1))
    lip[:, 1] += np.minimum(depth * .23, rng.uniform(.025, .10, count))
    for i in range(count):
        j = (i + 1) % count
        triangle(name, center, lip[j], lip[i])
        triangle(name, lip[i], lip[j], top[j])
        triangle(name, lip[i], top[j], top[i])
        edge = {"Facing": "Masonry", "Large_facing": "Foundation"}.get(name, name)
        triangle(edge, top[i], top[j], bottom[j])
        triangle(edge, top[i], bottom[j], bottom[i])
        if name == "Loose_fragment":
            triangle(name, bottom.mean(0), bottom[i], bottom[j])
    return top

def bar(points, radius):
    rings = []
    for i, p in enumerate(points):
        tangent = points[min(i+1,len(points)-1)] - points[max(i-1,0)]
        tangent /= np.linalg.norm(tangent)
        side = np.cross(tangent, [0,1,0]); side /= np.linalg.norm(side)
        up = np.cross(tangent, side)
        rings.append([p + radius * (np.cos(a)*side + np.sin(a)*up) for a in np.arange(6)*np.pi/3])
    for r,s in zip(rings, rings[1:]):
        for i in range(6):
            j = (i+1)%6
            triangle("Rebar", r[i], r[j], s[j]); triangle("Rebar", r[i], s[j], s[i])

# A continuous bed supports the fragments and slopes back to grade at its edges.
def bed_height(x, z):
    remaining = max(0, 1 - np.hypot(x, z) / 7.4)
    return .012 + remaining**.85 * (1 + .19*np.sin(1.5*x+.8*z) + .12*np.cos(2*z))


rings = []
for band in range(1, 10):
    ring = []
    for j in range(48):
        angle = 2*np.pi*j/48
        radius = band/9 * (7.36 + .22*np.sin(5*angle) + .18*np.cos(7*angle))
        x, z = radius*np.array([np.cos(angle), np.sin(angle)])
        ring.append(np.array([x, bed_height(x,z) if band<9 else .008, z]))
    rings.append(ring)
for i, ring in enumerate(rings):
    for j in range(48):
        k = (j+1)%48
        if i == 0:
            triangle("Foundation", [0,bed_height(0,0),0], ring[k], ring[j])
        else:
            inner = rings[i-1]
            triangle("Foundation", inner[j], ring[k], ring[j])
            triangle("Foundation", inner[j], inner[k], ring[k])

# Crushed lower bed, tilted floor plates and shorter exposed bars.
for count, scale in [(112,.66), (38,1.25), (12,2.1)]:
    for i in range(count):
        angle=rng.uniform(0,2*np.pi); distance=np.sqrt(rng.random())
        x,z=6.4*distance*np.array([np.cos(angle),np.sin(angle)])
        reach=min(7.7-abs(x),7.7-abs(z),scale)
        radii=rng.uniform(.48,1,2)*reach
        tilt=rng.uniform(-.46,.46,2)
        name="Facing" if i%4==0 else "Masonry"
        if scale > 2:
            name = "Large_facing" if name == "Facing" else "Foundation"
        top=slab(name,x,z,radii,scale*.28, bed_height(x,z) + scale*rng.uniform(.12,.24),tilt)
        if scale>2 and i%2==0:
            p=top[0]*.82+top.mean(0)*.18
            bar(np.array([p,p+[.22,.29,.08],p+[.51,.44,.11],p+[.77,.34,.18]]),.036)
slab("Loose_fragment",0,0,np.array([.36,.24]),.18,.21,np.array([.16,-.18]))

with TemporaryDirectory() as tmp:
    dest=Path(tmp)/"ruins.usdc"
    stage=Usd.Stage.CreateNew(str(dest))
    UsdGeom.SetStageUpAxis(stage,UsdGeom.Tokens.y);UsdGeom.SetStageMetersPerUnit(stage,1)
    root=UsdGeom.Xform.Define(stage,"/Ruins");stage.SetDefaultPrim(root.GetPrim())
    for name,triangles in batches.items():
        verts=np.array(triangles)
        axis=np.cross(verts[:,1]-verts[:,0],verts[:,2]-verts[:,0])
        normals=axis/np.linalg.norm(axis,axis=1)[:,None]
        points=verts.reshape(-1,3).astype('f')
        mesh=UsdGeom.Mesh.Define(stage,"/Ruins/"+name)
        mesh.CreateSubdivisionSchemeAttr("none")
        mesh.CreatePointsAttr(Vt.Vec3fArray.FromNumpy(points))
        mesh.CreateFaceVertexCountsAttr(Vt.IntArray.FromNumpy(np.full(len(verts),3,'i')))
        mesh.CreateFaceVertexIndicesAttr(Vt.IntArray.FromNumpy(np.arange(len(points),dtype='i')))
        mesh.CreateNormalsAttr(Vt.Vec3fArray.FromNumpy(normals.astype('f')));mesh.SetNormalsInterpolation("uniform")
        uv=verts[:,:,[0,2]].copy()
        for i,dim in enumerate(np.abs(normals).argmax(1)):
            if dim!=1:uv[i]=verts[i][:,[2 if dim==0 else 0,1]]
        UsdGeom.PrimvarsAPI(mesh).CreatePrimvar("st",Sdf.ValueTypeNames.TexCoord2fArray,"vertex").Set(
            Vt.Vec2fArray.FromNumpy((uv.reshape(-1,2)/2.3).astype('f')))
        finish={"Foundation":"Masonry", "Loose_fragment":"Masonry", "Large_facing":"Facing"}.get(name,name)
        path="/Ruins/Materials/"+finish
        mat=UsdShade.Material.Define(stage,path)
        shader=UsdShade.Shader.Define(stage,path+"/Surface");shader.CreateIdAttr("UsdPreviewSurface")
        shader.CreateInput("roughness",Sdf.ValueTypeNames.Float).Set(.86)
        mat.CreateSurfaceOutput().ConnectToSource(shader.ConnectableAPI(),"surface")
        if name=="Rebar":
            shader.CreateInput("diffuseColor",Sdf.ValueTypeNames.Color3f).Set((.16,.083,.044))
            shader.CreateInput("metallic",Sdf.ValueTypeNames.Float).Set(.62)
        else:
            reader=UsdShade.Shader.Define(stage,path+"/UV");reader.CreateIdAttr("UsdPrimvarReader_float2")
            reader.CreateInput("varname",Sdf.ValueTypeNames.Token).Set("st")
            reader.CreateOutput("result",Sdf.ValueTypeNames.Float2)
            for channel,filename in [('diffuseColor','brick.jpg' if finish=='Facing' else 'concrete.jpg'),
                                     ('normal','brick-normal.jpg' if finish=='Facing' else 'concrete-normal.jpg')]:
                tex=UsdShade.Shader.Define(stage,path+"/"+channel);tex.CreateIdAttr("UsdUVTexture")
                tex.CreateInput("file",Sdf.ValueTypeNames.Asset).Set(Sdf.AssetPath("./"+filename))
                tex.CreateInput("sourceColorSpace",Sdf.ValueTypeNames.Token).Set("raw" if channel=="normal" else "sRGB")
                if channel=='normal':
                    tex.CreateInput("scale",Sdf.ValueTypeNames.Float4).Set((2,2,2,1))
                    tex.CreateInput("bias",Sdf.ValueTypeNames.Float4).Set((-1,-1,-1,0))
                for wrap in ('wrapS','wrapT'):tex.CreateInput(wrap,Sdf.ValueTypeNames.Token).Set("repeat")
                tex.CreateInput("st",Sdf.ValueTypeNames.Float2).ConnectToSource(reader.ConnectableAPI(),"result")
                tex.CreateOutput("rgb",Sdf.ValueTypeNames.Float3)
                kind=Sdf.ValueTypeNames.Normal3f if channel=="normal" else Sdf.ValueTypeNames.Color3f
                shader.CreateInput(channel,kind).ConnectToSource(tex.ConnectableAPI(),"rgb")
        UsdShade.MaterialBindingAPI.Apply(mesh.GetPrim()).Bind(mat)
    stage.GetRootLayer().Save()
    with Sdf.ZipFileWriter.CreateNew(str(assets/"collapse-rubble.usdz")) as package:
        package.AddFile(str(dest),"ruins.usdc")
        for f in ("concrete.jpg","concrete-normal.jpg","brick.jpg","brick-normal.jpg"):
            package.AddFile(str(assets/f),f)
print({name:len(tris) for name,tris in batches.items()})
