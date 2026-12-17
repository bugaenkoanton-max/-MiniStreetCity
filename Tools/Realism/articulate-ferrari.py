"""Split only proven Ferrari wheel faces from the approved static USDZ.
Requires numpy and OpenUSD usd-core 26.3; run the independent validator before use.
"""
import argparse, hashlib, json,collections,re,zipfile,tempfile,numpy as np
from pathlib import Path
from pxr import Usd,UsdGeom,UsdShade,Sdf,Gf,Vt
parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument("source",type=Path)
parser.add_argument("reference",type=Path)
parser.add_argument("destination",type=Path)
args=parser.parse_args()
temporary=tempfile.TemporaryDirectory(prefix="ferrari-wheel-")
work=Path(temporary.name)
old=args.source.resolve()
assert hashlib.sha256(old.read_bytes()).hexdigest()=="c9e35eacf779ae3f4a15f243f69966d41cdd651f944d6556928dcd17c400de9a", "Only the verified static asset is supported"
assert hashlib.sha256(args.reference.read_bytes()).hexdigest()=="fb1ec4a9b5590d1cc2698c7af516313c2042d76f0882668a41f2c284704aa74f", "Unexpected provenance extraction; do not silently change tolerances"
assert args.destination.resolve()!=old, "Never overwrite the source during split"
with zipfile.ZipFile(old) as z:
 assert len(z.namelist())==1; name=z.namelist()[0]; data=z.read(name)
layer=work/'original.usdc';layer.write_bytes(data)
src=Usd.Stage.Open(str(layer));xc=UsdGeom.XformCache()
ref=json.load(args.reference.open())
def norm(x): return re.sub(r'[^\w]','_',x) if not x[0].isdigit() else '_'+re.sub(r'[^\w]','_',x)
def keys(pts,idx):
 a=np.rint(pts*1e5).astype(np.int64)
 return [tuple(sorted(tuple(k) for k in tri)) for tri in a[idx]]
owners=collections.defaultdict(set);expected=collections.Counter();pivots={}
for o in ref:
 mat=norm(o['material']); ow=(o['wheel'],o['name'])
 for k in keys(np.array(o['points']),np.array(o['triangles'])):owners[mat,k].add(ow)
 if o['wheel']:
  expected[ow]+=len(o['triangles'])
  p=tuple(o['pivot']);assert pivots.setdefault(o['wheel'],p)==p
root=src.GetDefaultPrim();root_path=root.GetPath();root_world=xc.GetLocalToWorldTransform(root)
infos=[];actual=collections.Counter()
for p in src.Traverse():
 if not p.IsA(UsdGeom.Mesh):continue
 m=UsdGeom.Mesh(p);tf=xc.GetLocalToWorldTransform(p)
 raw=m.GetPointsAttr().Get()
 pts=np.array([tuple(tf.Transform(Gf.Vec3d(*v))) for v in raw]); ids=np.array(m.GetFaceVertexIndicesAttr().Get()).reshape(-1,3)
 assert all(x==3 for x in m.GetFaceVertexCountsAttr().Get())
 mat_obj=UsdShade.MaterialBindingAPI(p).ComputeBoundMaterial()[0];mat=mat_obj.GetPrim().GetName()
 groups=collections.defaultdict(list)
 for i,k in enumerate(keys(pts,ids)):
  ow=owners[mat,k]
  assert len(ow)<=1, (mat,i,ow)
  if ow:
   label=next(iter(ow))
   if label[0]:
    actual[label]+=1
    groups[(label[0],'brake' if label[1].startswith('brake') else 'rolling')].append(i)
    continue
  groups[(None,None)].append(i)
 if mat=='Taillight_Glass':
  # The exact approved source has a 1.86 m gap between the dashboard
  # red material and rear lights. No triangle crosses the partition.
  z=pts[ids][:,:,2]
  rear=np.flatnonzero(z.min(axis=1)>1.5).tolist()
  cabin=np.flatnonzero(z.max(axis=1)<0).tolist()
  assert len(rear)==5955 and len(cabin)==572 and len(rear)+len(cabin)==len(ids)
  groups={(None,None):cabin,(None,'rear_lamp'):rear}
 if mat=='Glass_Gray':
  # The approved material contains cover glass at both ends, the
  # windshield/rear window, and two isolated small instrument covers.
  connected=[]
  for i,face in enumerate(ids):
   vertices={tuple(pts[k]) for k in face}; faces=[i]
   for j in range(len(connected)-1,-1,-1):
    g,f=connected[j]
    if g&vertices: vertices|=g;faces+=f;connected.pop(j)
   connected.append((vertices,faces))
  front=[];rear=[];interior=[]
  for vertices,faces in connected:
   a=np.array(list(vertices));lo=a.min(axis=0);hi=a.max(axis=0)
   if lo[2]>.5: rear+=faces
   elif hi[2]<-1.4 or (lo[0]<0<hi[0] and lo[1]>.84 and hi[2]<-.28): front+=faces
   else:
    assert len(faces)==4 and -.68<lo[2]<hi[2]<-.65 and .75<lo[1]<hi[1]<.85 and hi[0]<0
    interior+=faces
  assert (len(front),len(rear),len(interior))==(676,1374,8)
  groups={(None,None):sorted(interior),(None,'glass_front'):sorted(front),(None,'glass_rear'):sorted(rear)}
 if len(groups)>1:
  print(mat, {str(k):len(v) for k,v in groups.items()})
  infos.append((str(p.GetPath()),mat,tf,groups))
assert actual==expected,(actual-expected,expected-actual)
print('unique wheel source faces',sum(actual.values()),'brake faces',sum(v for k,v in actual.items() if k[1].startswith('brake')))
# For each material, prove all candidate wheel triangles match one source owner.
# A root-aligned static frame precedes two named identity pivots. Brakes steer but do not roll.
wheel_ids={'wheel_fl':(0,0),'wheel_rl':(0,1),'wheel_fr':(1,0),'wheel_rr':(1,1)}
def T(p):return Gf.Matrix4d(1).SetTranslate(Gf.Vec3d(*p))
dst=work/'candidate.usdc';src.GetRootLayer().Export(str(dst));s=Usd.Stage.Open(str(dst));L=s.GetRootLayer()
wheel_paths={}
for w,pivot in pivots.items():
 side,axle=wheel_ids[w]
 frame=UsdGeom.Xform.Define(s,root_path.AppendChild(f'wheel_frame_{side}_{axle}'))
 frame.AddTransformOp().Set(T(pivot)*root_world.GetInverse())
 steer=UsdGeom.Xform.Define(s,frame.GetPath().AppendChild(f'ferrari_steering_{side}_{axle}'))
 steer.AddTranslateOp().Set(Gf.Vec3d(0))
 spin=UsdGeom.Xform.Define(s,steer.GetPath().AppendChild('ferrari_wheel_spin'))
 spin.AddTranslateOp().Set(Gf.Vec3d(0))
 wheel_paths[w]=(steer.GetPath(),spin.GetPath(),pivot)
for path,mat,tf,groups in infos:
 original=UsdGeom.Mesh(src.GetPrimAtPath(path)); p=original.GetPrim()
 points=list(original.GetPointsAttr().Get());idx=np.array(original.GetFaceVertexIndicesAttr().Get()).reshape(-1,3)
 normals=list(original.GetNormalsAttr().Get()); st=UsdGeom.PrimvarsAPI(p).GetPrimvar('st')
 uv=list(st.Get());assert original.GetNormalsInterpolation()=='faceVarying' and st.GetInterpolation()=='faceVarying' and not st.IsIndexed()
 assert len(normals)==len(uv)==3*len(idx)
 assert [str(v.GetPrimvarName()) for v in UsdGeom.PrimvarsAPI(p).GetPrimvars() if v.HasValue()]==['st']
 def set_subset(mesh,faces):
  newids=[];newpts=[];newnorm=[];newuv=[];remap={}
  for f in faces:
   for j,v in enumerate(idx[f]):
    v=int(v)
    if v not in remap: remap[v]=len(newpts);newpts.append(points[v])
    newids.append(remap[v]);newnorm.append(normals[3*f+j]);newuv.append(uv[3*f+j])
  assert newpts
  mesh.GetPointsAttr().Set(Vt.Vec3fArray(newpts));mesh.GetFaceVertexCountsAttr().Set(Vt.IntArray([3]*len(faces)));mesh.GetFaceVertexIndicesAttr().Set(Vt.IntArray(newids))
  mesh.GetNormalsAttr().Set(Vt.Vec3fArray(newnorm));UsdGeom.PrimvarsAPI(mesh.GetPrim()).GetPrimvar('st').Set(Vt.Vec2fArray(newuv))
  mesh.GetExtentAttr().Set(Vt.Vec3fArray([Gf.Vec3f(*(min(x[i] for x in newpts) for i in range(3))),Gf.Vec3f(*(max(x[i] for x in newpts) for i in range(3)))]))
 for (w,kind),faces in groups.items():
  if w is None and kind is None:
   set_subset(UsdGeom.Mesh(s.GetPrimAtPath(path)),faces);continue
  if kind in ('rear_lamp','glass_front','glass_rear'):
   # Source mesh has the same neutral world transform as the stage root.
   assert tf==root_world
   group_name={'rear_lamp':'Ferrari_Rear_Lamp','glass_front':'Ferrari_Glass_Front','glass_rear':'Ferrari_Glass_Rear'}[kind]
   dest=UsdGeom.Xform.Define(s,root_path.AppendChild(group_name)).GetPath().AppendChild(kind+'_mesh')
  else:
   steer,spin,pivot=wheel_paths[w]
   dest=(spin if kind=='rolling' else steer).AppendChild(mat+'_'+kind)
  assert Sdf.CopySpec(src.GetRootLayer(),Sdf.Path(path),L,dest)
  mesh=UsdGeom.Mesh(s.GetPrimAtPath(dest));set_subset(mesh,faces)
  if kind not in ('rear_lamp','glass_front','glass_rear'):
   x=UsdGeom.Xformable(mesh);x.ClearXformOpOrder();x.AddTransformOp().Set(tf*T(tuple(-v for v in pivot)))
  assert str(UsdShade.MaterialBindingAPI(mesh.GetPrim()).ComputeBoundMaterial()[0].GetPath())==str(UsdShade.MaterialBindingAPI(p).ComputeBoundMaterial()[0].GetPath())
L.Save()
# No external texture files in original package; keep original root filename and stored 64-byte alignment.
compact=work/'compact.usdc'
assert L.Export(str(compact))
target=args.destination.resolve()
with zipfile.ZipFile(target,'w',compression=zipfile.ZIP_STORED) as z:
 info=zipfile.ZipInfo(name,date_time=(1980,1,1,0,0,0)); info.compress_type=zipfile.ZIP_STORED
 # local extra field padding: valid extra field header 0x1986 + n bytes.
 n=(-30-len(name.encode())-4)%64
 import struct
 info.extra=struct.pack('<HH',0x1986,n)+bytes(n)
 z.writestr(info,compact.read_bytes())
print('wrote',target,target.stat().st_size)
