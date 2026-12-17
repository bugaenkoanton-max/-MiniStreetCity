"""Offline geometry and rig checks for the original street vehicle exports. Python standard library."""
import ast
import hashlib
import itertools
import math
from pathlib import Path
import re
import struct
import sys
from zipfile import ZIP_STORED, ZipFile


def value(block, attr):
    match = re.search(re.escape(attr) + r' = (\[[^\n]*?\]|\([^\n]*?\))', block)
    assert match, attr
    return ast.literal_eval(match.group(1))


def bounds(points):
    return [[f(p[i] for p in points) for i in range(3)] for f in (min, max)]


def mesh_geometry(block):
    points = value(block, 'point3f[] points')
    indices = value(block, 'int[] faceVertexIndices')
    counts = value(block, 'int[] faceVertexCounts')
    normals = value(block, 'normal3f[] normals')
    assert counts and set(counts) == {3} and len(indices) == len(counts) * 3
    assert 0 <= min(indices) <= max(indices) < len(points)
    assert len(normals) == len(indices)
    assert all(abs(math.hypot(*n) - 1) < .001 for n in normals)
    declared = value(block, 'float3[] extent')
    for expected, actual in zip(declared, bounds(points)):
        assert math.dist(expected, actual) < .00001
    for i, j, k in zip(*[iter(indices)] * 3):
        a, b, c = points[i], points[j], points[k]
        x, y, z = [b[n] - a[n] for n in range(3)]
        u, v, w = [c[n] - a[n] for n in range(3)]
        assert math.hypot(y*w-z*v, z*u-x*w, x*v-y*u) > 1e-12, (i, j, k)
    return points, len(counts), len(indices)


SPECS = {
    # Asset root, half-track, half-wheelbase, roll radius, height and rear-extent ranges.
    'g-class': ('GClass', .815, 1.04, .370, (1.60,1.75), (1.80,1.90)),
    'zhiguli': ('Zhiguli', .765, 1.045, .310, (1.33,1.42), (1.72,1.83)),
    'monster-jeep': ('MonsterJeep', 1.12, 1.15, .76, (2.48,2.53), (1.89,1.98)),
    'lada': ('Lada', .81, 1.045, .33, (1.33,1.44), (1.73,1.83)),
}


def inspect(path):
    root, track, axle_spacing, radius, height, rear = SPECS[path.stem]
    source = path.stem + '.usda'
    with path.open('rb') as stream, ZipFile(path) as z:
        assert z.testzip() is None and z.namelist()[0] == source
        for entry in z.infolist():
            stream.seek(entry.header_offset + 26)
            name_len, extra_len = struct.unpack('<HH', stream.read(4))
            assert (entry.header_offset + 30 + name_len + extra_len) % 64 == 0
            assert entry.compress_type == ZIP_STORED
        scene = z.read(source).decode()
        assert scene.startswith('#usda 1.0') and 'upAxis = "Y"' in scene and 'metersPerUnit = 1' in scene
        assert f'defaultPrim = "{root}"' in scene
        textures = re.findall(r'asset inputs:file = @([^@]+)@', scene)
        assert sorted(z.namelist()[1:]) == sorted(textures)
        for filename in textures:
            data = z.read(filename)
            assert data.startswith(b'\x89PNG\r\n\x1a\n')
            size = (256,64) if filename.endswith('plate.png') else (256,256)
            assert struct.unpack('>II', data[16:24]) == size
        assert len(textures) == 3

    jeep = path.stem == 'monster-jeep'
    parts = {}
    lengths = {}
    footprint_radius = 0.0
    part_bounds = {}
    whole = []
    triangles = mesh_count = 0
    materials = set(re.findall(r'def Material "(\w+)"', scene))
    for part in scene.split('def Xform "')[2:]:
        name = part.split('"', 1)[0]
        header, *meshes = part.split('def Mesh "')
        center = value(header, 'double3 xformOp:translate') if 'xformOp:translate' in header else (0,0,0)
        if name == 'glass' and not meshes:
            # The articulated glass parent contains four named child Xforms.
            continue
        assert name not in parts and meshes
        parts[name] = set()
        local = []
        for mesh in meshes:
            mat = re.search(rf'rel material:binding = </{root}/Looks/(\w+)>', mesh).group(1)
            assert mat in materials
            parts[name].add(mat)
            points, count, corners = mesh_geometry(mesh)
            if mat in {'enamel', 'tread', 'plate'}:
                uv = value(mesh, 'texCoord2f[] primvars:st')
                assert len(uv) == corners and all(math.isfinite(i) for xy in uv for i in xy)
                assert all(max(row[i] for row in uv) - min(row[i] for row in uv) > .01 for i in (0,1))
            local.extend(points)
            triangles += count
            mesh_count += 1
        reach = max(math.hypot(x + center[0], z + center[2]) for x, _, z in local)
        footprint_radius = max(footprint_radius, reach)
        part_bounds[name] = bounds(local)
        for p in part_bounds[name]:
            whole.append(tuple(a+b for a,b in zip(p,center)))
        if name.startswith('wheel_'):
            _, side, axle = name.split('_')
            target = ((-1,1)[int(side)]*track, radius, (-1,1)[int(axle)]*axle_spacing)
            assert math.dist(target, center) < .00001
            # Signed travel and front-wheel steering use the wheel-centred X axis.
            assert abs(max(math.hypot(y,z) for x,y,z in local) - radius) < .00001
            assert abs(min(p[1] for p in local) + center[1]) < .00001
            assert {'tread','sidewall','satin','graphite'} <= parts[name]
            if jeep:
                tire_low, tire_high = part_bounds[name]
                inner, outer = sorted((abs(tire_low[0]), abs(tire_high[0])))
                assert .38 < inner < .40 and .41 < outer < .43
            lengths[name] = len(local)
        if name.startswith('bumper_'):
            assert center[2] < -1.5 if name.endswith('front') else center[2] > 1.5
    expected_wheels = {f'wheel_{s}_{a}' for s,a in itertools.product(range(2), repeat=2)}
    assert set(lengths) == expected_wheels and len(set(lengths.values())) == 1
    panels = {'glass_front', 'glass_rear', 'glass_left', 'glass_right'}
    if panels & parts.keys():
        assert panels <= parts.keys() and 'glass' not in parts
        assert all(parts[name] == {'glazing'} for name in panels)
        assert part_bounds['glass_front'][1][2] < 0
        assert part_bounds['glass_rear'][0][2] > 0
        assert part_bounds['glass_left'][1][0] < 0
        assert part_bounds['glass_right'][0][0] > 0
        parts['glass'] = {'glazing'}
        part_bounds['glass'] = bounds([p for name in panels for p in part_bounds[name]])
    assert parts['carroserie'] == {'enamel'} and parts['glass'] == {'glazing'}
    assert {'daylight','reflector'} <= parts['white_light'] and 'ruby' in parts['red_light']
    assert 'plate' in parts['bumper_front']
    if path.stem == 'g-class':
        assert 'plate' in parts['bumper_rear']
        assert bounds(whole)[0][2] > -1.81
    elif jeep:
        assert 'plate' in parts['bumper_rear']
        assert parts['windshield_cracks'] == {'reflector'}
        assert parts['scuff_marks_left'] == parts['scuff_marks_right'] == {'stitch'}
        assert part_bounds['scuff_marks_left'][1][0] < 0
        assert part_bounds['scuff_marks_right'][0][0] > 0
        crack_lo, crack_hi = part_bounds['windshield_cracks']
        assert 1.81 < crack_lo[1] < crack_hi[1] < 2.32
        assert -.642 < crack_lo[2] < crack_hi[2] < -.417
        # The original oversized visual footprint extends beyond the circular collider.
        assert 2.20 < footprint_radius < 2.42
        assert part_bounds['trim'][0][1] > .52
        assert 'amber' in parts['trim'] and 'graphite' in parts['trim']
    else:
        assert 'plate' in parts['trim']  # Rear plate is attached to the boot lid.
        assert parts['windshield_cracks'] == {'reflector'}
        assert parts['scuff_marks_left'] == parts['scuff_marks_right'] == {'stitch'}
        glass_lo, glass_hi = part_bounds['glass']
        crack_lo, crack_hi = part_bounds['windshield_cracks']
        assert crack_lo[1] > glass_lo[1] and crack_hi[1] < glass_hi[1]
        assert -.80 < crack_lo[2] < crack_hi[2] < -.327
        left_lo, left_hi = part_bounds['scuff_marks_left']
        right_lo, right_hi = part_bounds['scuff_marks_right']
        min_side = .80 if path.stem == 'zhiguli' else .82
        assert left_lo[0] < -min_side and left_hi[0] < 0
        assert right_lo[0] > 0 and right_hi[0] > min_side
        assert -.55 < left_lo[2] < left_hi[2] < 0
        assert -.55 < right_lo[2] < right_hi[2] < 0
        assert 'ruby' in parts['bumper_rear']
        # GameCore uses GameState.carRadius for the Lada. Check every vertex in XZ.
        assert footprint_radius <= 1.85, footprint_radius
        print(f'Pristine {root} footprint: {footprint_radius:.4f} m within the 1.85 m collider')

    assert 'interior' in parts['cabin']
    low, high = bounds(whole)
    assert abs(low[1]) < 1e-5 and height[0] < high[1] < height[1]
    if path.stem == 'zhiguli':
        # Single driver-side mirror; passenger side terminates at the front/rear hubcaps.
        assert -.97 < low[0] < -.90 and .86 < high[0] < .93
    elif jeep:
        assert 1.53 < high[0] < 1.55 and -1.55 < low[0] < -1.53
    else:
        assert -1.0 < low[0] < -.90 and .90 < high[0] < 1.0
    assert low[2] < -1.65 and rear[0] < high[2] < rear[1]
    assert triangles <= 40000
    print(f'{mesh_count} mesh batches, {triangles} triangles, {len(materials)} PBR finishes, 3 embedded textures')
    print(f'Four wheel centres, ground contact, {radius:g} m roll radius and both bumper pivots passed')
    print('Paint, glass, lamps, cabin and rear/front assemblies passed')
    print('Bounds in metres:', low, high)
    print('SHA-256:', hashlib.sha256(path.read_bytes()).hexdigest())


if __name__ == '__main__':
    inspect(Path(sys.argv[1]))
