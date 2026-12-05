"""Apply Roma's fitted lower-face mesh and expression to the 0.8.18 (79) USDZ.

Run with OpenUSD, NumPy and Pillow: python fit-roma-face.py path/to/roma.usdz output.usdz.
"""
from hashlib import sha256
from pathlib import Path
from tempfile import TemporaryDirectory
from zipfile import ZipFile
import sys

import numpy as np
from PIL import Image
from pxr import Sdf, Usd, UsdGeom, UsdSkel, Vt


def unit(vectors):
    return vectors / np.maximum(np.linalg.norm(vectors, axis=-1, keepdims=True), 1e-12)


def update_normals(mesh, triangles, old, fitted):
    # Transport the existing split normals through a per-vertex rotation. This
    # preserves tooth edges, the lip seam and UV splits outside the edited area.
    normals = np.array(mesh.GetNormalsAttr().Get()).reshape(-1, 3, 3)
    changed = np.any(old != fitted, axis=1)
    for subset in UsdGeom.Subset.GetAllGeomSubsets(mesh):
        face_ids = np.array(subset.GetIndicesAttr().Get())
        faces = triangles[face_ids]
        dirty = changed[faces]
        if not np.any(dirty):
            continue
        def area_normals(vertices):
            a, b, c = vertices[faces].transpose(1, 0, 2)
            sums = np.zeros_like(vertices)
            for corner in faces.T:
                np.add.at(sums, corner, np.cross(b-a, c-a))
            return unit(sums)
        # Rodrigues' shortest rotation between old and new surface normals.
        vertex = faces[dirty]
        a, b = area_normals(old)[vertex], area_normals(fitted)[vertex]
        axis = np.cross(a,b)
        cosine = np.sum(a*b, axis=1, keepdims=True)
        current = normals[face_ids]
        n = current[dirty]
        current[dirty] = unit(n + np.cross(axis,n) +
                              np.cross(axis,np.cross(axis,n))/np.maximum(1+cosine,1e-8))
        normals[face_ids] = current
    mesh.GetNormalsAttr().Set(Vt.Vec3fArray.FromNumpy(normals.reshape(-1,3).astype('f')))


def tune_enamel(path):
    # The source atlas stores baked grey shading on enamel and distinct red
    # gum islands. Retain the gums and alpha and compress the enamel contrast;
    # the existing roughness and scene lighting supply the changing highlights.
    image = Image.open(path).convert('RGBA')
    rgba = np.array(image)
    rgb = rgba[:,:,:3].astype(float)
    red, green, blue = rgb.transpose(2,0,1)
    enamel = (rgba[:,:,3]>0) & (red-green<34) & (red-blue<36) & (blue-red<32)
    luminance = rgb @ [.2126,.7152,.0722]
    ivory = np.clip(111+.61*luminance,0,241)
    balanced = np.stack((ivory,ivory*.971,ivory*.918),axis=2)
    rgba[:,:,:3][enamel] = np.rint(balanced[enamel]).astype('uint8')
    Image.fromarray(rgba).resize((512,512),Image.Resampling.LANCZOS).save(path)


def fit(source, output):
    if sha256(source.read_bytes()).hexdigest() != 'bbf41b00643de86df5de16262151e340b683c395371233281185b84cdb289bcb':
        raise ValueError('The portrait correspondence requires the original build-79 Roma mesh')
    if source.resolve() == output.resolve():
        raise ValueError('Use a separate output path')
    with TemporaryDirectory() as tmp, ZipFile(source) as archive:
        root = Path(tmp)
        layer, *textures = archive.namelist()
        archive.extractall(root)
        stage = Usd.Stage.Open(str(root/layer))
        mesh, = [UsdGeom.Mesh(p) for p in stage.Traverse() if p.IsA(UsdGeom.Mesh)]
        old = np.array(mesh.GetPointsAttr().Get(), dtype=float)
        points = old.copy()
        with np.load(Path(__file__).with_name('roma-portrait-source.npz')) as sculpt:
            ids = sculpt['ids']
            rest = sculpt['rest'].astype(float) * 1e-6
            expression = sculpt['smile'].astype(float) * 1e-6
        points[ids] += rest
        mesh.GetPointsAttr().Set(Vt.Vec3fArray.FromNumpy(points.astype('f')))
        mesh.GetExtentAttr().Set(Vt.Vec3fArray.FromNumpy(np.array([points.min(0),points.max(0)],'f')))
        faces = np.array(mesh.GetFaceVertexIndicesAttr().Get()).reshape(-1,3)
        update_normals(mesh,faces,old,points)

        smile = UsdSkel.BlendShape(mesh.GetPrim().GetChild('mouthSmile'))
        indices = np.array(smile.GetPointIndicesAttr().Get())
        deltas = np.zeros_like(old)
        deltas[indices] = np.asarray(smile.GetOffsetsAttr().Get())
        deltas[ids] = expression
        active = np.flatnonzero(np.any(deltas != 0, axis=1)).astype('i')
        smile.GetPointIndicesAttr().Set(Vt.IntArray.FromNumpy(active))
        smile.GetOffsetsAttr().Set(Vt.Vec3fArray.FromNumpy(deltas[active].astype('f')))
        animation, = [UsdSkel.Animation(p) for p in stage.Traverse() if p.IsA(UsdSkel.Animation)]
        weights = animation.GetBlendShapeWeightsAttr()
        index = list(animation.GetBlendShapesAttr().Get()).index('mouthSmile')
        # Retain the original timed pulses and their relative intensities in
        # different clips. The strongest pulse reaches the fitted smile pose.
        for time in weights.GetTimeSamples():
            sample = weights.Get(time)
            sample[index] = min(1.0, sample[index]/.17)
            weights.Set(sample, time)
        tooth_texture = stage.GetPrimAtPath('/Character/_materials/Teeth/Image_Texture')
        tune_enamel(root/tooth_texture.GetAttribute('inputs:file').Get().path)
        fitted = root/'portrait.usdc'
        if not stage.GetRootLayer().Export(str(fitted)):
            raise RuntimeError('Could not write the fitted character layer')
        # Replace the destination only after a complete package has been written.
        with TemporaryDirectory(dir=output.parent) as destination:
            package = Path(destination)/'roma.usdz'
            with Sdf.ZipFileWriter.CreateNew(str(package)) as writer:
                writer.AddFile(str(fitted), layer)
                for member in textures:
                    writer.AddFile(str(root/member), member)
            package.replace(output)


if __name__ == '__main__':
    fit(*map(Path, sys.argv[1:]))
