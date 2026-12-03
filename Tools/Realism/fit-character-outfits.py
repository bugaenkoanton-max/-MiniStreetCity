"""Finish the 0.8.15-era USDZs from the Ara exporter. Run with usd-core, numpy and Pillow.

python Tools/Realism/fit-character-outfits.py <original USDZ directory> <output directory>
The reference guided the cuts and colours. No photographic pixels are used.
"""
from pathlib import Path
import shutil
import sys
from tempfile import TemporaryDirectory
from zipfile import ZipFile

import numpy as np
from PIL import Image, ImageDraw
from pxr import Sdf, Usd, UsdGeom, UsdSkel, Vt


def smooth(low, high, x):
    t = np.clip((x - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


def shape(points, hat, band, center_y, height, name):
    p = points.copy()
    x, y, z = points.T
    # Keep the pelvis, lower body, neck, hands and forearms at their fitted positions.
    t = z / height
    ribcage = smooth(.49, .59, t) * (1 - smooth(.76, .85, t))
    waist = 1 - smooth(.60, .75, t)
    amount = ribcage * (1 - smooth(.18, .34, abs(x)))
    chest, belly = {'danya': (-.035, -.055), 'roma': (.095, .155), 'tolik': (.092, .025)}[name]
    volume = amount * (chest + (belly - chest) * waist)
    p[:, 0] += x * volume
    p[:, 1] += (y + .035) * volume * 1.10

    # The pattern is in mesh-local metres (Z up, -Y forward). Keep the inner band
    # registered to the head while shaping the soft crown and the free brim edge.
    x, y, z = points[hat].T
    y = y - center_y
    angle = np.arctan2(x, -y)
    front = np.cos(angle)
    edge = np.clip((band - z) / .019, 0, 1.18)
    crown = smooth(.008, .055, z - band)
    radius = np.hypot(x, y)
    reach, drop, tip, tilt = {
        'danya': (.006, .011, .004, .045),
        'roma': (.016, .024, .032, -.09),
        'tolik': (-.004, .013, -.003, .025),
    }[name]
    fold = np.sin(3 * angle + .5) + .45 * np.cos(5 * angle - 1.1)
    flare = reach * edge + .0027 * fold * crown
    p[hat, 0] += x / np.maximum(radius, .008) * flare
    p[hat, 1] += y / np.maximum(radius, .008) * flare
    p[hat, 2] += edge * (-drop + tip * front + .003 * fold) + x * tilt
    p[hat, 2] += crown * (.0045 * fold * smooth(.015, .064, radius) - .005)
    return p


def fabric(directory, colour_path, normal_path, name):
    # One small atlas replaces the existing hat maps. Lower band is the lining,
    # then the quilted brim, crown, and top. U wraps once around each pattern piece.
    size = 512
    y, x = np.mgrid[:size, :size]
    v = 1 - (y + .5) / size
    weave = np.sin(x * np.pi / 2) * np.cos(y * np.pi / 3)
    diagonal = np.cos(2 * np.pi * (x + 2*y) / 8)
    tone = np.array({'danya': (244, 207, 27), 'roma': (246, 199, 12),
                     'tolik': (242, 187, 15)}[name])
    rgb = np.empty((size, size, 3))
    rgb[:] = tone
    rgb[v < .095] = (35, 36, 40)
    rgb += (2.0 * weave + 1.5 * diagonal)[:, :, None]
    relief = .20 * weave + .14 * diagonal
    # Narrow paired highlights and grooves survive the first few mip levels.
    for row in np.linspace(.143, .417, 6):
        d = (v - row) * size
        groove = np.exp(-d*d / 2.6)
        thread = np.exp(-(d - 1.45)**2 / 1.5) * (.6 + .4 * np.cos(x * np.pi / 3)**2)
        rgb += (-31 * groove + 26 * thread)[:, :, None]
        relief += 1.3 * thread - groove
    # Shallow fabric folds settle above the band. Roma's upturned brim exposes
    # a wider section of the gathered crown. Soft, continuous normal gradients
    # carry these folds around the silhouette without another material pass.
    u = (x + .5) / size
    crown_mask = smooth(.46, .50, v) * (1 - smooth(.79, .84, v))
    folds = {'danya': .40, 'roma': 1.0, 'tolik': .32}[name]
    warp = .024 * np.cos(4 * np.pi * u) + .010 * np.sin(8 * np.pi * u)
    for row in (.51, .59, .73):
        d = (v - row - warp) / .016
        ridge = np.exp(-d*d)
        valley = np.exp(-(d + 1.2)**2)
        rgb += ((9 * ridge - 16 * valley) * folds * crown_mask)[:, :, None]
        relief += (6 * ridge - 4 * valley) * folds * crown_mask
    for u_seam in (.235, .765):
        line = np.exp(-((u - u_seam) * size / 1.3)**2) * crown_mask
        rgb -= line[:, :, None] * 18
        relief -= line * 1.4
    image = Image.fromarray(np.uint8(np.clip(rgb, 0, 255)))
    pen = ImageDraw.Draw(image)
    # Tiny original embroidered marks, matching the placement seen from the front.
    if name == 'danya':
        pen.rounded_rectangle((248, 162, 263, 187), radius=5, outline=(136, 102, 32), width=2)
        pen.arc((251, 170, 260, 181), 10, 160, fill=(94, 77, 37), width=2)
        for eye in (252, 258):
            pen.line((eye, 168, eye, 171), fill=(100, 80, 36), width=2)
    elif name == 'tolik':
        for i, col in enumerate(((221, 213, 155), (136, 122, 154), (245, 233, 175), (157, 55, 43))):
            pen.rounded_rectangle((244+i*6, 178-i%2*3, 248+i*6, 184-i%2*3), 1, fill=col)
    image.save(directory / colour_path)
    dy, dx = np.gradient(relief)
    n = np.stack((-dx * .22, dy * .22, np.ones_like(dx)), axis=-1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    Image.fromarray(np.uint8(np.rint((n + 1) * 127.5))).save(directory / normal_path)


def finish(layer, name):
    stage = Usd.Stage.Open(str(layer))
    mesh, = [UsdGeom.Mesh(p) for p in stage.Traverse() if p.IsA(UsdGeom.Mesh)]
    prim = mesh.GetPrim()
    assert not prim.GetCustomDataByKey('outfitFit77'), 'Expected the original exported character'
    def subset(label):
        return UsdGeom.Subset(prim.GetChild(label))
    def face_ids(label):
        return np.array(subset(label).GetIndicesAttr().Get())
    points = np.array(mesh.GetPointsAttr().Get(), dtype=np.float64)
    assert np.all(np.array(mesh.GetFaceVertexCountsAttr().Get()) == 3)
    tri = np.array(mesh.GetFaceVertexIndicesAttr().Get()).reshape(-1, 3)
    st = UsdGeom.PrimvarsAPI(prim).GetPrimvar('st')
    assert not st.IsIndexed() and st.GetInterpolation() == 'faceVarying'
    uv = np.array(st.Get()).reshape(-1, 3, 2)
    normals = np.array(mesh.GetNormalsAttr().Get()).reshape(-1, 3, 3)
    shell = face_ids('Yellow_bucket_hat')
    seam = face_ids('Bucket_hat_crown_seam')
    # Original accessory has six strips. The first two run from the hem to the headband.
    assert len(shell) == 6 * 96 and np.allclose(uv[shell[::2][:48], 0, 1], 0)
    brim = shell[:192]
    hat = np.unique(tri[np.r_[shell, seam]])
    seam_points = points[np.unique(tri[seam])]
    band = np.median(seam_points[:, 2]) - .0015
    center_y = (seam_points[:, 1].min() + seam_points[:, 1].max()) / 2
    height = points[np.unique(tri[face_ids('Skin')]), 2].max()
    def deform(p):
        return shape(p, hat, band, center_y, height, name)
    shaped = deform(points)
    # Correct authored smooth and split normals using the local deformation gradient.
    jac = np.stack([(deform(points + axis) - deform(points - axis)) / .00002
                    for axis in np.eye(3) * .00001], axis=-1)
    changed = np.any(shaped != points, axis=1)[tri]
    co = np.linalg.inv(jac).transpose(0, 2, 1)
    nn = np.einsum('nij,nj->ni', co[tri[changed]], normals[changed])
    normals[changed] = nn / np.maximum(np.linalg.norm(nn, axis=1, keepdims=True), 1e-8)

    uv[shell, :, 0] /= 7
    uv[shell, :, 1] = np.interp(uv[shell, :, 1], [0, .4, 1.06, 1.82], [.12, .44, .84, .985])
    uv[seam, :, 1] = .448
    # Back the free brim with a separate layer of triangles in the same skinned
    # material subset. A 1.5 mm hem joins both surfaces around the entire rim.
    used, rev = np.unique(tri[brim], return_inverse=True)
    inside = shaped[used].copy()
    inside[:, 2] -= .0015
    inner = rev.reshape(-1, 3) + len(points)
    hem = tri[shell[:96:2], :2]
    hem_inside = np.searchsorted(used, hem) + len(points)
    wall = np.vstack((np.c_[hem[:, 1], hem[:, 0], hem_inside[:, 0]],
                      np.c_[hem[:, 1], hem_inside[:, 0], hem_inside[:, 1]]))
    top = tri[shell[-96:][1::2], 2]
    cap = np.c_[np.repeat(top[0], len(top)-2), top[1:-1], top[2:]]
    all_pts = np.vstack((shaped, inside))
    def flat_normals(faces):
        a,b,c = all_pts[faces].transpose(1,0,2)
        n = np.cross(b-a, c-a)
        n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
        return np.repeat(n[:, None, :], 3, axis=1)
    new_tri = np.vstack((inner[:, ::-1], wall, cap))
    all_tri = np.vstack((tri, new_tri))
    lining_uv = uv[brim, ::-1].copy()
    lining_uv[:, :, 1] *= .16
    extra_uv = np.broadcast_to([.25, .125], (len(wall)+len(cap), 3, 2))
    mesh.GetFaceVertexCountsAttr().Set(Vt.IntArray.FromNumpy(np.full(len(all_tri), 3, np.int32)))
    mesh.GetFaceVertexIndicesAttr().Set(Vt.IntArray.FromNumpy(all_tri.astype(np.int32).ravel()))
    mesh.GetPointsAttr().Set(Vt.Vec3fArray.FromNumpy(all_pts.astype(np.float32)))
    mesh.GetExtentAttr().Set(Vt.Vec3fArray.FromNumpy(np.array([all_pts.min(0), all_pts.max(0)], np.float32)))
    st.Set(Vt.Vec2fArray.FromNumpy(np.vstack((uv, lining_uv, extra_uv)).reshape(-1,2).astype(np.float32)))
    nn = np.vstack((normals, -normals[brim, ::-1], flat_normals(wall), flat_normals(cap)))
    mesh.GetNormalsAttr().Set(Vt.Vec3fArray.FromNumpy(nn.reshape(-1,3).astype(np.float32)))
    subset('Yellow_bucket_hat').GetIndicesAttr().Set(Vt.IntArray.FromNumpy(
        np.r_[shell, np.arange(len(tri), len(all_tri))].astype(np.int32)))
    binding = UsdSkel.BindingAPI(prim)
    for pv, vt in ((binding.GetJointIndicesPrimvar(), Vt.IntArray),
                   (binding.GetJointWeightsPrimvar(), Vt.FloatArray)):
        assert not pv.IsIndexed()
        old = np.array(pv.Get()).reshape(len(points), pv.GetElementSize())
        pv.Set(vt.FromNumpy(np.vstack((old, old[used])).ravel()))

    mat = stage.GetPrimAtPath('/Character/_materials/Yellow_bucket_hat')
    paths = [mat.GetChild(key).GetAttribute('inputs:file').Get().path
             for key in ('Image_Texture', 'Image_Texture_001')]
    named_paths = [f'textures/{name}_panama.png', f'textures/{name}_panama_normal.png']
    rename = dict(zip(paths, named_paths))
    for p in stage.Traverse():
        a = p.GetAttribute('inputs:file')
        if a and a.Get().path in rename:
            assert p.GetParent().GetName() in ('Yellow_bucket_hat', 'Bucket_hat_crown_seam')
            a.Set(Sdf.AssetPath('./' + rename[a.Get().path]))
    fabric(layer.parent, *named_paths, name)
    prim.SetCustomDataByKey('outfitFit77', True)
    # Editing a crate in place retains obsolete buffers. Export a compact root
    # layer before packaging to keep the offline bundle small.
    compact = layer.with_name('outfit.usdc')
    assert stage.GetRootLayer().Export(str(compact))
    compact.replace(layer)
    return {str(Path(old)): new for old, new in rename.items()}


def package(source, output, name):
    with TemporaryDirectory() as temp:
        root = Path(temp)
        with ZipFile(source / (name + '.usdz')) as archive:
            archive.extractall(root)
            members = archive.namelist()
        rename = finish(root / members[0], name)
        with Sdf.ZipFileWriter.CreateNew(str(root / 'ready.usdz')) as writer:
            for member in members:
                member = rename.get(member, member)
                writer.AddFile(str(root / member), member)
        shutil.move(str(root / 'ready.usdz'), output / (name + '.usdz'))


if __name__ == '__main__':
    source, output = [Path(s).resolve() for s in sys.argv[1:]]
    output.mkdir(parents=True, exist_ok=True)
    for character in ('danya', 'roma', 'tolik'):
        package(source, output, character)
