"""Build the original CC0 monster jeep USDZ with Blender 4.3 and Pillow."""
from math import cos, pi, sin
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from street_mesh import DEFAULT_FINISHES, StreetMesh

origins = {
    f'wheel_{s}_{a}': (x, .76, z)
    for s, x in enumerate((-1.12, 1.12))
    for a, z in enumerate((-1.15, 1.15))
}
origins.update(bumper_front=(0, 1.27, -1.77), bumper_rear=(0, 1.29, 1.77))
finishes = dict(DEFAULT_FINISHES)
finishes['enamel'] = ('b76030', .28, .34, 1, 'enamel')
finishes['interior'] = ('3a3935', .02, .77, 1, None)
finishes['glazing'] = ('567d8a', .05, .15, .22, None)
mesh = StreetMesh('MonsterJeep', origins, finishes)
box, tube, disk = mesh.box, mesh.tube, mesh.disk
x_axis, y_axis, z_axis = (1, 0, 0), (0, 1, 0), (0, 0, 1)

# The nose is -Z. All panelwork over the axles clears the full tire radius.
box((0, 1.22, 0), (1.79, .21, .86), 'enamel', .04)
box((0, 1.61, .01), (1.80, .16, 3.53), 'enamel', .043)
box((0, 1.76, -1.23), (1.48, .14, 1.02), 'enamel', .05)
box((0, 1.84, -1.12), (.67, .06, .60), 'enamel', .023)
box((0, 1.79, 1.26), (1.51, .12, .77), 'cladding', .018)
box((0, 1.83, 1.69), (1.74, .30, .10), 'enamel', .026)
for side in (-1, 1):
    x = side * .887
    box((x, 1.49, -.03), (.083, .43, .80), 'enamel', .027)
    for z in (-1.15, 1.15):
        # Flared crowns with hollow wheel openings and bolt-on guard edges.
        mesh.extrude([(side*.80,1.57,z-.66), (side*1.37,1.57,z-.54),
                      (side*1.42,1.57,z-.39), (side*1.42,1.57,z+.39),
                      (side*1.31,1.57,z+.60), (side*.80,1.57,z+.68)],
                     (0,.095,0), 'cladding', .023)
        for dz in (-.42, -.18, .18, .42):
            disk((side*1.32,1.673,z+dz), y_axis, .017, .01, 'satin', 10)
    box((side*.82, 1.84, 1.24), (.13,.20,.81), 'enamel', .028)
    box((side*.936, 1.565, .27), (.035,.035,.16), 'graphite', .008)
    box((side*.79, 1.09, 0), (.15,.10,.71), 'cladding', .017)
    tube([(side*.31, .92,-1.68), (side*.38, .98,0), (side*.32,.93,1.69)], .067, 'graphite')
    tube([(side*.39,.93,.04), (side*.64,.78,1.15)], .05, 'cladding')
    tube([(side*.39,.93,-.04), (side*.64,.78,-1.15)], .05, 'cladding')
    for z in (-1.15, 1.15):
        low = (side*.66, .78, z)
        high = (side*.49, 1.53, z + (.13 if z < 0 else -.13))
        tube([low, high], .033, 'satin')
        disk((side*.575, 1.13, z), y_axis, .106, .034, 'graphite', 20)
        coil = []
        for i in range(65):
            t = i / 64
            x0, y0, z0 = [a + t*(b-a) for a,b in zip(low,high)]
            angle = 2*pi*6*t
            coil.append((x0+.087*cos(angle), y0, z0+.087*sin(angle)))
        tube(coil, .017, 'amber', 6)

for z in (-1.15, 1.15):
    disk((0,.76,z), x_axis, .082, 1.64, 'graphite', 20)
    disk((0,.76,z), x_axis, .199, .31, 'cladding', 24)
    disk((0,.76,z+(.14 if z < 0 else -.14)), z_axis, .13,.075,'graphite',24)
tube([(0,.78,-1.15),(0,1.00,0),(0,.78,1.15)], .059, 'satin')
box((0,.82,0),(.65,.15,.55),'cladding',.04)

# Separate rollover frame and thin sheet glazing leave the seats visible.
def glass(corners):
    mesh.group = 'glass'
    mesh.component(corners, [(0,1,2,3)], 'glazing')
    mesh.group = 'trim'

for side in (-1,1):
    sill = side*.81
    roof = side*.70
    tube([(sill,1.69,-.69),(roof,2.36,-.40),(roof,2.36,.66),
          (sill,1.69,.83)], .037,'graphite')
    tube([(sill,1.71,.40),(roof,2.34,.42)], .03,'graphite')
    glass([(sill,1.81,-.637),(roof,2.31,-.419),
           (roof,2.31,.388),(sill,1.81,.372)])
    glass([(sill,1.81,.435),(roof,2.31,.452),
           (roof,2.31,.667),(sill,1.81,.793)])
    tube([(side*.77,1.98,-.52),(side*.985,1.98,-.57)], .021,'cladding')
    box((side*.99,1.98,-.56),(.21,.12,.12),'cladding',.026)
    box((side*.99,1.98,-.496),(.15,.077,.013),'reflector',.006)
    # Hooks and optical elements use independent metal and lens materials.
    mesh.group = 'white_light'
    disk((side*.60,1.68,-1.763),z_axis,.108,.067,'reflector')
    disk((side*.60,1.68,-1.803),z_axis,.080,.026,'daylight')
    box((side*.77,1.59,-1.784),(.087,.038,.029),'amber',.009)
    mesh.group = 'red_light'
    box((side*.72,1.82,1.755),(.18,.114,.035),'ruby',.018)
    mesh.group = 'trim'
glass([(-.79,1.81,-.637),(.79,1.81,-.637),(.704,2.32,-.417),(-.704,2.32,-.417)])
glass([(-.79,1.81,.802),(.79,1.81,.802),(.704,2.32,.671),(-.704,2.32,.671)])
box((0,2.37,.127),(1.49,.08,1.14),'enamel',.036)
box((0,2.425,.14),(1.16,.035,.76),'cladding',.016)
for x in (-.50,.50):
    tube([(x,2.42,-.39),(x,2.49,-.31),(x,2.49,.65),(x,2.42,.71)],.021,'graphite')
box((0,1.62,-1.768),(.85,.23,.06),'cladding',.025)
for x in (-.34,-.225,-.112,0,.112,.225,.34):
    box((x,1.638,-1.806),(.038,.178,.026),'graphite',.008)
tube([(-.60,1.817,-.643),(-.24,1.857,-.623)], .011,'cladding')
tube([(.03,1.817,-.643),(.39,1.857,-.623)], .011,'cladding')

mesh.group = 'cabin'
box((0,1.78,-.47),(1.42,.20,.27),'cladding',.036)
box((0,1.75,.17),(.19,.17,.72),'graphite',.023)
for x in (-.39,.39):
    box((x,1.75,.20),(.43,.16,.41),'interior',.048)
    mesh.extrude([(x-.20,1.75,.35),(x+.20,1.75,.35),
                  (x+.17,2.10,.44),(x-.17,2.10,.44)], (0,0,.096),'interior',.034)
    box((x,2.15,.46),(.23,.14,.10),'interior',.036)
    for dx in (-.16,.16):
        tube([(x+dx,1.846,.07),(x+dx,1.846,.33)],.006,'stitch')
tube([(-.39,1.91,-.43),(-.39,1.97,-.29)],.022,'graphite')
tube([(-.39+.127*cos(i*pi/12),1.97+.127*sin(i*pi/12),-.278)
      for i in range(24)], .019, 'cladding', 8, closed=True)
disk((-.39,1.97,-.278),z_axis,.054,.042,'graphite')
tube([(0,1.83,-.05),(0,1.96,-.09)],.015,'graphite')
disk((0,1.96,-.09),y_axis,.033,.045,'interior',16)

# Paint chips and cracked glazing are independent condition overlays.
for side in (-1,1):
    mesh.group = 'scuff_marks_left' if side < 0 else 'scuff_marks_right'
    for i in range(4):
        y = 1.405 + i*.018
        z = -.22 + i*.032
        tube([(side*.931,y,z),(side*.932,y+.011,z+.074),
              (side*.931,y+.008,z+.133)], .003, 'stitch', 5)

def windshield(x,y):
    return (x,y,-.642 + (y-1.81)*(.220/.51))

mesh.group = 'windshield_cracks'
for x,y in [(.12,2.24),(-.19,1.94),(.56,1.90),(.57,2.21),(.36,1.87)]:
    tube([windshield(.29,2.03),windshield((x+.29)*.5+.018,(y+2.03)*.5),
          windshield(x,y)], .0025, 'reflector', 5)

for end, sign in [('front',-1),('rear',1)]:
    mesh.group = 'bumper_' + end
    z = sign*1.78
    box((0,1.48,z),(1.53,.16,.18),'cladding',.028)
    tube([(-.81,1.57,z-sign*.11),(-.64,1.42,z+sign*.11),
          (.64,1.42,z+sign*.11),(.81,1.57,z-sign*.11)],.039,'graphite')
    box((0,1.48,z+sign*.103),(.35,.096,.016),'plate',.005)
    for x in (-.44,.44):
        tube([(x-.045,1.27,z),(x-.045,1.16,z+sign*.10),
              (x+.045,1.16,z+sign*.10),(x+.045,1.27,z)],.023,'amber')

# Pneumatic carcass plus directional shoulder and centre lugs.
for group, center in origins.items():
    if not group.startswith('wheel_'):
        continue
    x,y,z = center
    side = -1 if x < 0 else 1
    mesh.group = group
    mesh.turned(center,x_axis,[(-.389,.38),(-.388,.557),(-.354,.653),(-.292,.696)],
                'sidewall', steps=48)
    mesh.turned(center,x_axis,[(.292,.696),(.354,.653),(.388,.557),(.389,.38)],
                'sidewall', steps=48)
    mesh.turned(center,x_axis,[(-.292,.696),(-.238,.716),(0,.722),
                               (.238,.716),(.292,.696)],'tread',steps=48,tread=True)

    def wheel_point(u, angle, radius):
        return (x+u,y+radius*cos(angle),z+radius*sin(angle))

    for i in range(24):
        angle = i*pi/12
        for lane in (-1,1):
            uv = [(lane*.034,-.043),(lane*.285,-.126),
                  (lane*.302,-.038),(lane*.073,.064)]
            pitch = angle + (.122 if lane < 0 else .038)
            verts = [wheel_point(u,pitch+a,r) for r in (.682,.760) for u,a in uv]
            mesh.component(verts,[(0,1,2,3),(7,6,5,4),(0,4,5,1),
                                   (1,5,6,2),(2,6,7,3),(3,7,4,0)],'sidewall')
    mesh.turned(center,x_axis,[(side*.393,.375),(side*.402,.35),
                              (side*.356,.295),(side*.35,.26)],'satin',steps=40)
    disk((x+side*.327,y,z),x_axis,.32,.041,'graphite',40)
    disk((x+side*.371,y,z),x_axis,.145,.064,'satin',28)
    for i in range(8):
        angle = i*pi/4
        _,yy,zz = wheel_point(0,angle,.221)
        tube([(x+side*.362,y+.13*cos(angle),z+.13*sin(angle)),
              (x+side*.36,yy,zz),
              wheel_point(side*.37,angle+.13,.307)], .035,'satin',6)
        disk(wheel_point(side*.407,angle,.109),x_axis,.022,.025,'graphite',6)

mesh.save(Path(sys.argv[-1]), (183,96,48), 4)
