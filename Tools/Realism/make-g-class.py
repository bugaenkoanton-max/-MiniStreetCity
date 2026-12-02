"""Original G-Class street asset. Blender 4.3+, Pillow. No downloaded inputs.
blender -b -t 2 --python-exit-code 1 -P Tools/Realism/make-g-class.py -- MiniStreetCity/g-class.usdz
Model in game coordinates (X across, Y up, nose along -Z), in simulation metres.
"""
from math import cos, sin, pi
from pathlib import Path
import sys
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from street_mesh import StreetMesh

destination = Path(sys.argv[sys.argv.index('--') + 1])
asset = StreetMesh('GClass', {'bumper_front': (0,.48,-1.615), 'bumper_rear': (0,.48,1.57)})
component, extrude, box = asset.component, asset.extrude, asset.box
tube, turned, disk = asset.tube, asset.turned, asset.disk

def arch(side,z):
    angles = [pi*i/24 for i in range(25)]
    pts = []
    for x,r in [(.789,.400),(.916,.400),(.926,.417),(.900,.449),(.802,.466)]:
        pts.extend([(side*x,.369+r*sin(a),z+r*cos(a)) for a in angles])
    faces = [(k*25+i,k*25+i+1,(k+1)*25+i+1,(k+1)*25+i) for k in range(4) for i in range(24)]
    component(pts,faces,'enamel',smooth=True)
    tube([(side*.916,.369+.401*sin(a),z+.401*cos(a)) for a in angles],.012,'cladding',8)

def side_panel(side, outline, x, thickness, mat, bevel=0):
    extrude([(side*x,y,z) for z,y in outline],(side*thickness,0,0),mat,bevel)

# The sill contour bridges real open wheel wells. The bonnet and cabin are
# separate stampings; there is no solid box behind the glazing.
asset.group = 'carroserie'
outline = [(-1.666, .397)]
for axle in (-1.04,1.04):
    outline += [(axle+.416*cos(a*pi/24),.369+.416*sin(a*pi/24)) for a in range(24,-1,-1)]
outline += [(1.594,.397),(1.618,.49),(1.613,1.018),(.34,1.047),(-.59,1.044),
            (-.64,.962),(-1.594,.954),(-1.666,.908)]
side_panel(1, outline, -.80, 1.60, 'enamel',.015)
# Slight crown, taper and raised longitudinal edges on the bonnet.
sections = [(-1.652,.748,.960),(-1.61,.772,.989),(-1.44,.772,1.001),(-.708,.748,1.034),(-.603,.737,1.035)]
verts = []
for z,w,h in sections:
    verts += [(x,y,z) for x,y in [(-w,.944),(-w,h-.023),(-w+.034,h),(-w*.7,h+.006),
                                     (0,h+.013),(w*.7,h+.006),(w-.034,h),(w,h-.023),(w,.944)]]
n = 9
faces = [(i*n+j,i*n+(j+1)%n,(i+1)*n+(j+1)%n,(i+1)*n+j)
         for i in range(len(sections)-1) for j in range(n)]
faces += [tuple(range(n)),tuple(range(len(verts)-n,len(verts)))]
component(verts,faces,'enamel',.008)
for side in [-1,1]:
    for axle in [-1.04,1.04]:
        arch(side,axle)
    # Open window belt, pressed corner posts and door frames.
    side_panel(side,[(-.686,1.027),(-.454,1.597),(-.370,1.597),(-.598,1.027)],.739,.053,'enamel',.008)
    side_panel(side,[(1.398,1.032),(1.394,1.598),(1.55,1.598),(1.582,1.026)],.744,.048,'enamel',.009)
    for z in (.12,.833):
        box((side*.769,1.316,z),(.046,.566,.070),'enamel',.008)
    for z in (-.56,.20):
        for y in (.675, .947):
            box((side*.808,y,z),(.023,.040,.067),'enamel',.006)
            box((side*.820,y,z-.014),(.024,.045,.016),'graphite',.004)
    box((side*.761,1.578,.552),(.063,.047,2.027),'enamel',.014)
box((0,1.618,.557),(1.59,.075,2.104),'enamel',.033)
for side in [-1,1]:
    box((side*.797,1.598,.554),(.022,.029,2.09),'enamel',.008)
for x in [-.55,-.32,0,.32,.55]:
    box((x,1.656,.65),(.044,.012,1.52),'enamel',.005)
box((0,1.046,1.569),(1.49,.106,.079),'enamel',.016)
box((0,1.575,1.561),(1.51,.059,.075),'enamel',.012)

# Glazing includes real transmission via PreviewSurface opacity. Frames and
# seals remain opaque. The four corners are also the game's cracked-glass plane.
def pane(ring, thickness, normal):
    asset.group = 'glass'
    extrude(ring, Vector(normal)*thickness, 'glazing')
    asset.group = 'trim'
    tube(ring,.012,'seal',8,True)
front = [(-.731,1.075,-.657),(.731,1.075,-.657),(.722,1.565,-.450),(-.722,1.565,-.450)]
pane(front,.004,(0,0,1))
pane([(-.713,1.103,1.572),(.713,1.103,1.572),(.710,1.549,1.560),(-.710,1.549,1.560)],.004,(0,0,-1))
for side in [-1,1]:
    for poly in [[(-.600,1.068),(.074,1.068),(.074,1.553),(-.397,1.553)],
                 [(.166,1.068),(.790,1.068),(.790,1.553),(.166,1.553)],
                 [(.874,1.068),(1.409,1.068),(1.404,1.553),(.874,1.553)]]:
        pane([(side*.767,y,z) for z,y in poly],.004,(-side,0,0))
    # Panel splits: front and rear door edges, around the rear wheel relief.
    for poly in [[(-.591,1.028),(-.602,.850),(-.593,.500),(-.563,.462),(.105,.462),(.121,.490),(.121,1.035)],
                 [(.139,.462),(.597,.462),(.645,.606),(.754,.728),(.832,.798),(.832,1.035)]]:
        tube([(side*.802,y,z) for z,y in poly],.0052,'seal',6)
    box((side*.815,.885,.13),(.032,.068,2.86),'seal',.011)
    box((side*.834,.902,.13),(.012,.012,2.82),'satin',.003)
    for z in (.005,.699):
        box((side*.810,.983,z),(.022,.048,.14),'seal',.013)
        box((side*.833,.989,z-.009),(.031,.025,.102),'graphite',.009)
    box((side*.854,.346,0),(.147,.050,1.274),'satin',.015)
    for x in (.842,.874,.903):
        box((side*x,.373,0),(.012,.009,1.23),'seal',.003)
    tube([(side*.769,1.147,-.543),(side*.866,1.18,-.575),(side*.903,1.20,-.584)],.023,'seal')
    box((side*.902,1.240,-.585),(.160,.116,.109),'enamel',.034)
    box((side*.906,1.241,-.527),(.135,.085,.012),'reflector',.005)
    box((side*.902,1.232,-.641),(.104,.012,.009),'daylight',.003)
    # Fender-top direction indicators in their own black shoes.
    box((side*.696,.999,-1.48),(.121,.022,.16),'seal',.009)
    box((side*.696,1.021,-1.48),(.103,.036,.139),'amber',.015)

# Glazing through to the dash, steering wheel, stitched seats and headrests.
asset.group = 'cabin'
box((0,1.052,-.452),(1.45,.108,.365),'seal',.039)
box((0,1.119,-.432),(1.35,.037,.097),'graphite',.012)
for x in (-.38,.38):
    for z in (-.024,.73):
        box((x,1.12,z),(.47,.32,.119),'interior',.049)
        box((x,1.337,z+.012),(.226,.143,.097),'interior',.040)
        for dx in (-.173,.173):
            tube([(x+dx,1.017,z-.064),(x+dx,1.212,z-.062),(x+dx*.88,1.254,z-.058)],.006,'stitch',6)
tube([(-.379+.115*cos(i*2*pi/36),1.135+.103*sin(i*2*pi/36),-.277-.045*sin(i*2*pi/36))
      for i in range(36)],.014,'seal',8,True)
for end in [(-.478,1.145,-.280),(-.28,1.145,-.280),(-.379,1.040,-.232)]:
    tube([(-.379,1.135,-.277),end],.010,'graphite')
box((-.379,1.135,-.277),(.093,.062,.038),'seal',.015)
# Twin wipers on the outside of the windshield.
asset.group = 'trim'
for x in (-.62,.045):
    tube([(x+.11,1.079,-.672),(x+.271,1.149,-.634)],.009,'graphite')
    tube([(x,1.114,-.651),(x+.424,1.166,-.629)],.011,'seal')

# Three-dimensional grille blades separated enough to read in a moving camera.
box((0,.775,-1.662),(1.513,.328,.065),'seal',.024)
box((0,.786,-1.701),(.838,.259,.020),'graphite',.009)
for x in range(-14,15):
    box((x*.027,.789,-1.717),(.008,.223,.009),'seal',.003)
for y in (.688,.767,.846,.907):
    box((0,y,-1.73),(.828,.017,.019),'satin',.006)
for side in [-1,1]:
    asset.group = 'carroserie'
    box((side*.62,.803,-1.676),(.354,.295,.07),'enamel',.027)
    asset.group = 'trim'
    center = (side*.620,.804,-1.719)
    axis = (0,0,-1)
    disk(center,axis,.130,.040,'seal')
    turned(center,axis,[(.020,.128),(.026,.127),(.027,.114),(.020,.111)],'satin')
    disk((center[0],.804,-1.745),axis,.111,.009,'graphite')
    asset.group = 'white_light'
    turned(center,axis,[(.029,.107),(.032,.107),(.032,.092),(.029,.092)],'daylight')
    disk((center[0],.805,-1.755),axis,.071,.021,'reflector')
    turned(center,axis,[(.029,.066),(.044,.054),(.045,.041)],'graphite',32)
    disk((center[0],.805,-1.768),axis,.042,.009,'daylight',24)
    asset.group = 'trim'
    for dx in (-.06,.06):
        tube([(center[0]+dx,.746,-1.756),(center[0]+dx,.779,-1.756)],.003,'satin',5)

# Three-point grille medallion, modelled here as metal relief, with no image decal.
asset.group = 'trim'
badge = (0,.804,-1.747)
disk(badge,(0,0,-1),.101,.015,'seal',40)
turned(badge,(0,0,-1),[(.008,.101),(.016,.099),(.018,.093),(.013,.088)],'satin')
for i in range(3):
    a = i*2*pi/3
    def badge_point(radius,angle,depth):
        return (radius*sin(angle), .804+radius*cos(angle), -1.747-depth)
    # Split down the centreline for the bright and dark facets of stamped metal.
    hub = (0,.804,-1.773)
    tip = badge_point(.094,a,.020)
    left = badge_point(.023,a-.88,.014)
    right = badge_point(.023,a+.88,.014)
    component([hub,tip,left,right],[(0,1,2),(0,3,1)],'satin')
for side in (-1,1):
    # A recessed flank vent and stamped fuel flap break up the large side panels.
    box((side*.806,.926,-.880),(.019,.075,.184),'cladding',.008)
    for j in range(4):
        box((side*.818,.927,-.940+.039*j),(.012,.044,.011),'graphite',.003)
fuel_flap = [(.911,.936),(1.110,.936),(1.110,.998),(.911,.998)]
tube([(.802,y,z) for z,y in fuel_flap],.004,'seal',6,True)
# Tailgate pressing, rear wiper, washer and high-mounted brake lamp.
tube([(-.695,.535,1.617),(-.691,.988,1.617),(-.685,1.048,1.614)],.005,'seal',6)
tube([(.693,1.044,1.614),(.690,.543,1.617),(.629,.524,1.617),(-.669,.524,1.617)],.005,'seal',6)
tube([(-.447,1.111,1.590),(-.166,1.184,1.582)],.010,'seal')
tube([(-.379,1.171,1.586),(.089,1.203,1.582)],.009,'seal')
box((0,1.567,1.609),(.335,.033,.034),'seal',.009)
asset.group = 'red_light'
box((0,1.567,1.630),(.299,.014,.012),'ruby',.005)
asset.group = 'cabin'
for x in (-.37,.37):
    box((x,1.533,-.384),(.388,.078,.041),'interior',.014)
box((0,1.475,-.395),(.194,.064,.037),'seal',.009)

for front_end in (True,False):
    asset.group = 'bumper_front' if front_end else 'bumper_rear'
    s = -1 if front_end else 1
    z = -1.64 if front_end else 1.572
    box((0,.469,z),(1.66,.189,.168),'cladding',.051)
    box((0,.392,z+s*.021),(1.245,.054,.153),'graphite',.017)
    for side in (-1,1):
        box((side*.662,.475,z+s*.067),(.282,.095,.056),'seal',.019)
        box((side*.672,.487,z+s*.093),(.129,.028,.012),'reflector' if front_end else 'ruby',.005)
    if front_end:
        # Lower intake, protective surround and three under-bumper vent openings.
        for xx in (-.39,0,.39):
            box((xx,.399,z-.104),(.22,.029,.011),'seal',.004)
        box((0,.461,z-.079),(1.03,.08,.025),'seal',.009)
    # Plate artwork on a separate UV-mapped outward face.
    px = 0 if front_end else -.485
    pz, py = z+s*.104, .543 if front_end else .505
    box((px,py,pz),(.344,.100,.014),'seal',.006)
    w,h=.156,.039
    plate = [(px-w,py-h,pz+s*.008),(px+w,py-h,pz+s*.008),
             (px+w,py+h,pz+s*.008),(px-w,py+h,pz+s*.008)]
    if front_end:
        plate.reverse()
    component(plate,[(0,1,2,3)],'plate',uv=lambda p,t: (.5+s*(p.x-px)/(2*w),.5+(p.y-py)/(2*h)))
asset.group = 'trim'
for side in [-1,1]:
    box((side*.655,.630,1.610),(.242,.101,.054),'seal',.015)
    asset.group = 'red_light'
    for y in (.608,.643):
        box((side*.655,y,1.641),(.209,.021,.023),'ruby',.008)
    asset.group = 'trim'
box((.574,.994,1.622),(.132,.029,.034),'graphite',.009)
for y in (.765,1.204):
    box((-.731,y,1.602),(.082,.044,.051),'enamel',.009)
# Spare has its own metal cover and a seal against the rear gate.
spare = (0,1.039,1.659)
turned(spare,(0,0,1),[(-.072,.29),(-.050,.336),(-.01,.353),(.114,.353),(.155,.336),(.160,.30)],
       'sidewall',52)
disk((0,1.039,1.816),(0,0,1),.323,.032,'enamel',52)
turned(spare,(0,0,1),[(.152,.329),(.167,.325),(.171,.310)],'satin',52)
disk((0,1.039,1.834),(0,0,1),.284,.008,'enamel',52)

# Four independent tyre/rim assemblies. Front is axle 0. The wheel crown is
# exactly .370 m; the rocker, steering axes and travel use the baseline envelope.
for si,side in enumerate((-1,1)):
    for ai,axle in enumerate((-1.04,1.04)):
        asset.group = f'wheel_{si}_{ai}'
        center = (.815*side,.370,axle)
        asset.origins[asset.group] = center
        axis = (side,0,0)
        def wheelpoint(d,r,a):
            return (center[0]+side*d,center[1]+r*cos(a),center[2]+r*sin(a))
        turned(center,axis,[(-.092,.347),(-.079,.366),(-.051,.370),(.051,.370),(.079,.366),(.092,.347)],
               'tread',56,True)
        for face in [-1,1]:
            turned(center,axis,[(face*d,r) for d,r in [( .092,.347),(.102,.324),(.108,.285),(.105,.248),(.091,.229)]],
                   'sidewall',56)
        for r in (.258,.319):
            turned(center,axis,[(.105,r-.003),(.110,r),(.106,r+.003)],'sidewall',48)
        turned(center,axis,[(-.085,.235),(.089,.235),(.104,.227),(.103,.210),(.096,.208),(.062,.207)],
               'satin',48)
        disk(wheelpoint(.050,0,0),axis,.194,.012,'graphite')
        turned(center,axis,[(.060,.179),(.062,.179),(.062,.112),(.060,.112)],'satin',40)
        for i in range(5):
            a=2*pi*i/5
            for split in [-1,1]:
                profile = [(0.055,a-.09),(0.117,a+split*.085-.065),(0.214,a+split*.205-.042),
                           (0.217,a+split*.205+.045),(0.123,a+split*.085+.066),(0.055,a+.09)]
                spoke = [wheelpoint(.096 if r<.12 else .091,r,b) for r,b in profile]
                extrude(spoke,Vector(axis)*.018,'satin',.003)
            disk(wheelpoint(.119,.049,a+.25),axis,.010,.016,'graphite',8)
        disk(wheelpoint(.110,0,0),axis,.062,.025,'graphite',28)
        disk(wheelpoint(.124,0,0),axis,.034,.007,'satin',20)
        tube([wheelpoint(.105,.201,.42),wheelpoint(.124,.196,.42)],.005,'seal',6)

if __name__ == '__main__':
    asset.save(destination, (80,107,92), 1)
