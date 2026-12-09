"""Bake the game's original coastal architecture. Run with a folder of three CC0 roof maps (see ASSETS.md)."""
from collections import defaultdict
from pathlib import Path
from tempfile import TemporaryDirectory
import argparse
import math

import numpy as np
from PIL import Image
from pxr import Sdf, Usd, UsdGeom, UsdShade, Vt

ASSETS = Path(__file__).resolve().parents[2] / "MiniStreetCity"
NAMES = ("Arcade", "Hotel", "Works")
HALF = 8.0


class Mesh:
    """One indexed mesh per collapse section, with material subsets for RealityKit."""

    def __init__(self):
        self.points = []
        self.uvs = []
        self.lookup = {}
        self.faces = []
        self.normals = []
        self.groups = defaultdict(list)

    def face(self, material, vertices, up=None, uv=None):
        p = np.array(vertices, dtype=float)
        n = np.cross(p[1] - p[0], p[2] - p[0])
        norm = np.linalg.norm(n)
        if norm < 1e-8:
            return
        n /= norm
        if up is not None and np.dot(n, up) < 0:
            p, n = p[::-1], -n
            if uv is not None:
                uv = list(reversed(uv))
        if uv is None:
            axis = np.argmax(abs(n))
            axes = ((2, 1), (0, 2), (0, 1))[axis]
            uv = p[:, axes] / (3.0 if material == "WarmBrick" else 2.71)
        indices = []
        for pos, st in zip(p, uv):
            key = tuple(np.round(np.concatenate((pos, st)), 5))
            if key not in self.lookup:
                self.lookup[key] = len(self.points)
                self.points.append(pos)
                self.uvs.append(st)
            indices.append(self.lookup[key])
        for i in range(1, len(indices) - 1):
            a, b, c = indices[0], indices[i], indices[i + 1]
            if len({a, b, c}) == 3:
                self.groups[material].append(len(self.faces))
                self.faces.append((a, b, c))
                self.normals.append(n)

    def save(self, stage, path, materials):
        mesh = UsdGeom.Mesh.Define(stage, path)
        mesh.CreateSubdivisionSchemeAttr("none")
        mesh.CreatePointsAttr(Vt.Vec3fArray.FromNumpy(np.asarray(self.points, dtype="f")))
        mesh.CreateFaceVertexCountsAttr(Vt.IntArray.FromNumpy(np.full(len(self.faces), 3, "i")))
        mesh.CreateFaceVertexIndicesAttr(Vt.IntArray.FromNumpy(np.asarray(self.faces, dtype="i").ravel()))
        mesh.CreateNormalsAttr(Vt.Vec3fArray.FromNumpy(np.asarray(self.normals, dtype="f")))
        mesh.SetNormalsInterpolation("uniform")
        UsdGeom.PrimvarsAPI(mesh).CreatePrimvar("st", Sdf.ValueTypeNames.TexCoord2fArray, "vertex").Set(
            Vt.Vec2fArray.FromNumpy(np.asarray(self.uvs, dtype="f")))
        bindings = UsdShade.MaterialBindingAPI.Apply(mesh.GetPrim())
        for key, faces in self.groups.items():
            subset = bindings.CreateMaterialBindSubset(key, Vt.IntArray.FromNumpy(np.array(faces, "i")))
            UsdShade.MaterialBindingAPI.Apply(subset.GetPrim()).Bind(materials[key])
        bindings.SetMaterialBindSubsetsFamilyType(UsdGeom.Tokens.partition)


class Wall:
    def __init__(self, mesh, side):
        self.mesh, self.side = mesh, side

    def xyz(self, u, y, d):
        return ((u, y, -HALF-d), (HALF+d, y, u), (-u, y, HALF+d), (-HALF-d, y, -u))[self.side]

    def strip(self, m, points, d):
        self.mesh.face(m, [self.xyz(u, y, d) for u, y in points])

    def rect(self, m, x0, x1, y0, y1, d=0):
        if x1 > x0 and y1 > y0:
            self.strip(m, [(x0, y0), (x0, y1), (x1, y1), (x1, y0)], d)

    def reveal(self, points, near, back, material):
        for a, b in zip(points, points[1:] + points[:1]):
            self.mesh.face(material, [self.xyz(*a, near), self.xyz(*b, near),
                                      self.xyz(*b, back), self.xyz(*a, back)])

    def opening(self, x, width, bottom, top, cell, y0, y1, wall, kind, arch, door, far):
        left, right = x-width/2, x+width/2
        if far:
            # The distant elevation shares one wall. Its openings keep their full projected sizes.
            if arch:
                angles = np.linspace(math.pi, 0, 7)
                for pad, depth, material in [(0.10, 0.012, "Limestone"), (0, 0.024, "Glass")]:
                    arc = [(x + (width / 2 + pad) * math.cos(t),
                            top - width * .43 + (width * .43 + pad) * math.sin(t)) for t in angles]
                    self.strip(material, [(left - pad, bottom), *arc, (right + pad, bottom)], depth)
            else:
                loading_door = door and kind == "Works"
                self.rect("Metal" if loading_door else "Glass", left, right, bottom, top, .012)
                if loading_door:
                    self.rect("Glass", left + .15, right - .15, top - .66, top - .42, .024)
            return
        self.rect(wall, x-cell/2, left, y0, y1)
        self.rect(wall, right, x+cell/2, y0, y1)
        self.rect(wall, left, right, y0, bottom)
        self.rect(wall, left, right, top, y1)
        reveal = -0.52 if door or arch else -0.16
        spring = top - (width * 0.43 if arch else 0)
        if arch:
            steps = 16
            angles = np.linspace(math.pi, 0, steps + 1)
            curve = [(x+width/2*math.cos(t), spring+width*.43*math.sin(t)) for t in angles]
            # The spandrel and the stone arch share a curved edge, with an inset glass wall behind.
            for a, b in zip(curve, curve[1:]):
                if abs(a[1] - top) < 1e-6:
                    self.strip(wall, [a, (b[0], top), b], 0)
                elif abs(b[1] - top) < 1e-6:
                    self.strip(wall, [a, (a[0], top), b], 0)
                else:
                    self.strip(wall, [a, (a[0], top), (b[0], top), b], 0)
            rim = [(x+(width/2+.11)*math.cos(t), spring+(width*.43+.11)*math.sin(t)) for t in angles]
            for i, (a, b) in enumerate(zip(curve, curve[1:])):
                self.strip("Limestone", [a, rim[i], rim[i+1], b], .026)
            for jamb in (left-.055, right+.055):
                self.rect("Limestone", jamb-.055, jamb+.055, bottom, spring, .026)
            outline = [(left, bottom), *curve, (right, bottom)]
        else:
            outline = [(left, bottom), (left, top), (right, top), (right, bottom)]
        self.reveal(outline, 0, reveal, wall)
        if door and kind == "Works":
            self.strip("Metal", outline, reveal)
            for yy in np.arange(bottom+.13, top-.13, .19):
                # Two folds per slat catch the sun above a recessed loading threshold.
                for a, b, da, db in [(yy, yy+.035, .009, .032), (yy+.035, yy+.060, .032, .009)]:
                    self.mesh.face("Zinc", [self.xyz(left, a, reveal+da), self.xyz(left, b, reveal+db),
                                            self.xyz(right, b, reveal+db), self.xyz(right, a, reveal+da)])
            for j in range(4):
                xx = left+width*(j+.5)/4
                self.rect("Glass", xx-width*.092, xx+width*.092, top-.66, top-.42, reveal+.045)
            return
        self.strip("Glass", outline, reveal)
        if door:
            self.rect("Metal", left, right, bottom, bottom+.16, reveal+.018)
            for xx in (x-.13, x+.13):
                self.rect("Limestone", xx-.023, xx+.023, bottom+.72, bottom+1.15, reveal+.038)
        # Steel sash, narrow glazing bars and entry transom follow the actual opening.
        divisions = 4 if kind == "Works" else (3 if kind == "Hotel" else 2)
        for j in range(1, divisions):
            xx = left + width * j/divisions
            yy = (spring + width*.43*math.sqrt(max(0, 1-((xx-x)/(width/2))**2))) if arch else top
            self.rect("Metal", xx-.028, xx+.028, bottom, yy, reveal+.014)
        for fraction in ((.40, .77) if kind == "Works" else (.70,)):
            bar = bottom+(spring-bottom)*fraction
            self.rect("Metal", left, right, bar-.027, bar+.027, reveal+.017)
        if not door and not arch:
            self.ledge(left-.06, right+.06, bottom-.07, bottom, .12, "Limestone")

    def awning(self, center, width, top, far):
        # Fabric follows the barrel of a retractable hood above a recessed arcade bay.
        left = center-width*.5
        stripes = 6 if not far else 3
        segments = 5 if not far else 3

        def edge(u, t):
            return self.xyz(u, top-.38*(1-math.cos(t)), -.08+.38*math.sin(t))
        for i in range(stripes):
            a, b = left+width*i/stripes, left+width*(i+1)/stripes
            color = "Canvas" if i % 2 == 0 else "Limestone"
            for j in range(segments):
                t0, t1 = math.pi*.5*j/segments, math.pi*.5*(j+1)/segments
                self.mesh.face(color, [edge(a, t0), edge(b, t0), edge(b, t1), edge(a, t1)], (0, 1, 0))
            self.strip(color, [(a, top-.38), (b, top-.38), (b, top-.48),
                               ((a+b)/2, top-.53), (a, top-.48)], .30)

    def marquee(self, width, height, far):
        # Polished curved rim, projecting from the sheltered entrance on the main street.
        ts = np.linspace(math.pi, 0, 9 if far else 19)
        rim = [(width*.5*math.cos(t), -.20+.50*math.sin(t)) for t in ts]
        for low, high, mat in [(height-.16, height-.11, "Metal"), (height-.11, height+.035, "Limestone"),
                               (height+.035, height+.09, "Metal")]:
            for (u, d), (v, e) in zip(rim, rim[1:]):
                self.mesh.face(mat, [self.xyz(u, low, d), self.xyz(u, high, d),
                                     self.xyz(v, high, e), self.xyz(v, low, e)])
        for y, sign in [(height-.16, -1), (height+.09, 1)]:
            self.mesh.face("Metal", [self.xyz(u, y, d) for u, d in rim], (0, sign, 0))

    def ledge(self, left, right, low, high, depth, mat):
        self.rect(mat, left, right, low, high, depth)
        for y, up in [(low, (0, -1, 0)), (high, (0, 1, 0))]:
            self.mesh.face(mat, [self.xyz(left, y, 0), self.xyz(right, y, 0),
                                 self.xyz(right, y, depth), self.xyz(left, y, depth)], up)
        for x, sign in [(left, -1), (right, 1)]:
            u = np.asarray(self.xyz(sign, 0, 0))-self.xyz(0, 0, 0)
            self.mesh.face(mat, [self.xyz(x, low, 0), self.xyz(x, high, 0),
                                 self.xyz(x, high, depth), self.xyz(x, low, depth)], u)


def cap(mesh, y, material, downward=False):
    mesh.face(material, [(-8, y, -8), (-8, y, 8), (8, y, 8), (8, y, -8)], (0, -1 if downward else 1, 0))


def roof(mesh, kind, eave, far):
    if kind == "Arcade":
        ridge = eave + 1.94
        corners = [(-8, eave, -8), (8, eave, -8), (8, eave, 8), (-8, eave, 8)]
        west, east = (-3.8, ridge, 0), (3.8, ridge, 0)
        slopes = [[*corners[:2], east, west], [corners[1], corners[2], east],
                  [corners[2], corners[3], west, east], [corners[3], corners[0], west]]
        for side, face in enumerate(slopes):
            along = 0 if side % 2 == 0 else 2
            across = 2-along
            tex = [(p[along]/2.0, p[across]/2.0) for p in face]
            mesh.face("Terracotta", face, (0, 1, 0), tex)
        if not far:
            angles = np.linspace(0, math.pi, 9)
            for a, b in zip(angles, angles[1:]):
                def tile(x, t): return (x, ridge+.10*math.sin(t), .12*math.cos(t))
                mesh.face("ClayRidge", [tile(-3.85, a), tile(3.85, a),
                          tile(3.85, b), tile(-3.85, b)], (0, 1, 0))
    elif kind == "Works":
        for z0 in (-8., -8.+16/3, -8.+32/3):
            z1 = z0+16/3
            crest = z1-1.05
            profile = [(z0, eave), (crest, eave+1.83), (z1, eave)]
            for (za, ya), (zb, yb), mat in [(profile[0], profile[1], "Zinc"), (profile[1], profile[2], "Glass")]:
                mesh.face(mat, [(-8, ya, za), (8, ya, za), (8, yb, zb), (-8, yb, zb)], (0, 1, 0))
                if not far:
                    for x in range(-7, 8, 2):
                        mesh.face("Metal", [(x-.035, ya+.014, za), (x+.035, ya+.014, za),
                                            (x+.035, yb+.014, zb), (x-.035, yb+.014, zb)], (0, 1, 0))
            for x in (-8, 8):
                mesh.face("Ivory", [(x, y, z) for z, y in profile], (x, 0, 0))
    else:
        cap(mesh, eave, "Zinc")
        for x0 in (-4.2, 1.4):
            # Paired pitched roof lanterns over the stair hall.
            x1 = x0+2.8
            for x, other, ya, yb in [(x0, (x0+x1)/2, eave+.12, eave+.75),
                                     ((x0+x1)/2, x1, eave+.75, eave+.12)]:
                mesh.face("Glass", [(x, ya, -2.6), (x, ya, 2.6),
                          (other, yb, 2.6), (other, yb, -2.6)], (0, 1, 0))
                if not far:
                    for z in np.linspace(-2.55, 2.55, 7):
                        mesh.face("Metal", [(x, ya+.008, z-.026), (x, ya+.008, z+.026),
                                            (other, yb+.008, z+.026), (other, yb+.008, z-.026)], (0, 1, 0))
            for z in (-2.6, 2.6):
                mesh.face("Metal", [(x0, eave+.12, z), ((x0+x1)/2,
                          eave+.75, z), (x1, eave+.12, z)], (0, 0, z))
            for x in (x0, x1):
                mesh.face("Metal", [(x, eave, -2.6), (x, eave+.12, -2.6), (x, eave+.12, 2.6), (x, eave, 2.6)],
                          (-1 if x == x0 else 1, 0, 0))
            for z in (-2.6, 2.6):
                mesh.face("Metal", [(x0, eave, z), (x0, eave+.12, z),
                          (x1, eave+.12, z), (x1, eave, z)], (0, 0, z))
        # Stepped parapet with thin coping and a rear face visible from the helicopter.
        for side in range(4):
            w = Wall(mesh, side)
            steps = [(-8, -4.5, .42), (-4.5, -2.2, .86), (-2.2, 2.2, 1.4), (2.2, 4.5, .86), (4.5, 8, .42)]
            for i, (l, r, rise) in enumerate(steps):
                top = eave+rise
                w.rect("SeaGlass", l, r, eave, top)
                w.mesh.face("SeaGlass", [w.xyz(l, eave, -.16), w.xyz(r, eave, -.16),
                                         w.xyz(r, top, -.16), w.xyz(l, top, -.16)])
                w.mesh.face("Limestone", [w.xyz(l, top, 0), w.xyz(r, top, 0),
                                          w.xyz(r, top, -.16), w.xyz(l, top, -.16)], (0, 1, 0))
                for x, sign in [(l, -1), (r, 1)]:
                    if not 0 <= i+sign < len(steps):
                        continue
                    neighbour = steps[i+sign][2]
                    if rise <= neighbour:
                        continue
                    lower = eave + neighbour
                    w.mesh.face("SeaGlass", [w.xyz(x, lower, 0), w.xyz(x, top, 0),
                                             w.xyz(x, top, -.16), w.xyz(x, lower, -.16)],
                                np.asarray(w.xyz(sign, 0, 0))-w.xyz(0, 0, 0))


def building(kind, n, far):
    parts = [Mesh()] if far else [Mesh() for _ in range(3)]
    eave = n*3.2-(.66 if kind == "Hotel" else 1.25)
    wall = {"Arcade": "WarmBrick", "Hotel": "SeaGlass", "Works": "Ivory"}[kind]
    height = eave/n
    for k in range(n):
        band = k*3//n
        mesh = parts[0 if far else band]
        y = k*height
        if k == 0 or (not far and (k-1)*3//n != band):
            cap(mesh, y, "Zinc", True)
        if not far and k+1 < n and (k+1)*3//n != band:
            cap(mesh, y+height, "Zinc")
        for side in range(4):
            w = Wall(mesh, side)
            if far and k == 0:
                w.rect(wall, -8, 8, 0, eave)
            front = side == 0
            arch = kind == "Arcade" and k == 0 and side != 2
            bays = (5 if kind == "Hotel" and front else 3) if kind != "Arcade" else (5 if arch else 4)
            cell = 16/bays
            for j in range(bays):
                x = -8+(j+.5)*cell
                door = k == 0 and front and j == bays//2
                bottom = y+(0.04 if door or arch else (.48 if kind == "Works" else .54))
                width = cell*(.78 if kind == "Works" else (.76 if arch or kind == "Hotel" else .52))
                w.opening(x, width, bottom, y+height-.30, cell, y, y+height, wall, kind, arch, door, far)
                if front and arch and j != bays//2:
                    w.awning(x, width+.12, y+height-.20, far)
                if door and kind == "Hotel":
                    w.marquee(cell*1.55, y+height-.29, far)
                if kind == "Hotel" and k > 0 and not far:
                    w.ledge(x-width/2-.09, x+width/2+.09, y+height-.29, y+height-.19, .18, "Limestone")
            if kind == "Hotel":
                if far:
                    w.rect("Limestone", -8, 8, y+.13, y+.22, .025)
                else:
                    w.ledge(-8, 8, y+.13, y+.22, .135, "Limestone")
            if (kind == "Arcade" and k == 0) or k == n-1:
                w.ledge(-8, 8, y+height-.11, y+height, .11, "Limestone")
    roof(parts[-1], kind, eave, far)
    return parts


def materials(stage):
    # The facade colours and scans follow the existing three coastal palettes.
    specs = {
        "WarmBrick": ((1, .92, .8), .88, 0, "brick"),
        "SeaGlass": ((.75, .93, .91), .81, 0, "concrete"),
        "Ivory": ((1, .95, .84), .81, 0, "concrete"),
        "Limestone": ((.75, .66, .50), .77, 0, None),
        "Glass": ((.105, .215, .27), .21, .28, None),
        "Metal": ((.10, .14, .15), .42, .68, None),
        "Zinc": ((.28, .31, .30), .58, .56, None),
        "Terracotta": ((1, 1, 1), .84, 0, "clay"),
        "Canvas": ((.30, .095, .055), .93, 0, None),
        "ClayRidge": ((.37, .13, .07), .76, 0, None),
    }
    used = set()
    result = {}
    for name, (color, rough, metal, texture) in specs.items():
        path = "/City/Looks/"+name
        mat = UsdShade.Material.Define(stage, path)
        surf = UsdShade.Shader.Define(stage, path+"/Surface")
        surf.CreateIdAttr("UsdPreviewSurface")
        mat.CreateSurfaceOutput().ConnectToSource(surf.ConnectableAPI(), "surface")
        surf.CreateInput("diffuseColor", Sdf.ValueTypeNames.Color3f).Set(color)
        surf.CreateInput("roughness", Sdf.ValueTypeNames.Float).Set(rough)
        surf.CreateInput("metallic", Sdf.ValueTypeNames.Float).Set(metal)
        if texture:
            reader = UsdShade.Shader.Define(stage, path+"/UV")
            reader.CreateIdAttr("UsdPrimvarReader_float2")
            reader.CreateInput("varname", Sdf.ValueTypeNames.Token).Set("st")
            reader.CreateOutput("result", Sdf.ValueTypeNames.Float2)
            maps = [("diffuseColor", texture+".jpg"), ("normal", texture+"-normal.jpg")]
            if texture == "clay":
                maps.append(("roughness", "clay-roughness.jpg"))
            for chan, filename in maps:
                used.add(filename)
                tex = UsdShade.Shader.Define(stage, path+"/"+chan)
                tex.CreateIdAttr("UsdUVTexture")
                tex.CreateInput("file", Sdf.ValueTypeNames.Asset).Set(Sdf.AssetPath("./"+filename))
                tex.CreateInput("sourceColorSpace", Sdf.ValueTypeNames.Token).Set(
                    "sRGB" if chan == "diffuseColor" else "raw")
                tex.CreateInput("st", Sdf.ValueTypeNames.Float2).ConnectToSource(
                    reader.ConnectableAPI(), "result")
                for axis in ("wrapS", "wrapT"):
                    tex.CreateInput(axis, Sdf.ValueTypeNames.Token).Set("repeat")
                if chan == "normal":
                    tex.CreateInput("scale", Sdf.ValueTypeNames.Float4).Set((2, 2, 2, 1))
                    tex.CreateInput("bias", Sdf.ValueTypeNames.Float4).Set((-1, -1, -1, 0))
                elif chan == "diffuseColor":
                    tex.CreateInput("scale", Sdf.ValueTypeNames.Float4).Set((*color, 1))
                out = "r" if chan == "roughness" else "rgb"
                typ = Sdf.ValueTypeNames.Float if out == "r" else Sdf.ValueTypeNames.Float3
                tex.CreateOutput(out, typ)
                target = Sdf.ValueTypeNames.Normal3f if chan == "normal" else (
                    Sdf.ValueTypeNames.Color3f if chan == "diffuseColor" else typ)
                surf.CreateInput(chan, target).ConnectToSource(tex.ConnectableAPI(), out)
        result[name] = mat
    return result, used


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("roof_maps", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    with TemporaryDirectory() as tmp:
        folder = Path(tmp)
        for suffix, file, limit in [("Diffuse", "clay.jpg", 768), ("nor_gl", "clay-normal.jpg", 512), ("Rough", "clay-roughness.jpg", 256)]:
            im = Image.open(args.roof_maps/("clay-"+suffix+".jpg"))
            im.thumbnail((limit, limit), Image.Resampling.LANCZOS)
            im.save(folder/file, quality=89)
        stage = Usd.Stage.CreateNew(str(folder/"Architecture.usdc"))
        stage.SetDefaultPrim(UsdGeom.Xform.Define(stage, "/City").GetPrim())
        UsdGeom.SetStageUpAxis(stage, UsdGeom.Tokens.y)
        UsdGeom.SetStageMetersPerUnit(stage, 1)
        mats, used = materials(stage)
        for name in NAMES:
            for n in (3, 4, 6):
                key = name+str(n)
                path = "/City/"+key
                UsdGeom.Xform.Define(stage, path)
                for far in (False, True):
                    for i, part in enumerate(building(name, n, far)):
                        part.save(stage, path+"/"+key+("Far" if far else "Section"+str(i)), mats)
        stage.GetRootLayer().Save()
        with Sdf.ZipFileWriter.CreateNew(str(args.output)) as pack:
            pack.AddFile(str(folder/"Architecture.usdc"), "Architecture.usdc")
            for name in sorted(used):
                f = folder/name
                pack.AddFile(str(f if f.exists() else ASSETS/name), name)


if __name__ == "__main__":
    main()
