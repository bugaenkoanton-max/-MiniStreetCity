"""Transport authored split normals through local changes to a character mesh."""
import numpy as np
from pxr import UsdGeom, Vt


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
