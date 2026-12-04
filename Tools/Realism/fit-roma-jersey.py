"""Fit the CC0 MakeHuman casualsuit06 jersey to Roma's build-78 rig.

python fit-roma-jersey.py BUILD78/roma.usdz OUTPUT/roma.usdz ARA/public/assets/textures
The adjacent NPZ contains just the selected CC0 clothing and upper-body patches
in the mesh's bind frame, plus the skin seam correspondence for build 78.
"""
import sys
from pathlib import Path
from hashlib import sha256
from tempfile import TemporaryDirectory
from zipfile import ZipFile
import numpy as np
from PIL import Image
from scipy.spatial import cKDTree
from scipy.ndimage import distance_transform_edt
from pxr import Sdf, Usd, UsdGeom, UsdSkel, Vt


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)


def ramp(a, b, x):
    t = np.clip((x-a)/(b-a), 0, 1)
    return t*t*(3-2*t)


def smooth_normals(points, faces):
    # The CC0 garment has split UVs. Accumulate on coincident positions so a
    # chart boundary doesn't leave a crease in the neck or sleeves.
    _, seam = np.unique(points.round(6), axis=0, return_inverse=True)
    a,b,c = points[faces].transpose(1,0,2)
    sums = np.zeros((seam.max()+1,3))
    for corner in faces.T:
        np.add.at(sums, seam[corner], np.cross(b-a,c-a))
    return unit(sums)[seam]


def tailor(points):
    p = points.copy()
    x,y,z = points.T
    lower = 1-ramp(.84,1.26,z)
    p[:,0] *= 1+.14*lower
    p[:,1] += (y-.016)*(.23*lower)
    p[:,2] -= .054*(1-ramp(.84,1.03,z))*(1+.20*np.sin(16*x))
    # Open the two sleeve tubes around the arms before lowering the cuffs.
    sleeve = ramp(.168,.245,abs(x))*ramp(1.02,1.13,z)*(1-ramp(1.24,1.30,z))
    p[:,0] += .016*np.sign(x)*sleeve
    p[:,2] -= .030*sleeve
    return p


def bake_colour(path, normal_path, print_path, textures, points, uv, faces):
    # Place the old printed jersey on the new authored UV islands. Keep the
    # fabric lighting and normal map in their native, matching atlas layout.
    side = 1024
    image = np.asarray(Image.open(textures/'outfit_male_casualsuit06.jpg').convert('L').resize((side,side)),float)
    print_image = np.asarray(Image.open(print_path).convert('RGB'))
    height,width = print_image.shape[:2]
    pixels = np.zeros((side,side,3),np.uint8)
    used = np.zeros((side,side),bool)
    chart = uv*[side,-side]+[-.5,side-.5]
    for indices in faces:
        a,b,c = chart[indices]
        lo = np.maximum(0,np.ceil(np.min([a,b,c],axis=0)).astype(int))
        hi = np.minimum(side-1,np.floor(np.max([a,b,c],axis=0)).astype(int))
        if np.any(hi<lo):
            continue
        xx,yy = np.meshgrid(np.arange(lo[0],hi[0]+1),np.arange(lo[1],hi[1]+1))
        e,f = b-a,c-a
        det = e[0]*f[1]-e[1]*f[0]
        if abs(det)<1e-8:
            continue
        h,k = xx-a[0],yy-a[1]
        u,v = (h*f[1]-k*f[0])/det,(k*e[0]-h*e[1])/det
        inside = (u>=0)&(v>=0)&(u+v<=1)
        x,y = xx[inside],yy[inside]
        p,q,r = points[indices]
        pos = p+u[inside,None]*(q-p)+v[inside,None]*(r-p)
        col = ((np.arctan2(pos[:,0],-(pos[:,1]+.025))/(2*np.pi)+.5)*width).astype(int)%width
        row = np.clip(((1-(pos[:,2]-.765)/.595)*height).astype(int),0,height-1)
        pixels[y,x] = print_image[row,col]*(.67+.33*image[y,x,None]/255)
        used[y,x] = True
    # Colour padding prevents bright seams when iOS generates mip levels.
    nearest = distance_transform_edt(~used, return_distances=False, return_indices=True)
    Image.fromarray(pixels[tuple(nearest)]).save(path,quality=92,subsampling=0)
    Image.open(textures/'outfit_male_casualsuit06_normal.jpg').convert('RGB').resize(
        (side,side),Image.Resampling.LANCZOS).save(normal_path,quality=93,subsampling=0)


class Surface:
    def __init__(self, points, faces):
        self.faces = faces
        self.a,b,c = points[faces].transpose(1,0,2)
        self.ab,self.ac = b-self.a,c-self.a
        self.n = unit(np.cross(self.ab,self.ac))
        self.tree = cKDTree((self.a+b+c)/3)

    def closest(self, points):
        _, ids = self.tree.query(points,k=16)
        ab,ac = self.ab[ids],self.ac[ids]
        rel = points[:,None]-self.a[ids]
        def dot(a,b):
            return np.sum(a*b,axis=-1)
        aa,bb,cc = dot(ab,ab),dot(ac,ac),dot(ab,ac)
        det = np.maximum(aa*bb-cc**2,1e-18)
        u,v = (dot(rel,ab)*bb-dot(rel,ac)*cc)/det,(dot(rel,ac)*aa-dot(rel,ab)*cc)/det
        bary = np.maximum(np.stack((1-u-v,u,v),axis=-1),0)
        bary /= bary.sum(axis=-1,keepdims=True)
        pts = self.a[ids]+bary[:,:,1,None]*ab+bary[:,:,2,None]*ac
        choice = np.argmin(np.linalg.norm(pts-points[:,None],axis=-1),axis=1)
        table = np.arange(len(points)),choice
        return ids[table],bary[table],pts[table]

    def hit(self, center, direction):
        d = unit(direction)
        h = np.cross(d,self.ac)
        det = np.sum(h*self.ab,axis=1)
        inv = np.divide(1,det,where=abs(det)>1e-12,out=np.zeros_like(det))
        rel = center-self.a
        q = np.cross(rel,self.ab)
        u,v,t = (rel*h).sum(1)*inv,(q@d)*inv,(self.ac*q).sum(1)*inv
        hits = np.flatnonzero((abs(det)>1e-12)&(u>=0)&(v>=0)&(u+v<=1)&(t>0))
        if not len(hits):
            raise ValueError(f'No garment at {center} along {d}')
        i = hits[np.argmin(t[hits])]
        return center+t[i]*d


def skin_mix(surface, points, weights, joints):
    ids,bary,_ = surface.closest(points)
    lookup = surface.faces[ids]
    mix = np.zeros((len(points),int(joints.max())+1))
    for corner in range(3):
        np.add.at(mix,(np.arange(len(points))[:,None],joints[lookup[:,corner]]),
                  weights[lookup[:,corner]]*bary[:,corner,None])
    which = np.argsort(-mix,axis=1)[:,:4]
    w = np.take_along_axis(mix,which,axis=1)
    return which,w/w.sum(1,keepdims=True)


def fit_sleeves(shirt, shirt_j, shirt_w, body, body_j, body_w):
    # Wrap the actual upper arm in a small air gap. Transfer the skin weights
    # beneath each sleeve so a bent elbow cannot pull the arm through the cuff.
    for side in (-1,1):
        shoulder = np.array([side*.16,-.015,1.25])
        axis = unit(np.array([side*.151,-.005,-.169]))
        rel = shirt-shoulder
        along = rel@axis
        radial = rel-along[:,None]*axis
        radius = np.linalg.norm(radial,axis=1)
        use = np.flatnonzero((side*shirt[:,0]>.155)&(along>-.055)&(radius<.12))
        center = shoulder+along[use,None]*axis
        direction = unit(radial[use])
        influence = ramp(.155,.20,side*shirt[use,0])
        corrected = []
        for q,d,t in zip(center,direction,radius[use]):
            try:
                skin = body.hit(q,d)
                clearance = np.linalg.norm(skin-q)+.013-t
            except ValueError:
                clearance = 0
            corrected.append(max(0,min(.045,clearance)))
        shirt[use] += (influence*np.asarray(corrected))[:,None]*direction
        ids,bary,_ = body.closest(shirt[use])
        mixed = np.zeros((len(use),max(body_j.max(),shirt_j.max())+1))
        rows = np.arange(len(use))[:,None]
        np.add.at(mixed,(rows,shirt_j[use]),(1-influence[:,None])*shirt_w[use])
        for k in range(3):
            verts = body.faces[ids,k]
            np.add.at(mixed,(rows,body_j[verts]),(influence*bary[:,k])[:,None]*body_w[verts])
        top = np.argsort(-mixed,axis=1)[:,:4]
        weights = np.take_along_axis(mixed,top,axis=1)
        shirt_j[use],shirt_w[use] = top,weights/weights.sum(1,keepdims=True)


def fit_pack(points, tri, groups, shell, joints, weights, shirt_j, shirt_w):
    old = points.copy()
    bag = Surface(old,tri[groups['Backpack']])
    bands = tri[groups['Woven_webbing']]
    sides = np.split(np.unique(bands),2)
    for ids in sides:
        rings = old[ids].reshape(-1,6,3)
        centers = rings.mean(1)
        path = []
        for i,q in enumerate(centers):
            origin = np.array([q[0],-.025,1.25]) if i<29 else np.array([0,-.025,q[2]])
            direction = unit(q-origin)
            p = shell.hit(origin,direction)+.0035*direction
            if 27<=i<=49:
                front = shell.hit([np.clip(q[0],-.129,.129),-.025,q[2]],np.array([0,-1,0]))+[0,-.0035,0]
                influence = ramp(27,32,i)*(1-ramp(38,49,i))
                p = (1-influence)*p+influence*front
            # Sew each end into the front wall of the pack. Blend through the
            # last few rows so the lower attachment cannot end in free space.
            anchor = max(1-ramp(0,7,i),ramp(len(rings)-9,len(rings)-1,i))
            if anchor:
                _,_,attachment = bag.closest(q[None])
                p = p*(1-anchor)+attachment[0]*anchor
            path.append(p)
        path = np.array(path)
        for _ in range(3):
            path[1:-1] = (path[:-2]+2*path[1:-1]+path[2:])*.25
        _,_,contact = shell.closest(path)
        idx,_,_ = shell.closest(contact)
        normal = shell.n[idx].copy()
        for _ in range(3):
            normal[1:-1] = unit(normal[:-2]+2*normal[1:-1]+normal[2:])
        tangent = unit(np.gradient(path,axis=0))
        across = unit(np.cross(tangent,normal))
        if np.median(np.sum(across*(rings[:,2]-rings[:,0]),axis=1))<0:
            across *= -1
        width = np.linspace(.017,.011,len(path))
        mid = path+.0025*normal
        left,right = path-width[:,None]*across,path+width[:,None]*across
        new_band = np.stack((left,mid,right,right-.002*normal,
                             mid-.002*normal,left-.002*normal),axis=1).reshape(-1,3)
        side = np.sign(centers[0,0])
        # The rear zipper and pull belong to the pack, outside the strap runs.
        edge_hardware = np.unique(tri[np.r_[groups['Webbing_edge'],groups['Bag_hardware']]])
        detail = edge_hardware[(side*old[edge_hardware,0]>0)&(old[edge_hardware,1]<.22)]
        old_band = Surface(old,bands[np.isin(bands[:,0],ids)])
        near,bary,_ = old_band.closest(old[detail])
        points[ids] = new_band
        refs = old_band.faces[near]
        points[detail] += np.sum((points[refs]-old[refs])*bary[:,:,None],axis=1)
        for group in (ids,detail):
            joint,weight = skin_mix(shell,points[group],shirt_w,shirt_j)
            joints[group],weights[group] = joint,weight
        # Keep the stitched ends attached under arm rotation and seated flexion.
        for row in (0,-1):
            group = ids.reshape(-1,6)[row]
            joints[group],weights[group] = skin_mix(bag,points[group],weights,joints)


def build(source, output, textures):
    if source.resolve()==output.resolve():
        raise ValueError('Choose a separate output package')
    # The skin-to-sleeve weld table refers to this specific source mesh.
    if sha256(source.read_bytes()).hexdigest() != 'd2c1c0dd24f8b6a350b7b8a445b6837ddc2fe2426acdaaf07035ef793a4abc86':
        raise ValueError('The skin correspondence requires the build-78 Roma asset')
    with np.load(Path(__file__).with_name('roma-shirt-source.npz')) as data, TemporaryDirectory() as tmp:
        root = Path(tmp)
        with ZipFile(source) as archive:
            layer = archive.namelist()[0]
            archive.extractall(root)
        stage = Usd.Stage.Open(str(root/layer))
        mesh, = [UsdGeom.Mesh(p) for p in stage.Traverse() if p.IsA(UsdGeom.Mesh)]
        prim = mesh.GetPrim()
        if not prim.GetCustomDataByKey('portrait78') or prim.GetCustomDataByKey('romaJersey79'):
            raise ValueError('Expected the build-78 Roma mesh')
        points = np.array(mesh.GetPointsAttr().Get(),dtype=float)
        tri = np.array(mesh.GetFaceVertexIndicesAttr().Get()).reshape(-1,3)
        normal = np.array(mesh.GetNormalsAttr().Get()).reshape(-1,3,3)
        st = UsdGeom.PrimvarsAPI(prim).GetPrimvar('st')
        uvs = np.array(st.Get()).reshape(-1,3,2)
        bind = UsdSkel.BindingAPI(prim)
        jattr,wattr = bind.GetJointIndicesPrimvar(),bind.GetJointWeightsPrimvar()
        joints = np.array(jattr.Get()).reshape(-1,4)
        weights = np.array(wattr.Get()).reshape(-1,4)
        groups = {s.GetPrim().GetName():np.array(s.GetIndicesAttr().Get()) for s in UsdGeom.Subset.GetAllGeomSubsets(mesh)}
        shirt = tailor(data['shirt_p'])
        sf = data['shirt_f']
        bare = data['bare_p'].copy()
        # Match the wider build-77 torso where its original arms meet the new skin.
        z = bare[:,2]/1.578
        core = ramp(.49,.59,z)*(1-ramp(.76,.85,z))*(1-ramp(.18,.34,abs(bare[:,0])))
        volume = core*(.095+.060*(1-ramp(.60,.75,z)))
        bare[:,0] *= 1+volume
        bare[:,1] += (bare[:,1]+.035)*volume*1.10
        weld = data['weld'].copy()
        add = weld<0
        weld[add] = np.arange(add.sum())+len(points)
        bf = data['bare_f']
        body_p = np.vstack((points,bare[add]))
        body_faces = np.vstack((tri[groups['Skin']],weld[bf]))
        # Only the shoulder/arm surface participates in garment contact.
        region = body_p[body_faces].mean(1)
        arm_faces = body_faces[(abs(region[:,0])>.09)&(region[:,2]>.91)&(region[:,2]<1.365)]
        shirt_j,shirt_w = data['shirt_j'].copy(),data['shirt_w'].copy()
        fit_sleeves(shirt,shirt_j,shirt_w,Surface(body_p,arm_faces),
                    np.vstack((joints,data['bare_j'][add])),np.vstack((weights,data['bare_w'][add])))
        fit_pack(points,tri,groups,Surface(shirt,sf),joints,weights,shirt_j,shirt_w)
        for name in ('Woven_webbing','Webbing_edge','Bag_hardware'):
            face = tri[groups[name]]
            normal[groups[name]] = smooth_normals(points,face)[face]
        new_points = np.vstack((points,bare[add],shirt))
        new_j = np.vstack((joints,data['bare_j'][add],shirt_j))
        new_w = np.vstack((weights,data['bare_w'][add],shirt_w))
        keep = np.ones(len(tri),bool)
        # The shorts are worn under an untucked jersey. The covered external
        # cord would otherwise poke out through the front when the hips bend.
        retired = ('Oversized_tee','Tee_rib','Loose_shorts_white_drawstring')
        for name in retired:
            keep[groups[name]] = False
        # Cull the covered part of each upper arm, leaving an uninterrupted
        # overlap of skin inside the open cuff. Use the humerus axis rather
        # than world height so the two sleeve cuts follow the actual arms.
        def inside_sleeves(center):
            hidden = np.zeros(len(center),bool)
            for side in (-1,1):
                offset = center-np.array([side*.16,-.015,1.25])
                axis = unit(np.array([side*.151,-.005,-.169]))
                along = offset@axis
                radius = np.linalg.norm(offset-along[:,None]*axis,axis=1)
                hidden |= ((along>-.065)&(along<.102)&(radius<.106)
                           &(side*center[:,0]>.118)&(center[:,2]<1.32))
            return hidden
        skin_group = groups['Skin']
        keep[skin_group[inside_sleeves(points[tri[skin_group]].mean(1))]] = False
        bf = bf[~inside_sleeves(body_p[weld[bf]].mean(1))]
        remap = np.cumsum(keep)-1
        start = int(keep.sum())
        combined = np.vstack((tri[keep],weld[bf],sf+len(points)+add.sum()))
        new_uv = np.vstack((uvs[keep],data['bare_uv'][bf],data['shirt_uv'][sf]))
        norms = np.vstack((normal[keep],data['bare_n'][bf],smooth_normals(shirt,sf)[sf]))
        for name,indices in groups.items():
            subset = UsdGeom.Subset(prim.GetChild(name))
            mapped = remap[indices]
            if name=='Oversized_tee':
                mapped = np.arange(start+len(bf),len(combined))
            elif name=='Skin':
                mapped = np.r_[mapped[keep[indices]],np.arange(start,start+len(bf))]
            elif name in retired:
                stage.RemovePrim(subset.GetPath())
                stage.RemovePrim('/Character/_materials/'+name)
                continue
            subset.GetIndicesAttr().Set(Vt.IntArray.FromNumpy(mapped.astype('i')))
        # Retire the old garment's unused bind vertices and keep the sparse
        # face channels aligned to the remaining body vertices.
        active, inverse = np.unique(combined,return_inverse=True)
        mapping = np.full(len(new_points),-1,dtype=np.int32)
        mapping[active] = np.arange(len(active))
        for child in prim.GetChildren():
            if child.IsA(UsdSkel.BlendShape):
                shape = UsdSkel.BlendShape(child)
                target = mapping[np.asarray(shape.GetPointIndicesAttr().Get())]
                use = target>=0
                offsets = np.asarray(shape.GetOffsetsAttr().Get())
                shape.GetOffsetsAttr().Set(Vt.Vec3fArray.FromNumpy(offsets[use]))
                shape.GetPointIndicesAttr().Set(Vt.IntArray.FromNumpy(target[use]))
        new_points,new_j,new_w = new_points[active],new_j[active],new_w[active]
        combined = inverse.reshape(-1,3)
        mesh.GetPointsAttr().Set(Vt.Vec3fArray.FromNumpy(new_points.astype('f')))
        mesh.GetExtentAttr().Set(Vt.Vec3fArray.FromNumpy(np.array([new_points.min(0),new_points.max(0)],'f')))
        mesh.GetFaceVertexCountsAttr().Set(Vt.IntArray.FromNumpy(np.full(len(combined),3,'i')))
        mesh.GetFaceVertexIndicesAttr().Set(Vt.IntArray.FromNumpy(combined.astype('i').ravel()))
        mesh.GetNormalsAttr().Set(Vt.Vec3fArray.FromNumpy(norms.reshape(-1,3).astype('f')))
        st.Set(Vt.Vec2fArray.FromNumpy(new_uv.reshape(-1,2).astype('f')))
        jattr.Set(Vt.IntArray.FromNumpy(new_j.astype('i').ravel()))
        wattr.Set(Vt.FloatArray.FromNumpy(new_w.astype('f').ravel()))
        prim.SetCustomDataByKey('romaJersey79',True)
        mat = stage.GetPrimAtPath('/Character/_materials/Oversized_tee')
        color,detail = 'textures/roma_fitted_jersey.jpg','textures/roma_fitted_jersey_normal.jpg'
        bake_colour(root/color,root/detail,root/'textures/roma_shirt.jpg',textures,shirt,data['shirt_uv'],sf)
        mat.GetChild('Image_Texture').GetAttribute('inputs:file').Set(Sdf.AssetPath('./'+color))
        mat.GetChild('Image_Texture_001').GetAttribute('inputs:file').Set(Sdf.AssetPath('./'+detail))
        files = {Path(p.GetAttribute('inputs:file').Get().path).as_posix()
                 for p in stage.Traverse() if p.GetAttribute('inputs:file') and p.GetAttribute('inputs:file').Get()}
        stage.GetRootLayer().Export(str(root/'fitted.usdc'))
        with Sdf.ZipFileWriter.CreateNew(str(output)) as writer:
            writer.AddFile(str(root/'fitted.usdc'),layer)
            for name in sorted(files):
                writer.AddFile(str(root/name),name)


if __name__=='__main__':
    build(*map(Path,sys.argv[1:]))
