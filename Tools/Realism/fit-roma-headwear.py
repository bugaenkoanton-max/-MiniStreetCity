"""Fit Roma's existing lined hat and sports glasses to the close reference.

Requires NumPy and OpenUSD. Pass the build-80 Roma USDZ and a separate output.
"""
import sys
from hashlib import sha256
from pathlib import Path
from tempfile import TemporaryDirectory
from zipfile import ZipFile

import numpy as np
from pxr import Sdf, Usd, UsdGeom, UsdSkel, Vt


def smooth(a, b, x):
    t = np.clip((x-a)/(b-a), 0, 1)
    return t*t*(3-2*t)


def unit(v):
    return v/np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)


def fit_hat(points, triangles, groups, eye_z):
    shell = triangles[groups['Yellow_bucket_hat']]
    seam = triangles[groups['Bucket_hat_crown_seam']]
    # The original garment has 48 panels. Read the band's contour and free
    # edge from those rings so the inner lining and binding bend together.
    if shell.shape != (910, 3):
        raise ValueError('Unexpected bucket hat topology')
    rim = points[shell[:96:2,0]]
    band = points[shell[192:288:2,0]]
    center = (band.max(axis=0)+band.min(axis=0))/2

    def polar(vertices):
        x,y,_ = (vertices-center).T
        return np.arctan2(x,-y), np.hypot(x,y)

    ids = np.unique(np.concatenate((shell.ravel(),seam.ravel())))
    v = points[ids].copy()
    a,r = polar(v)
    ba,br = polar(band)
    ra,rr = polar(rim)
    inner = np.interp(a,ba,br,period=2*np.pi)
    outer = np.interp(a,ra,rr,period=2*np.pi)
    rim_height = np.interp(a,ra,rim[:,2],period=2*np.pi)
    band_height = np.interp(a,ba,band[:,2],period=2*np.pi)
    t = np.clip((r-inner)/(outer-inner),0,1)
    relative_z = v[:,2]-band_height
    front = np.cos(a)
    # The hat sits back on the head. The front edge clears the fringe, the
    # sides turn down beside the ears, and the dark rear lining frames the jaw.
    roll = .011*front
    desired_rim = eye_z-.071+.120*((1+front)*.5)**1.35+.0022*np.sin(2*a+.3)
    v[:,2] += roll + t*(desired_rim-rim_height-roll)
    v[:,2] -= .007*np.maximum(front,0)**2 * 4*t*(1-t)
    v[:,0] = center[0]+(v[:,0]-center[0])*(1-.135*t)
    v[:,1] = center[1]+(v[:,1]-center[1])*(1-.10*t)
    # Soften the top corners and form two unequal compression folds above
    # the band. Keep the original weave and stitching on their garment UVs.
    crown = smooth(.009,.061,relative_z)
    radius_ratio = np.clip(r/inner,0,1.1)
    sidefold = crown*radius_ratio*(.0035*np.cos(3*a+.5)+.002*np.sin(5*a-1.1))
    v[:,0] += np.sin(a)*sidefold
    v[:,1] -= np.cos(a)*sidefold
    v[:,2] += crown*(.010*(1-radius_ratio**2)-.007*radius_ratio**2+
                     .0035*radius_ratio*np.cos(3*a-.45))
    points[ids] = v

    return center,ba,br,band[:,2]


def restore_fringe(mesh, points, triangles, groups, band):
    # The former low brim removed the upper portion of short03 at export.
    # Restore only the front patch revealed by the new brim and weld its
    # original boundary to the existing textured hair. All new roots follow Head.
    with np.load(Path(__file__).with_name('roma-fringe.npz')) as patch:
        hp = patch['bind'].astype(float)
        ids = patch['old'].copy()
        faces = patch['new_faces']
        uvs = patch['uv'][faces]
    center,angles,radii,heights = band
    x,y,_ = (hp-center).T
    a = np.arctan2(x,-y)
    r = np.hypot(x,y)
    front = np.cos(a)
    lift = smooth(.45,.84,front)*(1-smooth(1.463,1.528,hp[:,2]))
    hp[:,2] += .028*lift
    hp[:,1] += .010*lift
    # Fit the hair at the band after raising the low fringe off the lenses.
    # The skin and hat share the same head transform at the forehead.
    bound = np.interp(a,angles,radii,period=2*np.pi)
    height = np.interp(a,angles,heights,period=2*np.pi)+.011*front
    top = smooth(-.035,-.003,hp[:,2]-height)
    crown = smooth(0,.053,hp[:,2]-height)
    excess = np.maximum(r-bound*(.96-.11*crown),0)*top
    hp[:,0] -= np.sin(a)*excess
    hp[:,1] += np.cos(a)*excess

    extra = ids<0
    points[ids[~extra]] = hp[~extra]
    ids[extra] = np.arange(extra.sum())+len(points)
    points = np.vstack((points,hp[extra]))
    new_tri = ids[faces]
    first = len(triangles)
    triangles = np.vstack((triangles,new_tri))
    groups['Hair'] = np.r_[groups['Hair'],np.arange(first,len(triangles))]
    subset = UsdGeom.Subset(mesh.GetPrim().GetChild('Hair'))
    subset.GetIndicesAttr().Set(Vt.IntArray.FromNumpy(groups['Hair'].astype('i')))
    mesh.GetFaceVertexCountsAttr().Set(Vt.IntArray.FromNumpy(np.full(len(triangles),3,'i')))
    mesh.GetFaceVertexIndicesAttr().Set(Vt.IntArray.FromNumpy(triangles.astype('i').ravel()))
    st = UsdGeom.PrimvarsAPI(mesh).GetPrimvar('st')
    uv = np.vstack((np.asarray(st.Get()),uvs.reshape(-1,2)))
    st.Set(Vt.Vec2fArray.FromNumpy(uv.astype('f')))
    binding = UsdSkel.BindingAPI(mesh.GetPrim())
    # Copy the proven rigid Head influence from the installed lens.
    head_point = triangles[groups['Optical_lens'][0],0]
    for pv,vt in [(binding.GetJointIndicesPrimvar(),Vt.IntArray),
                  (binding.GetJointWeightsPrimvar(),Vt.FloatArray)]:
        old = np.asarray(pv.Get()).reshape(-1,4)
        tail = np.tile(old[head_point],(extra.sum(),1))
        pv.Set(vt.FromNumpy(np.vstack((old,tail)).ravel()))
    return points,triangles


def fit_frames(points, triangles, groups, eye):
    frames = np.unique(triangles[groups['Eyeglass_frame']])
    lenses = np.unique(triangles[groups['Optical_lens']])
    if len(frames)!=808 or len(lenses)!=242:
        raise ValueError('Unexpected glasses topology')
    _,eye_y,eye_z = eye
    theta = np.arange(40)*(2*np.pi/40)

    def outline(side, angles, r):
        co,si = np.cos(angles),np.sin(angles)
        # A broad, nearly straight brow and slightly narrower lower corners.
        dx = .031*np.sign(co)*np.abs(co)**.46*(1+.084*si)*r
        dz = .0203*np.sign(si)*np.abs(si)**.53*r
        x = side*.0344 + dx
        z = eye_z+.0018+dz-.071*side*dx
        y = eye_y-.042+.0165*(x/.066)**2-.0031*(1-r*r)
        return np.column_stack((x,y,z))

    for side_index,side in enumerate((-1,1)):
        # Keep each temple's original ear bend. The hinge moves with the rim.
        rim = frames[side_index*368:side_index*368+320].reshape(40,8)
        arm = frames[side_index*368+320:(side_index+1)*368].reshape(6,8)
        old = points[rim].copy()
        middle = old.mean(axis=1)
        new = outline(side,theta,1)
        cross = old-middle[:,None]
        brow = smooth(.1,.87,np.sin(theta))
        cross[:,:,0] *= 1+.14*brow[:,None]
        cross[:,:,2] *= .99+.48*brow[:,None]
        points[rim] = new[:,None]+cross
        hinge = 0 if side>0 else 20
        arm_shift = (new[hinge]-middle[hinge])[None,None,:]
        points[arm] += arm_shift*np.array([1,.76,.38,.12,0,0])[:,None,None]
        lens = lenses[121*side_index:121*(side_index+1)]
        center = outline(side,np.array([0.]),0)[0]
        points[lens[0]] = center+[0,.00065,0]
        for row in range(3):
            pos = outline(side,theta,(row+1)/3)
            points[lens[1+row*40:1+(row+1)*40]] = pos+[0,.00065,0]

    bridge = frames[-72:].reshape(9,8)
    sections = points[bridge].copy()
    offset = sections-sections.mean(axis=1)[:,None]
    u = np.linspace(-1,1,len(bridge))
    # Shape the solid upper bridge down into the rims on either side of the nose.
    x = .009*u
    z = eye_z+.016+.0012*(1-u*u)
    y = eye_y-.042+.0009*u*u
    points[bridge] = np.column_stack((x,y,z))[:,None]+offset*[1,.95,1.45]


def update_normals(mesh, before, points, triangles, groups):
    normals = np.array(mesh.GetNormalsAttr().Get()).reshape(-1,3,3)
    for name in ('Yellow_bucket_hat','Bucket_hat_crown_seam','Eyeglass_frame','Optical_lens'):
        face_ids = groups[name]
        faces = triangles[face_ids]
        # Rotate authored corner normals rather than welding the hat hem, the
        # reverse-wound dark lining, or the eyewear bevel into their neighbours.
        def surface_n(v):
            a,b,c = v[faces].transpose(1,0,2)
            area = np.cross(b-a,c-a)
            sums = np.zeros_like(v)
            for corner in faces.T:
                np.add.at(sums,corner,area)
            return unit(sums)[faces]
        old,new = surface_n(before),surface_n(points)
        n = normals[face_ids].astype(float)
        axis = np.cross(old,new)
        cosine = np.sum(old*new,axis=-1,keepdims=True)
        normals[face_ids] = unit(n+np.cross(axis,n)+np.cross(axis,np.cross(axis,n))/np.maximum(1+cosine,1e-8))
    hair_faces = triangles[groups['Hair']]
    a,b,c = points[hair_faces].transpose(1,0,2)
    accum = np.zeros_like(points)
    for column in hair_faces.T:
        np.add.at(accum,column,np.cross(b-a,c-a))
    extra = np.zeros((len(triangles)-len(normals),3,3))
    normals = np.concatenate((normals,extra))
    normals[groups['Hair']] = unit(accum)[hair_faces]
    mesh.GetNormalsAttr().Set(Vt.Vec3fArray.FromNumpy(normals.reshape(-1,3).astype('f')))


def fit(source, output):
    if source.resolve()==output.resolve():
        raise ValueError('Choose a separate output file')
    if sha256(source.read_bytes()).hexdigest()!='23433f367833f14c975c25b569fe48be1ac3645939a9ad3d71af8ce64d4f6ada':
        raise ValueError('Expected the build-80 Roma mesh')
    with ZipFile(source) as archive, TemporaryDirectory() as tmp:
        root = Path(tmp)
        layer,*members = archive.namelist()
        archive.extractall(root)
        stage = Usd.Stage.Open(str(root/layer))
        mesh, = [UsdGeom.Mesh(p) for p in stage.Traverse() if p.IsA(UsdGeom.Mesh)]
        rig, = [UsdSkel.Skeleton(p) for p in stage.Traverse() if p.IsA(UsdSkel.Skeleton)]
        names = [str(n).split('/')[-1] for n in rig.GetJointsAttr().Get()]
        eye = rig.GetBindTransformsAttr().Get()[names.index('LeftEye')].ExtractTranslation()
        before = np.array(mesh.GetPointsAttr().Get(),dtype=float)
        points = before.copy()
        triangles = np.array(mesh.GetFaceVertexIndicesAttr().Get()).reshape(-1,3)
        groups = {s.GetPrim().GetName():np.array(s.GetIndicesAttr().Get()) for s in UsdGeom.Subset.GetAllGeomSubsets(mesh)}
        band = fit_hat(points,triangles,groups,eye[2])
        fit_frames(points,triangles,groups,eye)
        points,triangles = restore_fringe(mesh,points,triangles,groups,band)
        update_normals(mesh,before,points,triangles,groups)
        mesh.GetPointsAttr().Set(Vt.Vec3fArray.FromNumpy(points.astype('f')))
        mesh.GetExtentAttr().Set(Vt.Vec3fArray.FromNumpy(np.array([points.min(0),points.max(0)],'f')))
        lens = stage.GetPrimAtPath('/Character/_materials/Optical_lens/Surface')
        lens.GetAttribute('inputs:metallic').Set(.89)
        lens.GetAttribute('inputs:roughness').Set(.125)
        lens.GetAttribute('inputs:diffuseColor').Set((.95,.095,.012))
        frame = stage.GetPrimAtPath('/Character/_materials/Eyeglass_frame/Surface')
        frame.GetAttribute('inputs:roughness').Set(.34)
        fitted = root/'headwear.usdc'
        if not stage.GetRootLayer().Export(str(fitted)):
            raise RuntimeError('Could not write the fitted mesh')
        with TemporaryDirectory(dir=output.parent) as dest:
            package = Path(dest)/'roma.usdz'
            with Sdf.ZipFileWriter.CreateNew(str(package)) as writer:
                writer.AddFile(str(fitted),layer)
                for name in members:
                    writer.AddFile(str(root/name),name)
            package.replace(output)


if __name__=='__main__':
    fit(*map(Path,sys.argv[1:]))
