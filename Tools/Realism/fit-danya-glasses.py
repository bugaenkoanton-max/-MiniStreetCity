"""Refit build-82 Danya's existing head-skinned glasses; do not add a second pair.
Run: python fit-danya-glasses.py danya.usdz danya-fitted.usdz
Requires numpy, usd-core and portrait_normals.py from Tools/Realism.
"""
import argparse
from hashlib import sha1
from pathlib import Path
from tempfile import TemporaryDirectory
from zipfile import ZipFile
import numpy as np

SOURCE_BLOB = 'b87d221d5a84c42ca3509bbdcf0204e1cd609611'
THETA = np.arange(40)*2*np.pi/40


def outline(side, t, r, eye):
    ex, ey, ez = eye
    c, s = np.cos(t), np.sin(t)
    dx = .029*np.sign(c)*np.abs(c)**.53*(1+.09*s)*r
    dz = .0205*np.sign(s)*np.abs(s)**.62*r
    x = side*(abs(ex)+.0035)+dx
    y = ey-.039+.018*(x/.065)**2-.0025*(1-r*r)
    z = ez+.0005+dz+.025*side*dx
    return np.column_stack((x,y,z))


def reshape(points, frames, lenses, eye):
    if len(frames)!=808 or len(lenses)!=242:
        raise ValueError('Unexpected eyewear topology')
    for i, side in enumerate((-1,1)):
        rim = frames[i*368:i*368+320].reshape(40,8)
        arm = frames[i*368+320:(i+1)*368].reshape(6,8)
        old = points[rim].copy()
        middle = old.mean(axis=1)
        new = outline(side, THETA, 1, eye)
        cross = old-middle[:,None,:]
        brow = np.maximum(0,np.sin(THETA))
        cross *= np.array([1.15,1.10,1.18])[None,None,:]
        cross *= (1+.40*brow)[:,None,None]
        points[rim] = new[:,None,:]+cross
        hinge = 0 if side>0 else 20
        points[arm] += (new[hinge]-middle[hinge])[None,None,:]*np.array([1,.76,.38,.12,0,0])[:,None,None]
        lens = lenses[i*121:(i+1)*121]
        points[lens[0]] = outline(side,np.array([0.]),0,eye)[0]+[0,.0007,0]
        for row in range(3):
            points[lens[1+row*40:1+(row+1)*40]] = outline(side,THETA,(row+1)/3,eye)+[0,.0007,0]
    bridge = frames[-72:].reshape(9,8)
    section = points[bridge].copy()
    offset = section-section.mean(axis=1)[:,None,:]
    # Endpoints sit on the upper inner part of each lens rim.
    u = np.linspace(-1,1,9)
    t = np.pi-.30
    ends = outline(1,np.array([t]),1,eye)[0]
    x = abs(ends[0])*u
    y = ends[1]-.001*(1-u*u)
    z = ends[2]+.002*(1-u*u)
    points[bridge] = np.column_stack((x,y,z))[:,None,:]+offset*[1.15,1.12,1.55]
    if not np.isfinite(points).all():
        raise ValueError('Nonfinite geometry')


def fit(source, output):
    from pxr import Sdf, Gf, Usd, UsdGeom, UsdSkel, Vt
    from portrait_normals import update_normals
    if source.resolve()==output.resolve():
        raise ValueError('Use a separate output path')
    data = source.read_bytes()
    if sha1(b'blob '+str(len(data)).encode()+b'\0'+data).hexdigest()!=SOURCE_BLOB:
        raise ValueError('Expected exact build-82 Danya source blob')
    with ZipFile(source) as archive, TemporaryDirectory() as tmp:
        root=Path(tmp)
        layer,*members=archive.namelist()
        if archive.testzip(): raise ValueError('Bad source ZIP CRC')
        archive.extractall(root)
        stage=Usd.Stage.Open(str(root/layer))
        mesh,=[UsdGeom.Mesh(p) for p in stage.Traverse() if p.IsA(UsdGeom.Mesh)]
        rig,=[UsdSkel.Skeleton(p) for p in stage.Traverse() if p.IsA(UsdSkel.Skeleton)]
        names=[str(j).split('/')[-1] for j in rig.GetJointsAttr().Get()]
        eye=np.array(rig.GetBindTransformsAttr().Get()[names.index('LeftEye')].ExtractTranslation())
        old=np.array(mesh.GetPointsAttr().Get(),dtype=float)
        points=old.copy()
        tri=np.array(mesh.GetFaceVertexIndicesAttr().Get()).reshape(-1,3)
        groups={s.GetPrim().GetName():np.array(s.GetIndicesAttr().Get()) for s in UsdGeom.Subset.GetAllGeomSubsets(mesh)}
        frames=np.unique(tri[groups['Eyeglass_frame']]); lenses=np.unique(tri[groups['Optical_lens']])
        ids=np.r_[frames,lenses]
        if len(np.unique(ids))!=len(ids): raise ValueError('Unexpected shared vertices')
        other=np.unique(tri[np.concatenate([v for k,v in groups.items() if k not in ('Eyeglass_frame','Optical_lens')])])
        if np.intersect1d(ids,other).size: raise ValueError('Eyewear overlaps other mesh groups')
        binding=UsdSkel.BindingAPI(mesh.GetPrim())
        joints=np.array(binding.GetJointIndicesPrimvar().Get()).reshape(-1,4)
        weights=np.array(binding.GetJointWeightsPrimvar().Get()).reshape(-1,4)
        if not np.allclose(np.sum(weights[ids]*(joints[ids]==names.index('Head')),axis=1),1):
            raise ValueError('Eyewear is not rigidly attached to Head')
        reshape(points,frames,lenses,eye)
        if not np.array_equal(points[other],old[other]): raise ValueError('Unrelated mesh changed')
        update_normals(mesh,tri,old,points)
        mesh.GetPointsAttr().Set(Vt.Vec3fArray.FromNumpy(points.astype('f')))
        mesh.GetExtentAttr().Set(Vt.Vec3fArray.FromNumpy(np.array([points.min(0),points.max(0)],'f')))
        base='/Character/_materials/'
        for name,props in [('Eyeglass_frame',{'diffuseColor':Gf.Vec3f(.012,.014,.017),'metallic':.03,'roughness':.35}),('Optical_lens',{'diffuseColor':Gf.Vec3f(.92,.96,.98),'metallic':0.,'roughness':.09,'opacity':.065})]:
            prim=stage.GetPrimAtPath(base+name+'/Surface')
            for k,v in props.items():
                attr=prim.GetAttribute('inputs:'+k)
                if not attr or not attr.Set(v): raise ValueError('Missing material input '+k)
        fitted=root/'fitted.usdc'
        if not stage.GetRootLayer().Export(str(fitted)): raise RuntimeError('Export failed')
        with TemporaryDirectory(dir=output.parent) as dest:
            package=Path(dest)/'danya.usdz'
            with Sdf.ZipFileWriter.CreateNew(str(package)) as writer:
                writer.AddFile(str(fitted),layer)
                for name in members: writer.AddFile(str(root/name),name)
            with ZipFile(package) as check:
                if check.testzip(): raise ValueError('Output CRC failed')
            if not Usd.Stage.Open(str(package)): raise ValueError('Output USDZ cannot open')
            package.replace(output)


def self_test():
    eye=np.array([.029,0.,1.4]); frames=np.arange(808); lenses=np.arange(808,1050)
    points=np.zeros((1051,3)); points[-1]=[.1,.2,.3]
    for i,side in enumerate((-1,1)):
        rim=frames[i*368:i*368+320].reshape(40,8)
        points[rim]=outline(side,THETA,1,eye)[:,None,:]
    reshape(points,frames,lenses,eye)
    assert np.isfinite(points).all() and np.array_equal(points[-1],[.1,.2,.3])
    assert np.allclose(points[frames[:320]].reshape(40,8,3).mean(axis=1),outline(-1,THETA,1,eye))
    assert np.allclose(points[frames[-72:]].reshape(9,8,3)[-1].mean(axis=0),outline(1,np.array([np.pi-.30]),1,eye)[0])
    print('Synthetic geometry checks passed; real USDZ not tested.')

if __name__=='__main__':
    parser=argparse.ArgumentParser(); parser.add_argument('source',nargs='?',type=Path); parser.add_argument('output',nargs='?',type=Path); parser.add_argument('--self-test',action='store_true'); args=parser.parse_args()
    if args.self_test: self_test()
    elif args.source and args.output: fit(args.source,args.output)
    else: parser.error('Provide source and output, or --self-test')
