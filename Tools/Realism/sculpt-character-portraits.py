"""Refit the three build-77 rigs using the private front reference. No photo inputs.

Usage: python sculpt-character-portraits.py <build-77-usdz-dir> <output-dir>
Dependencies: OpenUSD 26.11, numpy, scipy and Pillow with DejaVu Sans installed.
"""
from pathlib import Path
from tempfile import TemporaryDirectory
from zipfile import ZipFile
import shutil
import sys

import numpy as np
from scipy.spatial import cKDTree
from scipy.interpolate import PchipInterpolator
from pxr import Gf, Sdf, Usd, UsdGeom, UsdShade, UsdSkel, Vt
from character_jersey import paint_shirt


def unit(v):
    return v / np.maximum(np.linalg.norm(v,axis=-1,keepdims=True),1e-12)


def smooth(a,b,x):
    t=np.clip((x-a)/(b-a),0,1)
    return t*t*(3-2*t)


def bell(x,center,width):
    return np.exp(-((x-center)/width)**2)


class Portrait:
    def __init__(self, stage, name):
        self.mesh, = [UsdGeom.Mesh(p) for p in stage.Traverse() if p.IsA(UsdGeom.Mesh)]
        self.prim = self.mesh.GetPrim()
        self.stage = stage
        self.name = name
        assert self.prim.GetCustomDataByKey('outfitFit77') and not self.prim.GetCustomDataByKey('portrait78')
        self.p = np.array(self.mesh.GetPointsAttr().Get(), dtype=float)
        self.tri = np.array(self.mesh.GetFaceVertexIndicesAttr().Get()).reshape(-1,3)
        self.uv_attr = UsdGeom.PrimvarsAPI(self.prim).GetPrimvar('st')
        self.uv = np.array(self.uv_attr.Get()).reshape(-1,3,2)
        self.normals = np.array(self.mesh.GetNormalsAttr().Get()).reshape(-1,3,3)
        binding = UsdSkel.BindingAPI(self.prim)
        self.weights_attr = binding.GetJointWeightsPrimvar()
        self.joints_attr = binding.GetJointIndicesPrimvar()
        self.weights = np.array(self.weights_attr.Get()).reshape(-1,4)
        self.joints = np.array(self.joints_attr.Get()).reshape(-1,4)
        skel, = [UsdSkel.Skeleton(p) for p in stage.Traverse() if p.IsA(UsdSkel.Skeleton)]
        self.bones = {str(j).split('/')[-1]:i for i,j in enumerate(skel.GetJointsAttr().Get())}
        self.rest = np.array([list(t.ExtractTranslation()) for t in skel.GetBindTransformsAttr().Get()])
        self.parts = {s.GetPrim().GetName(): np.array(s.GetIndicesAttr().Get())
                      for s in UsdGeom.Subset.GetAllGeomSubsets(self.mesh)}
        self.height = self.p[self.vertices('Skin'),2].max()
        self.eye = self.rest[self.bones['LeftEye']]
        self.added = {}
        self.new_points = []
        self.new_weights = []
        self.new_joints = []
        self.new_uv = []
        self.new_normals = []
        self.new_tri = []

    def vertices(self, *parts):
        return np.unique(self.tri[np.concatenate([self.parts[p] for p in parts])])

    def deform(self):
        name=self.name
        face=self.vertices('Skin','Skin_details','Eyebrows','Eyelashes','Eyes','Mouth','Teeth','Tongue')
        hair=self.vertices('Hair')
        shirt=self.vertices('Oversized_tee','Tee_rib')
        bag=self.vertices('Backpack','Backpack_buckles') if 'Backpack' in self.parts else []
        smile=UsdSkel.BlendShape(self.prim.GetChild('mouthSmile'))
        indices=np.array(smile.GetPointIndicesAttr().Get())
        offsets=np.array(smile.GetOffsetsAttr().Get())
        neutral={'danya':.30,'roma':.65,'tolik':.48}[name]
        eye_z=self.eye[2]

        def morph(p):
            out=p.copy()
            # Signed offsets are in metres relative to the eyes. Both lips, teeth,
            # brows and lids follow the same local field as the underlying skin.
            x,y,z=p[face].T
            dz=z-eye_z
            front=smooth(.01,.11,-y)*smooth(-.136,-.099,dz)*(1-smooth(.012,.048,dz))
            cheeks=bell(dz,-.043,.033)*bell(abs(x),.048,.028)
            jaw=bell(dz,-.077,.032)
            nose=bell(dz,-.028,.019)*bell(x,0,.021)
            mouth=bell(dz,-.065,.018)*bell(x,0,.035)
            chin=bell(dz,-.099,.020)*bell(x,0,.044)
            cheek_width,jaw_width,nose_width,mouth_width,chin_lift={
                'danya':(.003,-.003,-.07,.09,.002),
                'roma':(.010,.003,.14,.10,.005),
                'tolik':(.006,.002,-.06,.08,.005),
            }[name]
            out[face,0]+= front*(np.tanh(x/.019)*(cheek_width*cheeks+jaw_width*jaw)
                                  + x*(nose_width*nose+mouth_width*mouth))
            out[face,1]+= front*((-.006 if name=='roma' else -.002)*cheeks
                                 + {'danya':-.0015,'roma':.003,'tolik':.001}[name]*nose)
            out[face,2]+= front*(chin_lift*chin + (.002 if name=='danya' else .004)*cheeks)
            # Move Roma's long opaque fringe off the lenses, keeping its roots under the hat.
            if name=='roma':
                fringe = smooth(.055,.135,-p[hair,1])*(1-smooth(eye_z-.007,eye_z+.047,p[hair,2]))
                out[hair,2]+=.032*fringe
                out[hair,1]+=.014*fringe
            # Sculpt the shirt relative to its own sleeve centreline. This lets
            # the shoulder slope and cuff follow the upper arm in animated poses.
            x,y,z=p[shirt].T
            level=z/self.height
            arm=self.rest[self.bones['LeftArm']]
            elbow=self.rest[self.bones['LeftForeArm']]
            q=np.column_stack((abs(x),y,z))
            axis=elbow-arm
            t=np.clip((q-arm)@axis/(axis@axis),-.26,1)
            sleeve=smooth(.144,.22,abs(x))*smooth(.65,.715,level)
            delta=(arm+t[:,None]*axis-q)*(.34*sleeve[:,None])
            body=1-sleeve
            taper=PchipInterpolator([.45,.51,.58,.64,.71,.80,.86],
                {'danya':[.84,.82,.82,.83,.89,.95,1],
                 'roma':[.84,.87,.95,.92,.84,.92,1],
                 'tolik':[.81,.84,.79,.83,.91,.92,1]}[name])(np.clip(level,.45,.86))
            band=1-smooth(.79,.855,level)
            angle=np.arctan2(x,-(y+.025))
            folds=(.004*np.sin(9*angle+level*13)+.0025*np.sin(15*angle-level*26)
                   +.002*np.sin(5*angle+level*53))*band
            # Pull the floating sides of the collar back onto the neck.
            collar = smooth(.807,.844,level) * (1-smooth(.077,.145,abs(x)))
            out[shirt,0]-=.27*x*collar
            out[shirt,1]-=.11*(y+.02)*collar
            out[shirt,2]+=.046*(1-smooth(.47,.61,level))
            out[shirt,0]+=np.sign(x)*delta[:,0]+body*(x*(taper-1)+np.sin(angle)*folds)
            out[shirt,1]+=delta[:,1]+body*((y+.025)*(taper-1)*.82-np.cos(angle)*folds)
            out[shirt,2]+=delta[:,2]-.027*smooth(.082,.22,abs(x))*smooth(.67,.78,level)
            # A shallow curved hem and compressed fabric ridges at the hips.
            out[shirt,2]+=body*band*(.006*np.cos(2*angle+.4)+.003*np.sin(5*angle))*bell(level,.50,.058)
            if len(bag):
                bx,by,bz=p[bag].T
                h=(bz/self.height-.60)/.23
                out[bag,0]*=.77+.13*np.sin(np.pi*np.clip(h,0,1))
                out[bag,1]=.065+(by-.065)*.77
                out[bag,2]+=.009*np.cos(bx*14)
            return out

        old=self.p.copy()
        self.p=morph(old)
        self.p[indices]+=neutral*offsets
        # Registered MakeHuman lip, jaw (including teeth), and lid offsets.
        with np.load(Path(__file__).with_name('character-expression-offsets.npz')) as expressions:
            face_ids=expressions[name+'_vertices']
            gain={'danya':.9,'roma':.31,'tolik':.24}[name]
            self.p[face_ids]+=expressions[name+'_delta'].astype(float)*(gain*1e-6)
        # Apply the same sculpt to expression endpoints, including blinks.
        for child in self.prim.GetChildren():
            if child.IsA(UsdSkel.BlendShape):
                shape=UsdSkel.BlendShape(child)
                ids=np.array(shape.GetPointIndicesAttr().Get())
                driven=old.copy()
                driven[ids]+=np.array(shape.GetOffsetsAttr().Get())
                delta=(morph(driven)[ids]-morph(old)[ids])
                if child.GetName()=='mouthSmile': delta*=1-neutral
                shape.GetOffsetsAttr().Set(Vt.Vec3fArray.FromNumpy(delta.astype('f')))
        # Apply local normal transforms and preserve authored hard edges. The smile
        # offsets are per-vertex, so recompute normals on the deformed facial skin.
        axis=np.eye(3)*.00001
        jac=np.stack([(morph(old+a)-morph(old-a))/.00002 for a in axis],axis=-1)
        changed=np.any(old!=self.p,axis=1)[self.tri]
        co=np.linalg.inv(jac).transpose(0,2,1)
        self.normals[changed]=unit(np.einsum('nij,nj->ni',co[self.tri[changed]],self.normals[changed]))
        fi=self.parts['Skin']
        f=self.tri[fi]
        a,b,c=self.p[f].transpose(1,0,2)
        acc=np.zeros_like(self.p)
        for corner in f.T: np.add.at(acc,corner,np.cross(b-a,c-a))
        active=np.linalg.norm(acc[f],axis=2)>1e-8
        active &= np.any(old[f]!=self.p[f],axis=2)
        original=self.normals[fi].copy()
        original[active]=unit(acc[f][active])
        self.normals[fi]=original

    def material(self,label,colour,metal=0,rough=.6,opacity=1):
        mat=UsdShade.Material.Define(self.stage,'/Character/_materials/'+label)
        shader=UsdShade.Shader.Define(self.stage,mat.GetPath().AppendChild('Surface'))
        shader.CreateIdAttr('UsdPreviewSurface')
        for key,value in [('metallic',metal),('roughness',rough),('opacity',opacity)]:
            shader.CreateInput(key,Sdf.ValueTypeNames.Float).Set(value)
        shader.CreateInput('diffuseColor',Sdf.ValueTypeNames.Color3f).Set(Gf.Vec3f(*colour))
        mat.CreateSurfaceOutput().ConnectToSource(shader.ConnectableAPI(),'surface')
        return mat

    def section(self,label,points,faces,*,head=False,uv=None):
        points=np.array(points,dtype=float)
        f=np.array(faces,dtype=int)
        base=len(self.p)+len(self.new_points)
        start=len(self.new_tri)
        self.new_points.extend(points)
        self.new_tri.extend(f+base)
        self.added.setdefault(label,[]).extend(range(start,start+len(f)))
        self.new_uv.extend(np.zeros((len(f),3,2)) if uv is None else uv[f])
        a,b,c=points[f].transpose(1,0,2)
        sums=np.zeros_like(points)
        for corner in f.T: np.add.at(sums,corner,np.cross(b-a,c-a))
        self.new_normals.extend(unit(sums)[f])
        if head:
            self.new_joints.extend([[self.bones['Head'],0,0,0]]*len(points))
            self.new_weights.extend([[1,0,0,0]]*len(points))
        else:
            # Transfer a barycentric blend from the closest shirt triangle. A
            # nearby sleeve can carry different bones from the panel under a strap.
            _, candidates=self.tree.query(points,k=12)
            tri=self.shirt_tri[candidates]
            a,b,c=self.p[tri].transpose(2,0,1,3)
            ab=b-a; ac=c-a; ap=points[:,None]-a
            def dot(u,v): return np.sum(u*v,axis=-1)
            aa=dot(ab,ab); bb=dot(ac,ac); abac=dot(ab,ac)
            denom=aa*bb-abac**2
            safe=np.maximum(denom,1e-16)
            u=(bb*dot(ap,ab)-abac*dot(ap,ac))/safe
            v=(aa*dot(ap,ac)-abac*dot(ap,ab))/safe
            bary=np.maximum(np.stack((1-u-v,u,v),axis=-1),0)
            bary/=bary.sum(axis=-1,keepdims=True)
            where=np.sum(self.p[tri]*bary[:,:,:,None],axis=2)
            take=np.argmin(np.linalg.norm(where-points[:,None],axis=2),axis=1)
            rows=np.arange(len(points))
            src=tri[rows,take]; mix=bary[rows,take]
            allw=np.zeros((len(points),len(self.bones)))
            for i in range(3):
                for j in range(4):
                    allw[rows,self.joints[src[:,i],j]]+=mix[:,i]*self.weights[src[:,i],j]
            inds=np.argsort(-allw,axis=1)[:,:4]
            ww=np.take_along_axis(allw,inds,axis=1)
            self.new_joints.extend(inds)
            self.new_weights.extend(ww/ww.sum(axis=1,keepdims=True))

    def pipe(self,label,path,radius,*,loop=False,head=False):
        path=np.asarray(path)
        rings=[]
        sides=5 if label=='Webbing_edge' else 8
        for i,pt in enumerate(path):
            before=path[(i-1)%len(path)] if loop or i else pt
            after=path[(i+1)%len(path)] if loop or i+1<len(path) else pt
            tangent=unit(after-before)
            ref=[0,1,0] if abs(tangent[1])<.92 else [0,0,1]
            u=unit(np.cross(tangent,ref)); v=np.cross(tangent,u)
            angles=np.arange(sides)*2*np.pi/sides
            rings.extend(pt+radius*(np.cos(angles)[:,None]*u+np.sin(angles)[:,None]*v))
        faces=[]
        for i in range(len(path) if loop else len(path)-1):
            for j in range(sides):
                a=i*sides+j; b=i*sides+(j+1)%sides
                c=((i+1)%len(path))*sides+j; d=((i+1)%len(path))*sides+(j+1)%sides
                faces.extend([(a,b,c),(b,d,c)])
        self.section(label,rings,faces,head=head)

    def eyewear(self):
        if self.name=='tolik':return
        sports=self.name=='roma'
        self.material('Eyeglass_frame',(.023,.016,.014) if not sports else (.012,.015,.019),.13,.27)
        self.material('Optical_lens',(.85,.063,.004) if sports else (.73,.83,.88),
                      .67 if sports else .06,.19 if sports else .08,1 if sports else .07)
        ex,ey,ez=self.eye
        a,b=(.029,.0165) if sports else (.027,.0175)
        for side in (-1,1):
            def optic(t,r=1):
                co,si=np.cos(t),np.sin(t)
                dx=a*np.sign(co)*abs(co)**.69*r
                dz=b*np.sign(si)*abs(si)**.71*r
                xx=side*(ex+.003)+dx
                yy=ey-.038 + (.025 if sports else .018)*(abs(xx)/.063)**2
                return np.array([xx,yy,dz+ez+.001+side*dx*(.11 if sports else .028)])
            theta=np.arange(40)*2*np.pi/40
            self.pipe('Eyeglass_frame',[optic(t) for t in theta],.0028 if sports else .00165,loop=True,head=True)
            lens=[optic(0,0)]
            faces=[]
            for ring in range(1,4):
                for i,t in enumerate(theta):
                    point=optic(t,ring/3)
                    point[1]+=.0007-.003*(1-(ring/3)**2)
                    lens.append(point)
                    a0=1+(ring-1)*40+i; a1=1+(ring-1)*40+(i+1)%40
                    if ring==1: faces.append((0,a0,a1))
                    else: faces.extend([(a0-40,a0,a1),(a0-40,a1,a1-40)])
            self.section('Optical_lens',lens,faces,head=True)
            hinge=optic(0 if side>0 else np.pi)
            path=[hinge, [side*.066,ey-.011,ez+.006],[side*.069,ey+.028,ez+.005],
                  [side*.072,ey+.059,ez+.002],[side*.073,ey+.076,ez-.008],
                  [side*.071,ey+.079,ez-.015]]
            self.pipe('Eyeglass_frame',path,.003 if sports else .0019,head=True)
        path=[[x,ey-.038-.002*(1-(x/.008)**2),ez+.004+.003*(1-(x/.008)**2)] for x in np.linspace(-.009,.009,9)]
        self.pipe('Eyeglass_frame',path,.0028 if sports else .0016,head=True)

    def clothing(self, directory):
        # A continuous cylindrical chart keeps the back clean and wraps the side
        # inserts across Tolik's sleeves. Unwrap seam-crossing triangles locally.
        fi=self.parts['Oversized_tee']
        vs=self.p[self.tri[fi]]
        u=np.arctan2(vs[:,:,0],-(vs[:,:,1]+.025))/(2*np.pi)+.5
        u=np.where((np.ptp(u,axis=1)>.5)[:,None] & (u<.5),u+1,u)
        z0,z1=vs[:,:,2].min(),vs[:,:,2].max()
        self.uv[fi]=np.stack((u,(vs[:,:,2]-z0)/(z1-z0)),axis=-1)
        base=f'textures/{self.name}_shirt.jpg'
        paint_shirt(self.name,directory/base)
        material=self.stage.GetPrimAtPath('/Character/_materials/Oversized_tee')
        material.GetChild('Image_Texture').GetAttribute('inputs:file').Set(Sdf.AssetPath('./'+base))
        self.shirt_tri=self.tri[fi]
        self.tree=cKDTree(self.p[self.shirt_tri].mean(axis=1))
        self.material('Woven_webbing',(.024,.030,.038) if self.name=='danya' else (.018,.019,.019),0,.9)
        self.material('Webbing_edge',(.046,.049,.048),0,.94)
        self.material('Bag_hardware',(.085,.09,.088),.6,.32)

        class Surface:
            def __init__(self,triangles):
                self.a,b,c=triangles.transpose(1,0,2)
                self.e1=b-self.a
                self.e2=c-self.a
            def hit(self,origin,direction,near=None):
                o=np.asarray(origin)
                d=unit(np.asarray(direction))
                cross=np.cross(d,self.e2)
                det=(self.e1*cross).sum(axis=1)
                inv=np.divide(1,det,out=np.zeros_like(det),where=abs(det)>1e-10)
                rel=o-self.a
                u=(rel*cross).sum(axis=1)*inv
                q=np.cross(rel,self.e1)
                v=(q@d)*inv
                t=(self.e2*q).sum(axis=1)*inv
                hits=(abs(det)>1e-10)&(u>=-1e-6)&(v>=-1e-6)&(u+v<=1.00001)&(t>0)
                if not hits.any():
                    raise ValueError(f'Missing garment intersection at {origin} in direction {direction}')
                ts=t[hits]
                distance=ts.min() if near is None else ts[np.argmin(abs(ts-near))]
                return o+d*distance

        shell=Surface(vs)
        h=self.height
        sling=self.name=='tolik'
        for side in ((1,) if sling else (-1,1)):
            xx=side*(.108 if not sling else .10)
            center=[xx,-.025,.801*h]
            directions=[]; path=[]
            for t in np.linspace(-.49,np.pi-.17,29):
                d=np.array([0,np.cos(t),np.sin(t)])
                directions.append(d)
                path.append(shell.hit(center,d))
            front=path[-1]
            start=np.arctan2(front[0],-(front[1]+.025))
            # Trace the strap around the sides at rib height, down to the lower pack.
            # The crossbody strap takes the opposite hip and returns up the back.
            dest=-2.55 if sling else side*2.28
            end_z=(.555 if sling else .617)*h
            for t in np.linspace(0,1,50)[1:]:
                zz=front[2]+(end_z-front[2])*t
                if sling and t < .68:
                    # The webbing crosses the chest directly from the shoulder.
                    fx=front[0] + (-.122-front[0])*t/.68
                    d=np.array([0,-1,0])
                    pt=shell.hit([fx,-.025,zz],d)
                    start=np.arctan2(pt[0],-(pt[1]+.025))
                elif sling:
                    a=start+(dest-start)*(t-.68)/.32
                    d=np.array([np.sin(a),-np.cos(a),0])
                    pt=shell.hit([0,-.025,zz],d)
                else:
                    a=start+(dest-start)*(.09*t+.91*t**3.4)
                    d=np.array([np.sin(a),-np.cos(a),0])
                    pt=shell.hit([0,-.025,zz],d)
                path.append(pt)
                directions.append(d)
            if sling:
                back=path[0]
                stop=np.arctan2(back[0],-(back[1]+.025))-2*np.pi
                for t in np.linspace(0,1,46)[1:]:
                    a=dest+(stop-dest)*t
                    zz=.555*h+(back[2]-.555*h)*t
                    d=np.array([np.sin(a),-np.cos(a),0])
                    path.append(shell.hit([0,-.025,zz],d))
                    directions.append(d)
            path=np.array(path); dirs=np.array(directions)
            for _ in range(4):
                path[1:-1]=(path[:-2]+2*path[1:-1]+path[2:])*.25
                dirs[1:-1]=unit(dirs[:-2]+2*dirs[1:-1]+dirs[2:])
            tangent=unit(np.gradient(path,axis=0))
            lateral=unit(np.cross(tangent,dirs))
            normal=unit(np.cross(lateral,tangent))
            # Re-project both hems independently so the edges contact the shirt over
            # its curved shoulder. Separate edging reads as sewn webbing up close.
            widths=np.linspace(.019,.013,len(path)) if not sling else np.full(len(path),.014)
            edges=[]
            for sign in (-1,1):
                edge=[]
                for q,l,n,d,width in zip(path,lateral,normal,dirs,widths):
                    mid=q+sign*l*width
                    try: surface=shell.hit(mid-.035*d,d,near=.035)
                    except ValueError: surface=mid
                    edge.append(surface+.006*n)
                edges.append(np.array(edge))
            centerline=[]
            for q,d,n in zip(path,dirs,normal):
                try: surface=shell.hit(q-.035*d,d,near=.035)
                except ValueError: surface=q
                centerline.append(surface+.010*n)
            middle=np.array(centerline)
            rings=np.stack((edges[0],middle,edges[1],edges[1]-.002*normal,
                            middle-.002*normal,edges[0]-.002*normal),axis=1)
            fs=[]
            for i in range(len(path)-1):
                for j in range(6):
                    a=i*6+j; b=i*6+(j+1)%6
                    fs.extend([(a,a+6,b),(b,a+6,b+6)])
            face=np.array(fs); pts=rings.reshape(-1,3)
            a,b,c=pts[face[0]]
            if np.dot(np.cross(b-a,c-a),normal[0])<0: face=face[:,::-1]
            self.section('Woven_webbing',pts,face)
            for edge in edges:
                ids=np.unique(np.r_[np.arange(0,len(edge),2),len(edge)-1])
                self.pipe('Webbing_edge',edge[ids],.00085)
            # Strap ladder-lock with a middle bar, fitted to the actual band.
            i=46 if sling else 51
            mid=middle[i]+.0018*normal[i]
            l=lateral[i]*(widths[i]+.0017);t=tangent[i]*.008
            self.pipe('Bag_hardware',[mid-l-t,mid+l-t,mid+l+t,mid-l+t],.002,loop=True)
            self.pipe('Bag_hardware',[mid-l,mid+l],.0015)

        if not sling:
            # Raised zip tape follows the curved outer pocket rather than a flat decal.
            sack=Surface(self.p[self.tri[self.parts['Backpack']]])
            path=[]
            for t in np.linspace(-1,1,31):
                origin=[.090*t,.52,h*.684-.018*t*t]
                path.append(sack.hit(origin,[0,-1,0])+[0,.0017,0])
            self.pipe('Webbing_edge',path,.003)
            q=path[23]
            self.pipe('Bag_hardware',[q,q+[.002,.004,-.008],q+[.003,.005,-.018]],.0021)

    def save(self, directory):
        old_count = len(self.tri)
        assert len(self.new_tri) == len(self.new_uv) == len(self.new_normals)
        assert len(self.new_points) == len(self.new_joints) == len(self.new_weights)
        assert np.isfinite(self.new_points).all() and np.isfinite(self.new_normals).all()
        assert np.allclose(np.sum(self.new_weights, axis=1), 1, atol=1e-5)
        # Retire only the old strap surface. Its vertex indices remain valid for
        # the sparse facial blendshape channels exported by Blender.
        keep=np.ones(old_count,dtype=bool)
        keep[self.parts.get('Backpack_straps',[])]=False
        remap=np.cumsum(keep)-1
        tri=np.vstack((self.tri[keep],self.new_tri)).astype(np.int32)
        pts=np.vstack((self.p,self.new_points)).astype('f')
        norms=np.vstack((self.normals[keep],self.new_normals)).astype('f')
        uv=np.vstack((self.uv[keep],self.new_uv)).astype('f')
        for label,idx in self.parts.items():
            sub=UsdGeom.Subset(self.prim.GetChild(label))
            if label=='Backpack_straps':
                self.stage.RemovePrim(sub.GetPath())
            else: sub.GetIndicesAttr().Set(Vt.IntArray.FromNumpy(remap[idx].astype(np.int32)))
        for label,idx in self.added.items():
            subset=UsdGeom.Subset.CreateGeomSubset(self.mesh,label,UsdGeom.Tokens.face,
                Vt.IntArray.FromNumpy((np.array(idx)+keep.sum()).astype(np.int32)),familyName='materialBind')
            mat=UsdShade.Material.Get(self.stage,'/Character/_materials/'+label)
            UsdShade.MaterialBindingAPI.Apply(subset.GetPrim()).Bind(mat)
        self.mesh.GetPointsAttr().Set(Vt.Vec3fArray.FromNumpy(pts))
        self.mesh.GetExtentAttr().Set(Vt.Vec3fArray.FromNumpy(np.array([pts.min(0),pts.max(0)])))
        self.mesh.GetFaceVertexCountsAttr().Set(Vt.IntArray.FromNumpy(np.full(len(tri),3,np.int32)))
        self.mesh.GetFaceVertexIndicesAttr().Set(Vt.IntArray.FromNumpy(tri.ravel()))
        self.mesh.GetNormalsAttr().Set(Vt.Vec3fArray.FromNumpy(norms.reshape(-1,3)))
        self.uv_attr.Set(Vt.Vec2fArray.FromNumpy(uv.reshape(-1,2)))
        self.weights_attr.Set(Vt.FloatArray.FromNumpy(np.vstack((self.weights,self.new_weights)).astype('f').ravel()))
        self.joints_attr.Set(Vt.IntArray.FromNumpy(np.vstack((self.joints,self.new_joints)).astype(np.int32).ravel()))
        self.prim.SetCustomDataByKey('portrait78',True)
        compact=directory/'portrait.usdc'
        assert self.stage.GetRootLayer().Export(str(compact))
        return compact


def build(source,output,name):
    with TemporaryDirectory() as temp:
        root=Path(temp)
        with ZipFile(source/(name+'.usdz')) as src:
            members=src.namelist()
            src.extractall(root)
        stage=Usd.Stage.Open(str(root/members[0]))
        portrait=Portrait(stage,name)
        portrait.deform()
        portrait.clothing(root)
        portrait.eyewear()
        portrait.save(root).replace(root/members[0])
        used={Path(p.GetAttribute('inputs:file').Get().path).as_posix() for p in stage.Traverse()
              if p.GetAttribute('inputs:file') and p.GetAttribute('inputs:file').Get()}
        with Sdf.ZipFileWriter.CreateNew(str(root/'game.usdz')) as writer:
            for member in [members[0]]+sorted(used):
                writer.AddFile(str(root/member),member)
        shutil.move(str(root/'game.usdz'),output/(name+'.usdz'))


if __name__=='__main__':
    source,output=map(Path,sys.argv[1:])
    if source.resolve() == output.resolve():
        raise ValueError('Use separate build-77 input and portrait output directories')
    output.mkdir(parents=True,exist_ok=True)
    for name in ('danya','roma','tolik'):
        build(source,output,name)
