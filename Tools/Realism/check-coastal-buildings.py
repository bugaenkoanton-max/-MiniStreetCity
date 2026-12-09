"""Inspect the packaged city architecture and compare silhouettes across detail levels."""
from pathlib import Path
from struct import unpack
from zipfile import ZipFile, ZIP_STORED

import numpy as np
from PIL import Image, ImageDraw
from pxr import Usd, UsdGeom, UsdShade

root = Path(__file__).resolve().parents[2] / "MiniStreetCity"
file = root / "coastal-buildings.usdz"


def triangles(prim):
    assert prim.IsA(UsdGeom.Mesh), prim.GetPath()
    mesh = UsdGeom.Mesh(prim)
    points = np.asarray(mesh.GetPointsAttr().Get())
    indices = np.asarray(mesh.GetFaceVertexIndicesAttr().Get()).reshape(-1, 3)
    result = points[indices]
    normals = np.asarray(mesh.GetNormalsAttr().Get())
    cross = np.cross(result[:, 1] - result[:, 0], result[:, 2] - result[:, 0])
    assert np.min(np.sum(normals * cross, axis=1)) > 1e-8, prim.GetPath()
    uv = np.asarray(UsdGeom.PrimvarsAPI(prim).GetPrimvar("st").Get())
    assert uv.shape == (len(points), 2) and np.isfinite(uv).all()
    binding = UsdShade.MaterialBindingAPI(prim)
    partitions = []
    for subset in binding.GetMaterialBindSubsets():
        assert UsdShade.MaterialBindingAPI(subset).ComputeBoundMaterial()[0]
        partitions.extend(subset.GetIndicesAttr().Get())
    assert sorted(partitions) == list(range(len(result)))
    return result


def silhouette(faces, yaw, pitch):
    x, y, z = faces[:, :, 0], faces[:, :, 1], faces[:, :, 2]
    u = x * np.cos(yaw) + z * np.sin(yaw)
    depth = z * np.cos(yaw) - x * np.sin(yaw)
    v = y * np.cos(pitch) - depth * np.sin(pitch)
    pixels = np.stack([80 + 6 * u, 142 - 6 * v], axis=2).astype(int)
    canvas = Image.new("1", (160, 168))
    draw = ImageDraw.Draw(canvas)
    for tri in pixels:
        draw.polygon(list(map(tuple, tri.tolist())), fill=1)
    return np.asarray(canvas)


with ZipFile(file) as archive, file.open("rb") as stream:
    assert archive.testzip() is None
    for member in archive.infolist():
        stream.seek(member.header_offset + 26)
        name, extra = unpack("<HH", stream.read(4))
        assert member.compress_type == ZIP_STORED
        assert (member.header_offset + 30 + name + extra) % 64 == 0
        if member.filename in {"brick.jpg", "brick-normal.jpg", "concrete.jpg", "concrete-normal.jpg"}:
            assert archive.read(member) == (root / member.filename).read_bytes()

stage = Usd.Stage.Open(str(file))
assert UsdGeom.GetStageMetersPerUnit(stage) == 1 and UsdGeom.GetStageUpAxis(stage) == "Y"
for prim in stage.Traverse():
    if prim.IsA(UsdShade.Shader) and prim.GetAttribute("info:id").Get() == "UsdUVTexture":
        assert prim.GetAttribute("inputs:file").Get().resolvedPath
for kind in ("Arcade", "Hotel", "Works"):
    for storeys in (3, 4, 6):
        name = kind + str(storeys)
        prefix = "/City/" + name + "/" + name
        parts = [triangles(stage.GetPrimAtPath(prefix + "Section" + str(i))) for i in range(3)]
        near = np.concatenate(parts)
        far = triangles(stage.GetPrimAtPath(prefix + "Far"))
        eave = storeys * 3.2 - (.66 if kind == "Hotel" else 1.25)
        # Whole-storey sections meet at the same elevation without a gap.
        cuts = [eave * np.ceil(i * storeys / 3) / storeys for i in (1, 2)]
        for i, cut in enumerate(cuts):
            assert abs(parts[i][:, :, 1].max() - cut) < 0.001
            assert abs(parts[i + 1][:, :, 1].min() - cut) < 0.001
        for shape in [near, far]:
            assert abs(shape[:, :, 1].min()) < 1e-6
            assert abs(shape[:, :, [0, 2]]).max() <= 8.31
            assert shape[:, :, 1].max() <= storeys * 3.2 + 0.92
        assert len(far) < len(near) * .65
        overlap = []
        for yaw in np.arange(4) * np.pi / 4:
            for pitch in (.08, .58):
                a, b = (silhouette(shape, yaw, pitch) for shape in (near, far))
                overlap.append((a & b).sum() / (a | b).sum())
        assert min(overlap) > .96
        print(f"{name}: {len(near)} near / {len(far)} far triangles, minimum silhouette IoU {min(overlap):.4f}")
print(f"{file.stat().st_size:,} bytes")
