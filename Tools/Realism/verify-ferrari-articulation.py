"""Verify neutral geometry and wheel motion independently of source classification."""
import argparse
from collections import Counter
from pathlib import Path
from pxr import Usd,UsdGeom,UsdShade,Gf
import zipfile,struct,hashlib
p=argparse.ArgumentParser(description=__doc__)
p.add_argument("source",type=Path);p.add_argument("candidate",type=Path)
args=p.parse_args()
old=args.source.resolve();target=args.candidate.resolve()
with zipfile.ZipFile(old) as z: name=z.namelist()[0]
with zipfile.ZipFile(old) as oz,zipfile.ZipFile(target) as nz:
 assert nz.testzip() is None and oz.namelist()==nz.namelist()
 for x in nz.infolist():
  a,b=struct.unpack_from('<HH',target.read_bytes(),x.header_offset+26)
  assert x.compress_type==0 and (x.header_offset+30+a+b)%64==0
  if x.filename!=name:assert hashlib.sha256(nz.read(x.filename)).digest()==hashlib.sha256(oz.read(x.filename)).digest()
a=Usd.Stage.Open(str(old));b=Usd.Stage.Open(str(target))
def signature(stage, select=lambda p:True):
 xc=UsdGeom.XformCache();out=Counter()
 for p in stage.Traverse():
  if not p.IsA(UsdGeom.Mesh) or not select(p):continue
  m=UsdGeom.Mesh(p);tf=xc.GetLocalToWorldTransform(p);pts=[tf.Transform(Gf.Vec3d(*x)) for x in m.GetPointsAttr().Get()];ids=list(m.GetFaceVertexIndicesAttr().Get());counts=m.GetFaceVertexCountsAttr().Get();assert all(c==3 for c in counts)
  mat=str(UsdShade.MaterialBindingAPI(p).ComputeBoundMaterial()[0].GetPath())
  st=UsdGeom.PrimvarsAPI(p).GetPrimvar('st');uv=list(st.ComputeFlattened());un=st.GetInterpolation();ns=list(m.GetNormalsAttr().Get());nn=m.GetNormalsInterpolation();nt=tf.GetInverse().GetTranspose()
  assert un==nn=='faceVarying' and len(uv)==len(ns)==len(ids)
  def q(v,k):return tuple(round(x*k) for x in v)
  for j in range(0,len(ids),3):
   corners=[]
   for h in range(j,j+3):
    v=ids[h];normal=nt.TransformDir(Gf.Vec3d(*ns[h])).GetNormalized();corners.append((q(pts[v],1e6),q(uv[h],1e7),q(normal,1e7)))
   out[(mat,str(m.GetOrientationAttr().Get()),min(tuple(corners[k:]+corners[:k]) for k in range(3)))]+=1
 return out
sa,sb=signature(a),signature(b)
print('Neutral',sum(sa.values()),sum(sb.values()),'removed',sum((sa-sb).values()),'added',sum((sb-sa).values()))
assert sa==sb
assert UsdGeom.GetStageUpAxis(a)==UsdGeom.GetStageUpAxis(b) and UsdGeom.GetStageMetersPerUnit(a)==UsdGeom.GetStageMetersPerUnit(b)
assert a.GetDefaultPrim().GetPath()==b.GetDefaultPrim().GetPath()
# unchanged material/shader graph exact authored properties and relationships
def materials(s):
 return {str(p.GetPath()):(p.GetTypeName(),[(str(v.GetName()),str(v.Get()),list(map(str,v.GetConnections()))) for v in p.GetAttributes() if v.HasAuthoredValueOpinion()]) for p in s.Traverse() if p.IsA(UsdShade.Material) or p.IsA(UsdShade.Shader)}
assert materials(a)==materials(b)
# Directly inspect exact world-aligned steering and spin axes, then use isolated session layer.
st=[];sp=[]
for p in b.Traverse():
 if p.GetName().startswith('ferrari_steering_'):st.append(p)
 if p.GetName()=='ferrari_wheel_spin':sp.append(p)
assert len(st)==len(sp)==4
xc=UsdGeom.XformCache()
for p in st+sp:
 tf=xc.GetLocalToWorldTransform(p)
 for i,axis in enumerate([Gf.Vec3d(1,0,0),Gf.Vec3d(0,1,0),Gf.Vec3d(0,0,1)]):assert (tf.TransformDir(axis)-axis).GetLength()<1e-10
 print(p.GetPath(),tf.ExtractTranslation())
def rolling(p):return 'ferrari_wheel_spin/' in str(p.GetPath())
def brake(p):return p.GetName().endswith('_brake')
assert sum(signature(b,rolling).values())==14611
assert sum(signature(b,brake).values())==3376
assert sum(signature(b,lambda p:'Ferrari_Rear_Lamp/' in str(p.GetPath())).values())==5955
assert sum(signature(b,lambda p:'/Taillight_Glass/' in str(p.GetPath())).values())==572
assert sum(signature(b,lambda p:'Ferrari_Glass_Front/' in str(p.GetPath())).values())==676
assert sum(signature(b,lambda p:'Ferrari_Glass_Rear/' in str(p.GetPath())).values())==1374
assert sum(signature(b,lambda p:'/Glass_Gray/' in str(p.GetPath())).values())==8
fixed=signature(b,lambda p:not rolling(p));rotated=signature(b,rolling)
b.SetEditTarget(b.GetSessionLayer())
for p in sp:UsdGeom.Xformable(p).AddRotateXOp().Set(60)
assert signature(b,lambda p:not rolling(p))==fixed and signature(b,rolling)!=rotated
for p in sp:UsdGeom.Xformable(p).GetOrderedXformOps()[-1].Set(0)
assert signature(b)==sa
print('PASS material graphs, exact winding/position/UV/normal signature, 4 aligned pivots, rolling/brake isolation, restore, ZIP CRC/alignment')
print('Asset bytes old/new',old.stat().st_size,target.stat().st_size)
