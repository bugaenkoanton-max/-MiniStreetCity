"""Original ochre 2101-style sedan. Blender 4.3+ with Pillow, no external art.
blender -b -t 2 --python-exit-code 1 -P Tools/Realism/make-zhiguli.py -- MiniStreetCity/zhiguli.usdz
All dimensions are in simulation metres. Front is -Z, Y is up.
"""
from math import cos, sin, pi, sqrt
from pathlib import Path
import sys
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from street_mesh import DEFAULT_FINISHES, StreetMesh

palette = dict(DEFAULT_FINISHES)
palette.update(enamel=('cfad75', .22, .31, 1, 'enamel'),
               interior=('604538', .02, .63, 1, None),
               glazing=('678287', .10, .11, .23, None),
               stitch=('a58567', .02, .67, 1, None),
               satin=('c3c7c8', .90, .18, 1, None))
car = StreetMesh('Zhiguli', {'bumper_front': (0,.442,-1.667),
                             'bumper_rear': (0,.459,1.656)}, palette)
box, tube, extrude = car.box, car.tube, car.extrude
front, rear = -1.690, 1.685
axle, track, radius = 1.045, .765, .31

def span(a,b,n):
    return [a+(b-a)*i/n for i in range(n+1)]

def mix(a,b,t):
    return a+(b-a)*t

def smooth(t):
    t=min(1,max(0,t))
    return t*t*(3-2*t)

def sheet(rows, mat):
    n=len(rows[0])
    vertices=[p for row in rows for p in row]
    quads=[(r*n+i,r*n+i+1,(r+1)*n+i+1,(r+1)*n+i)
           for r in range(len(rows)-1) for i in range(n-1)]
    car.component(vertices,quads,mat,smooth=True)

def belt(z):
    return .853+.020*cos((z+.16)*1.45)-.025*smooth((-1.25-z)/.44)

def width(z):
    return .804-.037*smooth((abs(z)-1.28)/.41)

def plan(z,x):
    # Round the corners in plan without moving either wheel well.
    return z+(.116*smooth((-1.40-z)/.29)-.114*smooth((z-1.40)/.285))*(abs(x)/.80)**3.6

def flank(s,z,y):
    h=belt(z)
    t=max(0,min(1,(h-y)/(h-.31)))
    x=s*(width(z)+.020*sin(pi*t)-.022*t**5)
    return (x,y,plan(z,x))

def deck(z,u):
    x=u*width(z)
    crown=.032*(1-u*u)+.009*smooth((-z-.72)/.24)*(1-u*u)
    return (x,belt(z)+crown,plan(z,x))

def min_y(z):
    d=min(abs(z-axle),abs(z+axle))
    return .307+sqrt(max(0,.352**2-d*d)) if d<=.352 else .307

# Model the undercut arches, rocker, shoulder radius and crown as joined surface strips.
zs=set(span(front,rear,32)+[front,rear,-.735,1.112])
for z0 in (-axle,axle):
    zs.update(z0+.352*cos(a) for a in span(0,pi,24))
zs=sorted(zs)
for s in (-1,1):
    rows=[]
    for z in zs:
        h=belt(z)
        row=[flank(s,z,mix(min_y(z),h-.016,t)) for t in (0,.12,.27,.50,.79,1)]
        row.extend([flank(s,z,h-.009),deck(z,s*.996),deck(z,s*.979)])
        rows.append(row)
    sheet(rows,'enamel')
    for z0 in (-axle,axle):
        opening=[flank(s,z0+.352*cos(a),.307+.352*sin(a)) for a in span(0,pi,30)]
        sheet([[p,(p[0]-s*.015,p[1]+.001,p[2]),(s*.64,p[1]+.005,p[2])] for p in opening],'cladding')
        tube(opening,.005,'enamel',6)
for za,zb,finish in [(front,-.735,'enamel'),(-.735,1.112,'interior'),(1.112,rear,'enamel')]:
    car.group='cabin' if finish=='interior' else 'carroserie'
    strip=[z for z in zs if za<=z<=zb]
    for lo,hi,mat in [(-.979,-.88,'enamel'),(-.88,.88,finish),(.88,.979,'enamel')]:
        car.group='carroserie' if mat=='enamel' else 'cabin'
        sheet([[deck(z,u) for u in span(lo,hi,8 if abs(hi-lo)>1 else 1)] for z in strip],mat)
car.group='trim'
box((0,.30,0),(1.31,.063,3.11),'cladding',.027)
for end in (-1,1):
    z=front if end<0 else rear
    # Close the face against the side panel at each height, with curvature in both axes.
    def face_row(t):
        row=[]
        for u in span(-1,1,24):
            top=deck(z,u)
            y=mix(.307,top[1],t)
            x=abs(flank(1,z,y)[0])*u
            row.append((x,y,plan(z,x)))
        return row
    sheet([face_row(t) for t in (0,.08,.20,.40,.65,.88,.98,1)],'enamel')

# The front and rear screens bow outward; the side edges narrow towards a crowned roof.
def wind(end,u,t):
    if end<0:
        w=mix(.725,.627,t)
        return (u*w,mix(.900,1.332,t)+.019*(1-u*u),mix(-.735,-.448,t)-.035*(1-u*u))
    w=mix(.722,.626,t)
    return (u*w,mix(.898,1.333,t)+.019*(1-u*u),mix(1.112,.733,t)+.031*(1-u*u))

def rail_at(s,z,t):
    # z is the fraction along the base of the cabin; roof and belt endpoints stay welded.
    a,b=wind(-1,s,t),wind(1,s,t)
    return (s*(mix(abs(a[0]),abs(b[0]),z)+.012*sin(pi*z)*sin(pi*t)),
            mix(a[1],b[1],z)+.025*sin(pi*z)*t, mix(a[2],b[2],z))

def painted_glazing(surface, urange, vrange):
    # A painted backing ring fills the space *outside* each rounded opening.
    u0,u1=urange; v0,v1=vrange
    corner=.032
    loop=[]
    for cx,cy,start in [(1-corner,corner,-pi/2),(1-corner,1-corner,0),
                        (corner,1-corner,pi/2),(corner,corner,pi)]:
        for a in span(start,start+pi/2,3):
            loop.append((cx+corner*cos(a),cy+corner*sin(a)))
    inner=[(mix(u0,u1,u),mix(v0,v1,v)) for u,v in loop]
    # Subdivide long boundaries so the seal follows the curved glass.
    dense=[]
    outer=[]
    for i,p in enumerate(inner):
        q=inner[(i+1)%len(inner)]
        a,b=loop[i],loop[(i+1)%len(inner)]
        count=5 if max(abs(a[0]-b[0]),abs(a[1]-b[1]))>.25 else 1
        for t in span(0,1,count)[:-1]:
            dense.append((mix(p[0],q[0],t),mix(p[1],q[1],t)))
            ou,ov=mix(a[0],b[0],t),mix(a[1],b[1],t)
            m=max(abs(ou-.5),abs(ov-.5))
            outer.append((.5+(ou-.5)*.5/m,.5+(ov-.5)*.5/m))
    points=[surface(u,v) for u,v in dense]
    car.group='trim'
    sheet([[surface(*o),surface(*i)] for o,i in zip(outer+[outer[0]],dense+[dense[0]])],'enamel')
    tube(points,.010,'seal',6,True)
    # Use concentric loops to retain curved reflections across the entire pane.
    car.group='glass'
    verts=[surface(.5,.5)]
    for t in (.333,.667,1):
        verts.extend(surface(mix(.5,u,t),mix(.5,v,t)) for u,v in dense)
    n=len(dense)
    faces=[(0,i+1,1+(i+1)%n) for i in range(n)]
    for j in range(2):
        faces.extend((1+j*n+i,1+j*n+(i+1)%n,1+(j+1)*n+(i+1)%n,1+(j+1)*n+i) for i in range(n))
    car.component(verts,faces,'glazing',smooth=True)
    car.group='trim'

for end in (-1,1):
    base_z=-.735 if end<0 else 1.112
    sheet([[wind(end,u,0),deck(base_z,wind(end,u,0)[0]/width(base_z))]
           for u in span(-1,1,18)],'enamel')
    painted_glazing(lambda u,t:wind(end,2*u-1,t),(.037,.963),(.025,.971))
    # Chrome strip seated along the upper rubber seal.
    tube([wind(end,u,.970) for u in span(-.91,.91,18)],.004,'satin',6)
for s in (-1,1):
    for a,b in [(0,.468),(.468,1)]:
        painted_glazing(lambda u,t:rail_at(s,mix(a,b,u),t),(.035,.955 if a==0 else .847),(.035,.958))
    # Quarter-light divider, bare metal handles and rain gutter.
    tube([rail_at(s,mix(.145,.047,t),t) for t in span(.05,.91,9)],.009,'satin')
    tube([rail_at(s,z,1) for z in span(0,1,26)],.017,'enamel')
    tube([Vector(rail_at(s,z,1))+Vector((s*.009,0,0)) for z in span(0,1,26)],.006,'satin')
    sheet([[flank(s,mix(-.735,1.112,z),belt(mix(-.735,1.112,z))),
            rail_at(s,z,0)] for z in span(0,1,26)],'enamel')
    tube([rail_at(s,z,0) for z in span(0,1,22)],.010,'satin')
    for edge in [[(-.735,.872),(-.691,.718),(-.624,.416),(-.57,.373),(.103,.373),(.13,.41),(.13,.873)],
                 [(.113,.373),(.523,.373),(.606,.411),(.706,.594),(.817,.687),(.916,.846)]]:
        seam=[]
        for (za,ya),(zb,yb) in zip(edge,edge[1:]):
            for t in span(0,1,5)[:-1]:
                seam.append(Vector(flank(s,mix(za,zb,t),mix(ya,yb,t)))+Vector((s*.0025,0,0)))
        z,y=edge[-1]
        tube([*seam, Vector(flank(s,z,y))+Vector((s*.0025,0,0))],.0034,'seal',5)
    tube([flank(s,z,.684) for z in span(-1.57,1.57,33)],.006,'satin',6)
    for z in (.033,.775):
        c=flank(s,z,.790)
        box(c,(.018,.041,.109),'seal',.009)
        box((c[0]+s*.018,c[1]+.009,c[2]),(.029,.019,.118),'satin',.008)
    # Compact period mirror with a metal stalk, fitted to the driver's side.
    if s==-1:
        tube([rail_at(s,.102,.04),(-.825,.945,-.516),(-.873,.971,-.53)],.011,'satin')
        box((-.880,.989,-.529),(.120,.083,.045),'satin',.019)
        box((-.880,.989,-.505),(.100,.065,.006),'reflector',.003)
sheet([[(u*abs(rail_at(1,z,1)[0]),
        rail_at(1,z,1)[1]+(.019+.012*sin(pi*z))*(1-u*u),
        mix(wind(-1,u,1)[2],wind(1,u,1)[2],z)) for u in span(-1,1,14)] for z in span(0,1,18)],'enamel')

# Chrome stamping surrounding the full-width black grille, ribbed optics and amber indicators.
sheet([[(x,y,plan(front,x)-.009) for x in span(-.705,.705,24)]
       for y in (.567,.699,.826)],'seal')
for y in (.571,.821):
    tube([(x,y,plan(front,x)-.013) for x in span(-.685,.685,18)],.005,'satin',6)
for y in (.593,.623,.653,.683,.713,.743,.773,.803):
    tube([(x,y,plan(front,x)-.033) for x in span(-.443,.443,13)],.0065,'satin',6)
for x in span(-.43,.43,19):
    box((x,.698,-1.703),(.007,.205,.008),'graphite')
box((0,.700,-1.728),(.073,.089,.016),'satin',.007)
box((0,.702,-1.740),(.055,.072,.008),'ruby',.004)
tube([(-.017,.685,-1.747),(.015,.690,-1.747),(.005,.724,-1.747),(-.005,.700,-1.747)],.003,'satin',5)

for s in (-1,1):
    cx=s*.577
    p=(cx,.703,plan(front,cx)-.018)
    axis=(0,0,-1)
    car.disk(p,axis,.124,.027,'seal',40)
    car.turned(p,axis,[(.013,.123),(.022,.121),(.026,.111),(.022,.102)],'satin',44)
    car.group='white_light'
    car.disk((cx,.703,p[2]-.024),axis,.103,.010,'reflector',40)
    car.turned(p,axis,[(.030,.098),(.040,.078),(.045,.041),(.046,.003)],'reflector',40)
    car.disk((cx,.703,p[2]-.048),axis,.019,.004,'daylight',20)
    for i in range(-4,5):
        x=.019*i
        h=sqrt(.088**2-x*x)
        tube([(cx+x,.703+y,p[2]-.046+.012*(y/h)**2) for y in span(-h,h,6)],.0022,'graphite',5)
    car.group='trim'
    q=(cx,.536,p[2]+.003)
    box(q,(.192,.057,.028),'satin',.008)
    box((cx,.536,q[2]-.016),(.171,.042,.015),'amber',.006)
    # Horizontal two-tone rear clusters on a bright metal backplate.
    r=(s*.565,.670,plan(rear,s*.565)+.012)
    box(r,(.295,.131,.036),'satin',.012)
    car.group='red_light'
    for dy,h,mat in [(.031,.045,'amber'),(-.027,.057,'ruby')]:
        box((r[0],r[1]+dy,r[2]+.021),(.268,h,.022),mat,.007)
    car.group='trim'
    for i in range(1,6):
        box((r[0]-.13+i*.043,r[1]-.027,r[2]+.034),(.003,.045,.003),'ruby')
    # Bonnet/trunk shut lines and stamped cowl ventilation slots.
    for z0,z1 in [(front+.035,-.746),(1.125,rear-.035)]:
        tube([Vector(deck(z,s*.835))+Vector((0,.003,0)) for z in span(z0,z1,14)],.003,'seal',6)
    for i in range(9):
        x=s*(.122+i*.034)
        y=deck(-.815,x/width(-.815))[1]
        box((x,y+.003,-.815),(.014,.006,.063),'seal',.002)
    for end in (-1,1):
        z=front if end<0 else rear
        car.group='bumper_front' if end<0 else 'bumper_rear'
        tube([(s*.36,.446,plan(z,.36)+end*.022),(s*.36,.446,plan(z,.36)+end*.057)],.024,'graphite')
    car.group='trim'
for end in (-1,1):
    z=front if end<0 else rear
    car.group='bumper_front' if end<0 else 'bumper_rear'
    xs=span(-.812,.812,42)
    def barpoint(x,y,d):
        wrap=.034*smooth((abs(x)-.67)/.142)
        return (x,y,plan(z,x)+end*(d-wrap))
    rows=[]
    for x in xs:
        rows.append([barpoint(x,y,d) for y,d in [(.399,.035),(.403,.059),(.418,.072),(.460,.076),
                                                  (.479,.068),(.486,.045),(.477,.015),(.406,.012),(.399,.035)]])
    sheet(rows,'satin')
    for s in (-1,1):
        car.component(rows[0] if s<0 else rows[-1],[tuple(range(8))],'satin')
        p=barpoint(s*.44,.454,.071)
        box(p,(.065,.169,.069),'graphite',.023)
        if end==1:
            box(barpoint(s*.577,.456,.076),(.085,.032,.014),'ruby',.005)
    # Rear plate belongs to the boot; front plate and holder follow the bumper.
    if end==1: car.group='trim'
    y=.652 if end==1 else .431
    p=(0,y,z+end*(.017 if end==1 else .085))
    box(p,(.351,.098,.016),'seal',.005)
    corners=[(dx,y+dy,p[2]+end*.010) for dx,dy in [(-.166,-.04),(.166,-.04),(.166,.04),(-.166,.04)]]
    car.component(corners,[(0,1,2,3)],'plate',uv=lambda v,t:(.5+end*v.x/.332,.5+(v.y-y)/.08))
car.group='trim'
box((.257,.746,rear+.009),(.123,.024,.013),'satin',.004)
for x in (-.36,.34):
    tube([wind(-1,x,.058),wind(-1,x+.18,.148)],.007,'graphite')
    tube([wind(-1,x-.13,.113),wind(-1,x+.37,.175)],.006,'seal')

# Low-backed pleated vinyl seats, thin-rim wheel, horizontal binnacle and analogue dials.
car.group='cabin'
box((0,.929,-.49),(1.36,.12,.206),'graphite',.036)
box((-.325,.961,-.444),(.336,.10,.111),'interior',.021)
for i in range(3):
    car.disk((-.424+i*.099,.969,-.386),(0,0,1),.031,.010,'seal',20)
    tube([(-.424+i*.099,.969,-.378),(-.438+i*.099,.985,-.378)],.002,'daylight',5)
for x in (-.337,.337):
    for z in (-.012,.632):
        box((x,.879,z),(.447,.129,.346),'interior',.042)
        profile=[(x-.219,y,z+dz) for y,dz in [(.872,.072),(1.133,.154),(1.163,.191),(1.141,.220),(.889,.181)]]
        extrude(profile,(.438,0,0),'interior',.033)
        for j in range(-3,4):
            dx=j*.051
            tube([(x+dx,.941,z+.079),(x+dx,1.121,z+.138)],.003,'stitch',5)
rim=[(-.337+.139*cos(a),1.004+.121*sin(a),-.281-.058*sin(a)) for a in span(0,2*pi,36)[:-1]]
tube(rim,.009,'seal',8,True)
for x in (-.46,-.216):
    tube([(-.337,.990,-.279),(x,1.037,-.296)],.009,'satin')
box((-.337,.998,-.279),(.073,.039,.032),'graphite',.008)
tube([(0,.882,.020),(0,.989,-.012)],.008,'satin')
car.disk((0,.993,-.012),(0,1,0),.018,.028,'seal',16)
box((0,1.255,-.420),(.166,.050,.027),'graphite',.009)
for s in (-1,1):
    car.group='scuff_marks_left' if s < 0 else 'scuff_marks_right'
    for i in range(4):
        z,y=-.460+i*.020,.561+i*.017
        tube([Vector(flank(s,z+t*.132,y+.008*sin(t*pi)))+Vector((s*.003,0,0)) for t in span(0,1,4)],.0022,'stitch',5)
car.group='windshield_cracks'
for u,t in [(-.49,.25),(.02,.69),(.42,.22),(.57,.67),(.28,.88)]:
    tube([Vector(wind(-1,mix(.14,u,v)+.017*sin(v*2*pi),mix(.45,t,v)))+Vector((0,.002,-.002))
          for v in span(0,1,7)],.0017,'reflector',5)

# Pressed-steel wheels with actual open vent holes and domed polished hubcaps.
for si,s in enumerate((-1,1)):
    for ai,z in enumerate((-axle,axle)):
        car.group=f'wheel_{si}_{ai}'
        c=(s*track,radius,z)
        car.origins[car.group]=c
        axis=(s,0,0)
        def at(d,r,a):
            return (c[0]+s*d,c[1]+r*cos(a),c[2]+r*sin(a))
        car.turned(c,axis,[(-.088,.283),(-.077,.304),(-.052,.310),(.052,.310),(.077,.304),(.088,.283)],'tread',40,True)
        for sign in (-1,1):
            car.turned(c,axis,[(sign*d,r) for d,r in [(.088,.283),(.096,.268),(.098,.233),(.093,.193),(.08,.172)]],'sidewall',40)
        car.turned(c,axis,[(.092,.205),(.096,.208),(.095,.211)],'sidewall',40)
        car.turned(c,axis,[(-.074,.177),(.080,.181),(.096,.181),(.101,.174),(.090,.163)],'satin',40)
        car.disk(at(.038,0,0),axis,.16,.01,'graphite',36)
        for j in range(10):
            a=j*2*pi/10
            outline=[(-.5,.106),(0,.106),(.5,.106),(.5,.138),(.5,.171),(0,.171),(-.5,.171),(-.5,.138)]
            hole=[(-.22,.131),(0,.128),(.22,.131),(.27,.142),(.21,.154),(0,.157),(-.21,.154),(-.27,.142)]
            vertices=[at(.086 if r>.15 else .095,r,a+t*2*pi/10) for t,r in outline+hole]
            car.component(vertices,[(k,(k+1)%8,8+(k+1)%8,8+k) for k in range(8)],'satin',smooth=True)
        car.turned(c,axis,[(.089,.116),(.103,.116),(.111,.106),(.120,.097),(.132,.072),(.140,.034),(.141,.002)],'satin',44)
        car.disk(at(.141,0,0),axis,.026,.005,'graphite',20)
        car.disk(at(.145,0,0),axis,.018,.005,'satin',20)
        tube([at(.092,.155,.54),at(.109,.152,.54)],.004,'seal',5)

car.save(Path(sys.argv[sys.argv.index('--')+1]),(207,173,117),3)
