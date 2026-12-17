"""Build the original blue Vesta-style sedan. Game metres, Y up, nose along -Z.
blender -b -t 2 --python-exit-code 1 -P Tools/Realism/make-lada.py -- MiniStreetCity/lada.usdz
"""
from math import ceil, cos, sin, pi, sqrt, exp, hypot
from pathlib import Path
import sys
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from street_mesh import DEFAULT_FINISHES, StreetMesh

destination = Path(sys.argv[sys.argv.index('--') + 1])
palette = dict(DEFAULT_FINISHES)
palette.update(enamel=('326da1', .58, .25, 1, 'enamel'),
               interior=('383b3e', .02, .79, 1, None),
               stitch=('78858b', .03, .66, 1, None),
               glazing=('3d5761', .12, .09, .34, None))
car = StreetMesh('Lada', {'bumper_front': (0,.44,-1.638), 'bumper_rear': (0,.47,1.63)}, palette)
box, tube, extrude = car.box, car.tube, car.extrude
wheelbase, track, radius = 1.045, .81, .33
front, back = -1.751, 1.736

def steps(start, stop, count):
    return [start + (stop-start)*i/count for i in range(count+1)]

def mix(a,b,t):
    return a + (b-a)*t

def clamp(v):
    return min(1,max(0,v))

def fade(x):
    t = clamp(x)
    return t*t*(3-2*t)

def curve(keys, z, column):
    """Cubic Hermite sections with one-sided tangents at the ends."""
    for i in range(len(keys)-1):
        lo, hi = keys[i:i+2]
        if z <= hi[0] or i == len(keys)-2:
            span = hi[0]-lo[0]
            t = clamp((z-lo[0])/span)
            before, after = keys[max(0,i-1)], keys[min(len(keys)-1,i+2)]
            first = (hi[column]-before[column])/(hi[0]-before[0])
            last = (after[column]-lo[column])/(after[0]-lo[0])
            return mix(lo[column],hi[column],fade(t)) + span*t*(1-t)*((1-t)*first-t*last)

def sheet(rows, mat, smooth=True):
    w = len(rows[0])
    verts = [point for row in rows for point in row]
    faces = [(i*w+j, i*w+j+1, (i+1)*w+j+1, (i+1)*w+j)
             for i in range(len(rows)-1) for j in range(w-1)]
    car.component(verts,faces,mat,smooth=smooth)

# Station values are longitudinal position, belt half-width, and shoulder height.
body = [(front,.759,.718),(-1.52,.821,.775),(-1.18,.869,.823),(-.81,.852,.846),
        (-.48,.841,.856),(.16,.841,.877),(.67,.850,.907),(1.07,.865,.918),
        (1.43,.845,.916),(back,.765,.882)]

def rounded_z(z, x):
    front_amount = fade((-1.434-z)/(-1.434-front))
    back_amount = fade((z-1.446)/(back-1.446))
    return z + (.22*front_amount-.17*back_amount)*(abs(x)/.86)**2.8

def opening(z):
    gap = min(abs(z-wheelbase),abs(z+wheelbase))
    return .329+sqrt(max(0,.371**2-gap**2)) if gap < .371 else .305

def side_x(z,y):
    h, w = curve(body,z,2),curve(body,z,1)
    depth = clamp((h-y)/(h-.305))
    # Convex sheet below the shoulder, pressed sill and a pair of swept flutes.
    x = w + .037*sin(pi*depth) - .036*depth**3
    for pivot, direction in ((-.85,1),(.85,-1)):
        t = (z-pivot)*direction
        if 0 < t < .88:
            taper = sin(pi*t/.88)**.8
            low, high = .438+.19*t, .801-.185*t
            x -= taper*(.022*exp(-((y-low)/.042)**2)+.020*exp(-((y-high)/.047)**2))
    axle_gap = min(abs(z-wheelbase),abs(z+wheelbase))
    return x + .028*exp(-((hypot(axle_gap,y-.329)-.391)/.035)**2)

def side_at(side,z,y,out=0):
    x=side*(side_x(z,y)+out)
    return (x,y,rounded_z(z,x))

def hood(z,u):
    w,h = curve(body,z,1),curve(body,z,2)
    x = u*w
    crown = (.027 + .011*fade((-z-.60)/.58))*(1-u*u)
    stamping = .012*exp(-((abs(u)-.64)/.11)**2)*fade((-z-.72)/.22)*fade((z-front)/.20)
    return (x,h+crown+stamping,rounded_z(z,x))

def fascia(end,x,y,offset=0):
    z = front if end < 0 else back
    return (x,y,rounded_z(z,x) + end * offset)

# The arched cutouts are sampled at regular angles including their vertical tangents.
zs = set(steps(front,back,40) + [p[0] for p in body] + [-1.48,-.799,1.144,1.48])
for axle in (-wheelbase,wheelbase):
    zs.update(axle + .371*cos(i*pi/18) for i in range(19))
zs=sorted(zs)
car.group='carroserie'
for s in (-1,1):
    rows=[]
    for z in zs:
        y0,h=opening(z),curve(body,z,2)-.014
        rows.append([side_at(s,z,mix(y0,h,t)) for t in steps(0,1,9)])
    sheet(rows,'enamel')
    # Weld the visible arch return to a dark wheel-well liner.
    for axle in (-wheelbase,wheelbase):
        angles=steps(0,pi,24)
        arch=[side_at(s,axle+.371*cos(a),.329+.371*sin(a)) for a in angles]
        sheet([[p,(p[0]-s*.018,p[1]-.005,p[2])] for p in arch],'enamel')
        sheet([[(p[0]-s*.018,p[1]-.005,p[2]),(s*.652,p[1]-.006,p[2])] for p in arch],'seal')
    tube([side_at(s,z,.337,.003) for z in steps(-.66,.66,24)],.010,'enamel')
# Only the flanks need every wheel-opening station. Retain a matched perimeter
# for the bonnet surface and a narrow curved shoulder to catch grazing sunlight.
for za,zb,covered in ((front,-.799,False),(-.799,1.144,True),(1.144,back,False)):
    bands = [(-.978,-.78,'enamel'),(-.78,.78,'interior'),(.78,.978,'enamel')] if covered else [(-.978,.978,'enamel')]
    for left,right,finish in bands:
        car.group = 'cabin' if finish=='interior' else 'carroserie'
        divisions = max(2,round((right-left)*5))
        sheet([[hood(z,u) for u in steps(left,right,divisions)] for z in zs if za<=z<=zb],finish)
car.group='carroserie'
for s in (-1,1):
    rows=[]
    for z in zs:
        a=Vector(hood(z,s*.978))
        b=Vector(side_at(s,z,curve(body,z,2)-.014))
        rows.append([a,Vector(hood(z,s*.992))+Vector((0,-.001,0)),b])
    sheet(rows,'enamel')
box((0,.293,0),(1.36,.071,2.96),'cladding',.025)
for end in (-1,1):
    z = front if end<0 else back
    w,h = curve(body,z,1),curve(body,z,2)
    seam = .572 if end<0 else .614
    xs = steps(-1,1,22)
    sheet([[fascia(end,w*u,mix(seam,hood(z,u)[1],v)) for u in xs]
           for v in (0,.5,1)],'enamel')
    car.group = 'bumper_front' if end<0 else 'bumper_rear'
    sheet([[fascia(end,(w + dw)*u,y,offset) for u in xs]
           for y,dw,offset in [(seam,0,0),(seam-.025,.007,.014),(.46,.016,.033),
                               (.385,.009,.019),(.324,-.009,-.010),(.29,-.046,-.051)]],'enamel')
    # Close the tapered bumper corners with a rounded return sharing the actual
    # edge positions of the bonnet, quarter panel and bumper face at each level.
    for s in (-1,1):
        for batch,profile in [
            ('bumper_front' if end<0 else 'bumper_rear',
             [(.29,-.046,-.051),(.324,-.009,-.010),(.385,.009,.019),
              (.46,.016,.033),(seam-.025,.007,.014),(seam,0,0)]),
            ('carroserie',[(seam,0,0),(mix(seam,h,.5),0,0),(h,0,0)])]:
            car.group=batch
            rows=[]
            for y,dw,offset in profile:
                a=Vector(fascia(end,s*(w+dw),y,offset))
                b=Vector(side_at(s,z,y))
                mid=(a+b)*.5+Vector((s*.004,0,end*.003))
                rows.append([a,mid,b])
            sheet(rows,'enamel')
    car.group='carroserie'

# Greenhouse shares a continuous roof rail with glass, sail panels and roof skin.
# Columns: z, half-width of the roof edge, edge height, half-width at the belt.
cab=[(-.839,.754,.856,.780),(-.77,.747,.902,.789),(-.57,.694,1.094,.800),
     (-.351,.618,1.270,.801),(-.232,.596,1.307,.800),(.095,.588,1.338,.798),
     (.344,.594,1.334,.798),(.561,.617,1.295,.799),(.731,.654,1.211,.798),
     (.934,.690,1.084,.795),(1.18,.745,.947,.779),(1.238,.754,.931,.772)]

def canopy(z,u):
    w,y=curve(cab,z,1),curve(cab,z,2)
    return (w*u,y+.034*(1-u*u),z-.016*(1-u*u)*fade((.1-z)/.47))

def side_glass(s,z,t,out=0):
    base_y=curve(body,z,2)+.008
    w=mix(curve(cab,z,3),curve(cab,z,1),t)
    return (s*(w+out+.010*sin(pi*t)),mix(base_y,curve(cab,z,2),t),z)

# Crown, short rear deck and swept screen are modelled across multiple sections.
for start,end,finish in [(-.839,-.797,'seal'),(-.797,-.327,'glazing'),(-.327,.595,'enamel'),
                         (.595,1.123,'glazing'),(1.123,1.238,'enamel')]:
    car.group='glass' if finish=='glazing' else 'trim'
    sheet([[canopy(z,u) for u in steps(-1,1,10)] for z in steps(start,end,9)],finish)
car.group='trim'
for z in (-.797,-.327,.595,1.123):
    tube([canopy(z,u) for u in steps(-1,1,18)],.009,'seal')

for s in (-1,1):
    # Blackout B-pillars, painted A- and C-pillars, and two side windows per side.
    for za,zb,finish in [(-.839,-.703,'enamel'),(-.703,.101,'glazing'),(.101,.175,'seal'),
                         (.175,.777,'glazing'),(.777,.796,'seal'),(.796,.957,'glazing'),(.957,1.238,'enamel')]:
        car.group='glass' if finish=='glazing' else 'trim'
        sheet([[side_glass(s,z,t) for t in steps(0,1,3)] for z in steps(za,zb,8)],finish)
    car.group='trim'
    for z in [-.703,.101,.175,.777,.796,.957]:
        tube([side_glass(s,z,t,.001) for t in steps(0,1,6)],.007,'seal')
    belt=[side_glass(s,z,0,.002) for z in steps(-.83,1.228,24)]
    # The narrow body-colour shoulder bridges the window belt to the fenders.
    sheet([[hood(z,s),side_glass(s,z,0)] for z in steps(-.839,1.238,43)],'enamel')
    tube(belt,.010,'seal')
    tube([Vector(p)+Vector((s*.004,-.004,0)) for p in belt],.005,'satin',6)
    rail=[canopy(z,s) for z in steps(-.826,1.22,26)]
    tube(rail,.019,'enamel',10)
    tube([side_glass(s,z,.947,.002) for z in steps(-.70,.953,20)],.008,'seal')

def trace_side(s,zy,r,finish):
    pts=[]
    for (za,ya),(zb,yb) in zip(zy,zy[1:]):
        pts.extend(side_at(s,mix(za,zb,t),mix(ya,yb,t),.003) for t in steps(0,1,3)[:-1])
    z,y=zy[-1]
    tube([*pts,side_at(s,z,y,.003)],r,finish,6)

for s in (-1,1):
    trace_side(s,[(-.729,.850),(-.691,.684),(-.632,.409),(-.566,.371),(.053,.371),
                  (.096,.420),(.136,.872)],.0045,'seal')
    trace_side(s,[(.055,.371),(.563,.379),(.612,.422),(.651,.578),(.786,.734),(.917,.900)],.0045,'seal')
    for z in (-.006,.687):
        y=curve(body,z,2)-.069
        x=side_x(z,y)
        box((s*(x+.004),y,z),(.015,.039,.117),'seal',.007)
        box((s*(x+.022),y+.006,z-.004),(.030,.025,.115),'enamel',.010)
    tube([side_glass(s,-.60,.25),(s*.856,.952,-.575),(s*.884,.959,-.568)],.018,'seal')
    # Tapered mirror shoe blends toward the A-pillar.
    mirror=[(s*x,y,-.592) for x,y in [( .848,.939),(.967,.940),(.981,.991),(.916,1.004),(.856,.987)]]
    extrude(mirror,(0,0,.081),'enamel',.018)
    extrude([(s*x,y,-.506) for x,y in [(.862,.947),(.958,.948),(.969,.979),(.915,.990),(.860,.978)]],
            (0,0,.005),'reflector',.002)
    if s == 1:
        trace_side(s,[(.981,.757),(1.131,.762),(1.135,.852),(.987,.852),(.981,.757)],.003,'seal')

# Contours are laid onto the pressed front/rear face so lamps wrap with the body.
def insert(end, xy, finish, depth=.012):
    # Fan with a centre vertex avoids flattening a wraparound lens into a single triangle.
    center=(sum(p[0] for p in xy)/len(xy),sum(p[1] for p in xy)/len(xy))
    verts=[fascia(end,*center,depth)]
    for a,b in zip(xy,xy[1:]+xy[:1]):
        for f in (0,.25,.50,.75):
            verts.append(fascia(end,mix(a[0],b[0],f),mix(a[1],b[1],f),depth))
    n=len(verts)-1
    car.component(verts,[(0,1+i,1+(i+1)%n) for i in range(n)],finish,smooth=True)

def face_line(end, xy, r, mat, depth):
    pts=[]
    for a,b in zip(xy,xy[1:]):
        n = max(1, ceil(abs(b[0]-a[0])/.095))
        pts += [fascia(end,mix(a[0],b[0],t),mix(a[1],b[1],t),depth) for t in steps(0,1,n)[:-1]]
    tube([*pts,fascia(end,*xy[-1],depth)],r,mat,7)

car.group='trim'
insert(-1,[(-.638,.713),(.638,.713),(.520,.638),(.389,.566),(-.389,.566),(-.520,.638)],'seal',.019)
for y,w in [(.595,.424),(.629,.477),(.661,.508),(.695,.566)]:
    face_line(-1,[(-w,y),(0,y-.006),(w,y)],.007,'graphite',.031)
for s in (-1,1):
    xy=[(s*x,y) for x,y in [(.354,.702),(.501,.720),(.716,.718),(.751,.703),
                               (.728,.670),(.562,.650),(.434,.669)]]
    car.group='trim'
    insert(-1,xy,'seal',.027)
    car.group='white_light'
    insert(-1,[(s*x,y) for x,y in [(.389,.700),(.519,.713),(.715,.712),(.733,.701),(.710,.680),(.550,.667)]],
           'reflector',.032)
    for x,y,r in [(.552,.691,.018),(.642,.693,.018)]:
        c=fascia(-1,s*x,y,.041)
        car.disk(c,(0,0,-1),r,.007,'graphite',20)
        car.disk((c[0],c[1],c[2]-.005),(0,0,-1),r*.68,.006,'daylight',20)
    face_line(-1,[(s*.421,.702),(s*.56,.711),(s*.706,.710)],.006,'daylight',.040)
    face_line(-1,[(s*.705,.701),(s*.723,.712)],.006,'amber',.043)
    car.group='bumper_front'
    insert(-1,[(s*x,y) for x,y in [(.40,.575),(.53,.601),(.725,.653),(.732,.568),(.621,.525),(.567,.502),
                                     (.629,.474),(.746,.431),(.711,.396),(.505,.440),(.359,.525)]],'cladding',.039)
    face_line(-1,[(s*.706,.661),(s*.603,.623),(s*.497,.579),(s*.436,.533),(s*.471,.499),
                  (s*.582,.449),(s*.704,.418)],.014,'satin',.055)
    face_line(-1,[(s*.655,.474),(s*.704,.462)],.009,'reflector',.052)
    car.group='red_light'
    insert(1,[(s*x,y) for x,y in [(.35,.778),(.70,.832),(.748,.815),(.755,.727),(.634,.704),(.439,.724)]],'ruby',.018)
    face_line(1,[(s*.396,.761),(s*.628,.778),(s*.725,.800)],.009,'ruby',.027)
    face_line(1,[(s*.461,.741),(s*.601,.750)],.008,'reflector',.027)
    # Continuous return of the rear light around the quarter panel.
    rows=[]
    for z,lo,hi in [(1.418,.817,.826),(1.48,.795,.834),(1.59,.768,.835),(1.68,.741,.827),(back,.730,.818)]:
        rows.append([side_at(s,z,lo,.003),side_at(s,z,hi,.003)])
    sheet(rows,'ruby')
    sheet([[side_at(s,back,.730,.003),side_at(s,back,.818,.003)],
           [fascia(1,s*.750,.728,.017),fascia(1,s*.748,.815,.017)]],'ruby')
    trace_side(s,[(1.49,.818),(1.60,.814),(1.69,.800)],.005,'ruby')
car.group='bumper_front'
insert(-1,[(-.358,.499),(.358,.499),(.504,.378),(.425,.349),(-.425,.349),(-.504,.378)],'seal',.043)
for y,w in [(.371,.421),(.396,.435),(.422,.408),(.449,.382),(.478,.359)]:
    face_line(-1,[(-w,y),(w,y)],.005,'graphite',.049)
for s in (-1,1):
    car.group='bumper_rear'
    insert(1,[(s*x,y) for x,y in [(.541,.432),(.710,.443),(.723,.472),(.576,.458)]],'ruby',.042)
car.group='bumper_rear'
insert(1,[(-.55,.369),(.55,.369),(.49,.314),(-.49,.314)],'seal',.027)

# A small oval badge on the grille and individual raised letters across the trunk.
car.group='trim'
oval=[(.077*cos(a),.649+.024*sin(a)) for a in steps(0,2*pi,36)[:-1]]
insert(-1,oval,'graphite',.043)
face_line(-1,oval+[oval[0]],.004,'satin',.049)
face_line(-1,[(-.030,.637),(.016,.646),(-.009,.668),(-.002,.644),(.035,.638),(-.030,.637)],.003,'satin',.052)
letter_paths={'L':[[(0,1),(0,0),(1,0)]],
              'A':[[(0,0),(.48,1),(1,0)],[(.22,.41),(.79,.41)]],
              'D':[[(0,0),(0,1),(.56,1),(.94,.77),(.94,.24),(.58,0),(0,0)]]}
for i,letter in enumerate('LADA'):
    for line in letter_paths[letter]:
        face_line(1,[((i-1.5)*.094+(x-.5)*.041,.812+y*.036) for x,y in line],.0035,'satin',.017)
for s in (-1,1):
    trace=[hood(z,s*mix(.55,.82,t)) for t,z in zip(steps(0,1,19),steps(front+.022,-.815,19))]
    tube([Vector(p)+Vector((0,.002,0)) for p in trace],.0036,'seal',6)
    tube([Vector(hood(z,s*.78))+Vector((0,.002,0)) for z in steps(1.19,back-.020,10)],.0036,'seal',6)
for end,py in [(-1,.530),(1,.653)]:
    car.group='bumper_front' if end<0 else 'trim'
    p=fascia(end,0,py,.055 if end<0 else .022)
    box(p,(.352,.091,.016),'seal',.005)
    x,y,z=p
    pts=[(x+dx,y+dy,z+end*.009) for dx,dy in [(-.167,-.038),(.167,-.038),(.167,.038),(-.167,.038)]]
    car.component(pts,[(0,1,2,3)],'plate',uv=lambda pos,tri:(.5+end*(pos.x-x)/.334,.5+(pos.y-y)/.076))

# Through the windows the dashboard, headrests, steering wheel and centre tunnel are visible.
car.group='cabin'
box((0,.865,-.53),(1.40,.141,.309),'interior',.053)
box((-.338,.934,-.495),(.29,.061,.133),'seal',.022)
box((0,.929,-.420),(.151,.112,.038),'graphite',.009)
box((0,.934,-.398),(.123,.073,.012),'seal',.004)
box((0,.856,.030),(.189,.096,.65),'cladding',.019)
for z in (-.045,.611):
    for x in (-.346,.346):
        box((x,.877,z),(.448,.128,.35),'interior',.049)
        backrest=[(x-.21,y,zz) for y,zz in [(.869,z+.093),(1.103,z+.172),(1.135,z+.209),(.888,z+.228)]]
        extrude(backrest,(.42,0,0),'interior',.035)
        for dx in (-.056,.056):
            tube([(x+dx,1.083,z+.197),(x+dx,1.158,z+.205)],.007,'graphite',6)
        box((x,1.173,z+.200),(.219,.122,.101),'interior',.036)
        for dx in (-.144,.144):
            tube([(x+dx,.930,z+.107),(x+dx,1.087,z+.162)],.003,'stitch',6)
rim=[(-.342+.104*cos(a),.968+.093*sin(a),-.312-.042*sin(a)) for a in steps(0,2*pi,32)[:-1]]
tube(rim,.012,'seal',8,True)
for x,y,z in [(-.434,.970,-.312),(-.25,.970,-.312),(-.342,.889,-.275)]:
    tube([(-.342,.968,-.312),(x,y,z)],.012,'graphite',6)
box((-.342,.968,-.312),(.078,.052,.032),'seal',.012)
box((0,1.231,-.31),(.170,.051,.025),'seal',.008)
# Rear parcel shelf, cabin liner and demister strips set the glass apart from the bodywork.
box((0,.945,.926),(1.23,.028,.255),'interior',.012)
car.group='trim'
for z in (.766,.853,.937,1.024):
    points=[Vector(canopy(z,u))-Vector((0,.003,0)) for u in steps(-.89,.89,10)]
    tube(points,.0012,'graphite',5)
for x in (-.35,.335):
    p=canopy(-.761,x)
    tube([p,canopy(-.718,x+.17)],.007,'seal')
    tube([canopy(-.741,x-.12),canopy(-.682,x+.38)],.006,'seal')
# Roof antenna and high rear stop-lamp.
extrude([(-.016,1.349,.413),(-.016,1.390,.486),(-.016,1.341,.532)],(.032,0,0),'graphite',.005)
car.group='red_light'
box((0,.983,1.078),(.195,.016,.027),'ruby',.004)

# Surface-following cosmetic overlays. Hidden by the game until a collision.
for s in (-1,1):
    car.group='scuff_marks_left' if s < 0 else 'scuff_marks_right'
    for i in range(4):
        z,y=-.45+.021*i,.565+.013*i
        trace_side(s,[(z,y),(z+.061,y+.002),(z+.102+.013*i,y+.007)],.0025,'stitch')
car.group='windshield_cracks'
for uz,vz in [(-.40,-.690),(.07,-.573),(.46,-.647),(.40,-.455),(-.21,-.480)]:
    pts=[]
    for t in steps(0,1,8):
        u=mix(.12,uz,t)+.019*sin(t*2*pi)
        z=mix(-.590,vz,t)
        p=canopy(z,u)
        pts.append((p[0],p[1]+.0018,p[2]-.002))
    tube(pts,.0017,'reflector',5)

# Alloy wheel with seven sculpted spokes, four lugs and a separate brake face.
for side,s in enumerate((-1,1)):
    for axle,z in enumerate((-wheelbase,wheelbase)):
        car.group=f'wheel_{side}_{axle}'
        c=(s*track,radius,z)
        car.origins[car.group]=c
        axis=(s,0,0)
        def wheelpoint(depth,r,a):
            return (c[0]+s*depth,c[1]+r*cos(a),c[2]+r*sin(a))
        car.turned(c,axis,[(-.096,.305),(-.088,.323),(-.061,.33),(.061,.33),(.088,.323),(.096,.305)],'tread',40,True)
        for sign in (-1,1):
            car.turned(c,axis,[(sign*d,r) for d,r in [(.096,.305),(.105,.269),(.100,.222),(.090,.204)]],
                       'sidewall',40)
        car.turned(c,axis,[(.101,.279),(.106,.282),(.104,.284)],'sidewall',40)
        car.turned(c,axis,[(-.075,.204),(.092,.209),(.105,.204),(.104,.191),(.089,.187)],'satin',40)
        car.disk(wheelpoint(.048,0,0),axis,.172,.012,'graphite',36)
        car.turned(c,axis,[(.057,.162),(.060,.161),(.060,.095),(.057,.095)],'satin',36)
        for i in range(7):
            a=i*2*pi/7
            face=[wheelpoint(d,r,a+offset) for d,r,offset in
                  [(.104,.042,-.19),(.094,.12,-.092),(.092,.195,.022),(.095,.196,.186),(.105,.112,.13),(.108,.051,.12)]]
            extrude(face,(s*.010,0,0),'satin',.002)
        car.disk(wheelpoint(.116,0,0),axis,.052,.018,'graphite',24)
        for i in range(4):
            car.disk(wheelpoint(.123,.037,pi*(.25+i*.5)),axis,.007,.010,'satin',8)
        car.disk(wheelpoint(.128,0,0),axis,.023,.008,'satin',20)

car.save(destination, (50,109,161), 2)
