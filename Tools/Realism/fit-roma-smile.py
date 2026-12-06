"""Fit Roma's upper dentition and smile to the build-81 offline character.

Run with NumPy and OpenUSD. The two arguments are the original USDZ and a
separate output USDZ. Dimensions in the mesh's local bind space are metres.
"""
import argparse
from collections import defaultdict
from hashlib import sha256
from pathlib import Path
from tempfile import TemporaryDirectory
from zipfile import ZipFile

import numpy as np
from pxr import Sdf, Usd, UsdGeom, UsdSkel, Vt

from portrait_normals import update_normals


def smooth(start, end, value):
    t = np.clip((value - start) / (end - start), 0, 1)
    return t * t * (3 - 2 * t)


def islands(faces):
    neighbours = defaultdict(set)
    for a, b, c in faces:
        neighbours[a].update((b, c))
        neighbours[b].update((a, c))
        neighbours[c].update((a, b))
    unseen = set(neighbours)
    while unseen:
        first = unseen.pop()
        component = [first]
        for vertex in component:
            adjacent = neighbours[vertex] & unseen
            unseen.difference_update(adjacent)
            component.extend(adjacent)
        yield np.asarray(component)


def fit_teeth(mesh, points, faces):
    """Seat the upper crowns in the arch once for both rest and animation."""
    skel = UsdSkel.BindingAPI(mesh.GetPrim())
    ids = np.asarray(skel.GetJointIndicesPrimvar().Get()).reshape(len(points), -1)
    weights = np.asarray(skel.GetJointWeightsPrimvar().Get()).reshape(ids.shape)
    dominant = ids[np.arange(len(points)), weights.argmax(axis=1)]
    skeleton = skel.GetInheritedSkeleton()
    joints = [str(path).split('/')[-1] for path in skeleton.GetJointsAttr().Get()]
    head = joints.index('Head')
    for group in islands(faces):
        if not np.all(dominant[group] == head):
            continue
        tooth = points[group].copy()
        x, y, z = tooth.T.copy()
        if len(group) > 100:
            # Front gum sits in front of and below the top of the incisors.
            # Recede its scalloped margin and blend smoothly into the palate.
            front = 1 - smooth(-.127, -.105, y)
            gum_line = (1 - smooth(1.409, 1.417, z)) * front
            tooth[:, 1] += .0014 * gum_line
            tooth[:, 2] += .0021 * front + .0020 * gum_line
        else:
            # Rigid changes per crown retain its enamel normals, UVs and root
            # shape. The paired incisors have a small natural height difference.
            center = tooth.mean(axis=0)
            front = 1 - smooth(-.135, -.116, center[1])
            central = 1 - smooth(.005, .011, abs(center[0]))
            side = np.sign(center[0])
            tooth[:, 0] += .00017 * side * central
            tooth[:, 1] -= .00115 * front
            tooth[:, 2] += front * (.00185 + .00028 * side * central)
        points[group] = tooth


def fit_expression(mesh, points, skin):
    target = UsdSkel.BlendShape(mesh.GetPrim().GetChild('mouthSmile'))
    original_ids = np.asarray(target.GetPointIndicesAttr().Get())
    offsets = np.zeros_like(points)
    offsets[original_ids] = target.GetOffsetsAttr().Get()
    # Exclude vertices outside the oral region before computing the falloff.
    posed = points[skin] + offsets[skin]
    skin = skin[(np.abs(posed[:, 0]) < .055) & (posed[:, 1] < -.101) &
                (posed[:, 2] > 1.372) & (posed[:, 2] < 1.455)]
    previous = offsets[skin].copy()
    endpoint = points[skin] + offsets[skin]
    x, y, z = endpoint.T
    width = abs(x)
    # Follow the existing curved mouth opening from the central incisors to
    # the commissures. Taper in depth to leave the oral cavity and jaw alone.
    corner = smooth(0, .029, width)
    midline = 1.4038 + .0080 * corner
    above = smooth(-.0019, .0020, z - midline)
    lateral = 1 - smooth(.022, .042, width)
    depth = 1 - smooth(-.130, -.105, y)
    lips = np.exp(-((z - midline) / .0105) ** 2) * lateral * depth
    offsets[skin, 2] += lips * (.0019 * above - .0016 * (1 - above) - .0016 * corner)
    offsets[skin, 0] += .0036 * np.tanh(x / .012) * lips
    # Relax the upward pull in the fold between nose and cheek on smiling.
    fold = np.exp(-((width - .029) / .012) ** 2 - ((z - 1.423) / .012) ** 2)
    offsets[skin, 2] -= .0019 * depth * fold
    offsets[skin, 1] -= .0013 * depth * fold

    tiny = np.linalg.norm(offsets[skin] - previous, axis=1) < 1e-6
    offsets[skin[tiny]] = previous[tiny]
    active = np.flatnonzero(np.any(offsets.astype('f') != 0, axis=1)).astype('i')
    target.GetPointIndicesAttr().Set(Vt.IntArray.FromNumpy(active))
    target.GetOffsetsAttr().Set(Vt.Vec3fArray.FromNumpy(offsets[active].astype('f')))


def fit(source, output):
    if source.resolve() == output.resolve():
        raise ValueError('Choose an output path separate from the original')
    if sha256(source.read_bytes()).hexdigest() != 'e71cd11cb46df75147aa48e79bafd83bd0cd7e0a4a4e1a053462726720cf355f':
        raise ValueError('The fit is calibrated for Roma from build 81')
    with TemporaryDirectory() as tmp, ZipFile(source) as archive:
        work = Path(tmp)
        layer, *textures = archive.namelist()
        archive.extractall(work)
        stage = Usd.Stage.Open(str(work / layer))
        mesh, = [UsdGeom.Mesh(p) for p in stage.Traverse() if p.IsA(UsdGeom.Mesh)]
        points = np.array(mesh.GetPointsAttr().Get(), dtype=float)
        faces = np.asarray(mesh.GetFaceVertexIndicesAttr().Get()).reshape(-1, 3)
        groups = {g.GetPrim().GetName(): np.asarray(g.GetIndicesAttr().Get())
                  for g in UsdGeom.Subset.GetAllGeomSubsets(mesh)}
        skin = np.unique(faces[np.concatenate([groups[n] for n in ('Skin', 'Skin_details', 'Mouth')])])
        fit_expression(mesh, points, skin)
        neutral = points.copy()
        fit_teeth(mesh, points, faces[groups['Teeth']])
        update_normals(mesh, faces, neutral, points)
        mesh.GetPointsAttr().Set(Vt.Vec3fArray.FromNumpy(points.astype('f')))
        fitted = work / 'fitted.usdc'
        if not stage.GetRootLayer().Export(str(fitted)):
            raise RuntimeError('Failed to export the fitted character')
        with TemporaryDirectory(dir=output.parent) as temp_output:
            package = Path(temp_output) / 'roma.usdz'
            with Sdf.ZipFileWriter.CreateNew(str(package)) as writer:
                writer.AddFile(str(fitted), layer)
                for texture in textures:
                    writer.AddFile(str(work / texture), texture)
            package.replace(output)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path)
    parser.add_argument('output', type=Path)
    args = parser.parse_args()
    fit(args.source, args.output)
