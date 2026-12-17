"""Bake the town's original architecture and planting into grouped Godot GLBs.

Run with Python 3.9+ from any directory. Units are metres, Y up, +Z to street.
Each block uses a single vertex-painted surface plus independent window lights.
"""
import json
import math
import random
import struct
from functools import lru_cache
from pathlib import Path
from math import sin, cos, pi

ROOT = Path(__file__).resolve().parents[2] / 'assets' / 'library'
SCENERY = ROOT / 'streets'
BUILDINGS = SCENERY / 'architecture'
BUILDINGS.mkdir(parents=True, exist_ok=True)
IVORY, WOOD, DARK, GOLD = 'ffefcf', 'a95e40', '36475c', 'ffc665'
GLASS, BULB = 'TownGlass', 'Lantern'
rng = random.Random(551)


@lru_cache(None)
def rgb(code):
    def channel(v):
        s = v / 255
        return s / 12.92 if s <= .04045 else ((s+.055)/1.055)**2.4
    return tuple(channel(x) for x in bytes.fromhex(code))


def sub(a, b):
    return tuple(x-y for x,y in zip(a,b))


def cross(a, b):
    return (a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0])


def unit(v):
    size = math.hypot(*v)
    return tuple(x/size for x in v)


class Mesh:
    def __init__(self):
        self.parts = {}

    def face(self, points, color, factor=1.0):
        group = color if color in (GLASS, BULB) else 'Pigment'
        positions, normals, colors, indices = self.parts.setdefault(group, ([], [], [], []))
        normal = unit(cross(sub(points[1], points[0]), sub(points[2], points[0])))
        col = rgb(color if group == 'Pigment' else 'ffffff')
        tint = tuple(min(1, c*factor) for c in col)
        base = len(positions)
        for p in points:
            positions.append(p)
            normals.append(normal)
            colors.append(tint)
        for k in range(2, len(points)):
            indices.extend((base, base+k-1, base+k))

    def box(self,x,y,z,w,h,d,c,angle=0,tilt=0):
        pts = []
        for i in range(8):
            a,b,k = w*((i&1)-.5), h*(((i>>1)&1)-.5), d*((i>>2)-.5)
            b,k = b*cos(tilt)-k*sin(tilt), b*sin(tilt)+k*cos(tilt)
            pts.append((x+a*cos(angle)-b*sin(angle), y+b*cos(angle)+a*sin(angle), z+k))
        for order in [(0,2,3,1),(4,5,7,6),(0,4,6,2),(1,3,7,5),(2,6,7,3),(0,1,5,4)]:
            self.face([pts[i] for i in order],c)

    def lathe(self, x,y,z, rings, c, sides=12, ratio=1, irregular=0):
        prev = None
        for level,r in rings:
            belt = []
            for i in range(sides):
                a = 2*pi*(i+.5)/sides
                s = r*(1+rng.uniform(-irregular,irregular)) if irregular else r
                belt.append((x+s*cos(a),y+level,z+s*ratio*sin(a)))
            if prev:
                for i in range(sides):
                    self.face([prev[i-1],belt[i-1],belt[i],prev[i]], c,
                              rng.uniform(.87,1.08) if irregular else 1)
            else:
                self.face(belt,c)
            prev = belt
        self.face(list(reversed(prev)),c)

    def tube(self,x,y,z,r,h,c,n=10,ratio=1):
        self.lathe(x,y,z,[(-h/2,r),(h/2,r)],c,n,ratio)

    def tuft(self,x,y,z,r,c,h=1,d=1,n=7):
        self.lathe(x,y,z,[(a*h*r,b*r) for a,b in [(-.85,.42),(-.35,.94),(.32,1),(.82,.63),(.97,.25)]],c,n,d,.09)

    def beam(self, a,b,width,c):
        x,y,z = sub(b,a)
        self.box(*[(u+v)/2 for u,v in zip(a,b)],math.hypot(x,y),width,width,c,math.atan2(y,x))
        assert abs(z)<.0001

    def save(self, path):
        # One indexed primitive per material, no external textures or buffers.
        raw = bytearray()
        views, accessors, mats, primitives = [], [], [], []

        def array(items, kind):
            size = {'VEC3':3,'SCALAR':1}[kind]
            fmt = struct.Struct('<fff' if size==3 else '<I')
            block = b''.join(fmt.pack(*row) for row in items) if size==3 else b''.join(fmt.pack(i) for i in items)
            acc = dict(bufferView=len(views),componentType=5126 if size==3 else 5125,count=len(items),type=kind)
            if size==3:
                acc.update(min=list(map(min,zip(*items))), max=list(map(max,zip(*items))))
            views.append(dict(buffer=0,byteOffset=len(raw),byteLength=len(block)))
            raw.extend(block)
            accessors.append(acc)
            return len(accessors)-1

        pivot = (0,0,0)
        if path.parent == BUILDINGS:
            # Only freestanding buildings use a centered pivot. Street blocks
            # are mapped in district coordinates, vehicles use a road pivot.
            bounds = [(min(col),max(col)) for col in zip(*(v for part in self.parts.values() for v in part[0]))]
            pivot = (sum(bounds[0])/2, bounds[1][0], sum(bounds[2])/2)
        for name,(p,n,c,idx) in self.parts.items():
            if path.parent == BUILDINGS:
                p = [sub(v,pivot) for v in p]
            mat = dict(name=name, pbrMetallicRoughness=dict(roughnessFactor=.83,metallicFactor=0))
            attributes = dict(POSITION=array(p,'VEC3'),NORMAL=array(n,'VEC3'))
            if name=='Pigment':
                attributes['COLOR_0']=array(c,'VEC3')
            else:
                mat['pbrMetallicRoughness']['baseColorFactor']=[*rgb('6493a4' if name==GLASS else 'fff0cd'),1]
            primitives.append(dict(attributes=attributes,indices=array(idx,'SCALAR'),material=len(mats)))
            mats.append(mat)
        doc = dict(asset=dict(version='2.0'),scene=0,scenes=[dict(nodes=[0])],
                   nodes=[dict(mesh=0,name=path.stem)],meshes=[dict(primitives=primitives)],
                   materials=mats,buffers=[dict(byteLength=len(raw))],bufferViews=views,accessors=accessors)
        metadata=json.dumps(doc,separators=(',',':')).encode()
        metadata += b' '*(-len(metadata)%4)
        path.write_bytes(struct.pack('<4sIII4s',b'glTF',2,28+len(metadata)+len(raw),len(metadata),b'JSON')
                         +metadata+struct.pack('<I4s',len(raw),b'BIN\0')+raw)


def planter(m,x,y,z,w,petal='fa7493'):
    m.box(x,y,z,w,.14,.21,WOOD)
    m.box(x,y+.06,z,w+.08,.05,.24,IVORY)
    for i in range(5):
        px=x+w*(i-2)/5
        m.tuft(px,y+.14,z,w*.132,'428560',.85,.84,5)
        m.tuft(px+.02,y+.23,z+.05,.067,petal if i%2 else 'fff0bc',.9,1,5)


def window(m,x,y,z,w,h,frame=IVORY,flowers=False,shutter=None):
    m.box(x,y,z,w+.14,h+.14,.09,frame)
    m.box(x,y,z+.049,w,h,.035,GLASS)
    m.box(x,y,z+.08,.044,h,.05,frame)
    m.box(x,y+h*.18,z+.08,w,.042,.05,frame)
    m.box(x,y-h*.5-.07,z+.02,w+.25,.095,.18,frame)
    if shutter:
        for side in [-1,1]:
            sx=x+side*(w*.5+.19)
            m.box(sx,y,z,.21,h,.1,shutter)
            for j in [-.32,.32]:
                m.box(sx,y+j*h,z+.06,.23,.046,.05,DARK)
    if flowers:
        planter(m,x,y-h/2-.04,z+.15,w+.06)


def entrance(m,x,z,c,lintel=IVORY):
    m.box(x,.72,z,.96,1.42,.16,lintel)
    m.box(x,.70,z+.088,.79,1.29,.10,c)
    m.box(x,.98,z+.14,.52,.47,.032,GLASS)
    m.box(x,.99,z+.16,.032,.47,.02,lintel)
    m.box(x,.38,z+.14,.56,.32,.04,c)
    m.tuft(x+.24,.6,z+.17,.052,GOLD)
    m.box(x,.065,z+.19,1.18,.13,.44,'d8bfaa')
    for sx in [x-.60,x+.60]:
        m.box(sx,1.26,z+.10,.12,.20,.15,BULB)
        m.box(sx,1.39,z+.10,.18,.06,.19,DARK)


def gable(m,x,y,z,w,d,h,c,wall,trim=IVORY):
    for sign in [-1,1]:
        zz=z+sign*(d/2-.13)
        ends=[(x-w*.45,y-.04,zz),(x+w*.45,y-.04,zz),(x,y+h,zz)]
        m.face(ends if sign>0 else ends[::-1],wall)
        pitch=-sign*math.atan2(h,w/2)
        length=math.hypot(h,w/2)
        m.box(x+sign*w/4,y+h/2,z,length+.1,.14,d,c,pitch)
        m.box(x+sign*w/4,y+h/2,z+d/2,length+.15,.115,.11,trim,pitch)
        for k in range(1,int(d/.28)):
            m.box(x+sign*w/4,y+h/2+.071,z+d/2-.28*k,length,.033,.04,c,pitch)
    m.box(x,y+h+.065,z,.17,.12,d+.09,trim)


def rails(m,x,y,z,w,metal):
    m.box(x,y,z,w,.11,.60,IVORY)
    m.box(x,y+.44,z+.27,w,.065,.08,metal)
    for i in range(1+int(w/.19)):
        m.box(x+w*(i/int(w/.19)-.5),y+.23,z+.27,.035,.42,.034,metal)


def cottage():
    m=Mesh()
    m.box(0,.075,0,4.72,.15,3.94,'a8c778')
    m.box(0,1.52,-.26,3.78,2.96,2.68,'ffdaa2')
    m.box(0,.44,-.26,3.87,.48,2.74,'cd8062')
    m.box(0,1.71,-.26,3.88,.12,2.80,IVORY)
    gable(m,0,2.98,-.27,4.35,3.26,1.35,'c9533e','ffe1b5')
    m.box(1.26,3.86,-.57,.50,1.15,.47,'a9483b')
    for yy in [4.25,4.48]:
        m.box(1.26,yy,-.57,.62,.105,.55,IVORY)
    # Copper attic roundel.
    for i in range(16):
        angle=i*pi/8
        m.box(.282*cos(angle),3.61+.282*sin(angle),1.25,.13,.085,.1,'805048',angle+pi/2)
    m.box(0,3.61,1.246,.39,.39,.035,GLASS)
    entrance(m,0,1.14,'34737b')
    gable(m,0,1.48,1.39,1.42,.85,.37,'c55342','fff0d0')
    for x in [-1.21,1.21]:
        for y in [.94,2.44]:
            window(m,x,y,1.13,.65,.74,flowers=True,shutter='488480')
        m.box(x,.28,1.74,1.16,.32,.34,'518754')
    window(m,0,2.49,1.13,.59,.63)
    for x in [-1,1]:
        m.box(x*2.07,.48,0,.08,.12,3.8,IVORY)
        for i in range(13):
            m.box(x*2.07,.36,-1.7+i*.29,.10,.65,.115,IVORY)
        m.box(x*.61,.83,1.67,.09,1.37,.10,IVORY)
    m.save(BUILDINGS/'town_apricot_cottage.glb')


def manor():
    m=Mesh()
    m.box(0,.09,0,4.48,.18,3.80,'958399')
    m.box(0,1.60,-.46,3.8,3.12,2.60,'bba9cc')
    for y in [.30,1.65,3.12]:
        m.box(0,y,-.46,4,.14,2.76,'ffe6ce')
    m.box(0,3.59,-.46,3.94,.84,2.74,'514967')
    for sign in [-1,1]:
        m.box(0,3.56,-.46+sign*1.22,4.11,.12,1.08,'53456e',tilt=-sign*1.18)
    m.box(0,4.08,-.46,3.95,.14,2.23,'31355a')
    for xx in [0,1.17]:
        window(m,xx,2.42,.91,.72,.95,frame='fff1dc')
        m.box(xx,3.62,1,.73,.6,.63,'bca5bd')
        window(m,xx,3.61,1.34,.4,.37)
        gable(m,xx,3.90,1,.88,.89,.31,'41395e','d6afc9',GOLD)
    window(m,1.22,.99,.89,.70,.84,flowers=True)
    entrance(m,0,.93,'653756')
    rails(m,.55,1.69,1.25,2.25,'443555')
    m.tube(-1.28,1.89,.89,.80,3.64,'dfcde5',8)
    for y in [.31,1.74,3.55,3.73]:
        m.tube(-1.28,y,.89,.87,.105,'f3dbbe',8)
    m.lathe(-1.28,3.75,.89,[(0,.98),(.34,.65),(1.45,.065)],'4b416a',8)
    m.tube(-1.28,5.19,.89,.035,.52,GOLD)
    m.tuft(-1.28,5.47,.89,.112,GOLD)
    for level in [1.02,2.59]:
        window(m,-1.28,level,1.66,.48,.86,frame='634468',flowers=level<2)
    for x in [1.68,1.99,-1.99]:
        m.lathe(x,.1,1.47,[(0,.23),(.56,.26),(1.14,.025)],'365564',7)
    m.save(BUILDINGS/'town_twilight_manor.glb')


def terrace():
    m=Mesh()
    aqua='338f99'
    m.box(0,.1,0,4.85,.20,3.76,'e6b97c')
    m.box(0,1,-.25,4.24,1.82,2.82,'ffe4b4')
    m.box(0,1.95,-.25,4.48,.18,3.04,'fff2d8')
    m.box(-.88,2.43,-.40,2.31,1.19,2.48,'f0b778')
    for y in [2.93,3.08]:
        m.box(-.88,y,-.40,2.45,.09,2.59,'fff2d5')
    m.tube(-.98,3.19,-.45,1,.25,IVORY,16)
    m.lathe(-.98,3.29,-.45,[(0,1.04),(.24,.98),(.59,.75),(.8,.39),(.89,.06)],aqua,16)
    m.tube(-.98,4.22,-.45,.046,.43,GOLD)
    m.tuft(-.98,4.46,-.45,.083,GOLD)
    for xx in [-1.43,-.41]:
        window(m,xx,2.50,.87,.52,.60,frame=aqua)
    entrance(m,0,1.22,aqua)
    for s in [-1,1]:
        window(m,s*1.38,1,1.21,.8,.68,frame=aqua,flowers=True)
        for xx in [.61,1.98]:
            m.tube(xx*s,.96,1.59,.095,1.87,IVORY)
            m.tube(xx*s,1.69,1.59,.15,.22,'eab57d')
    for i in range(15):
        m.box((i-7)*.29,1.84,1.48,.29,.12,.78,aqua if i%2 else IVORY,tilt=.14)
    for x in [.49,1.92]:
        for z in [-1.20,.74]:
            m.box(x,2.55,z,.10,1.19,.10,WOOD)
    for i in range(8):
        m.box(1.21,3.15,-1.32+i*.31,1.81,.09,.16,WOOD)
    rails(m,1.14,2,.93,1.84,aqua)
    for xx in [.70,1.53]:
        m.tube(xx,2.22,.61,.19,.4,'c36843')
        m.tuft(xx,2.61,.61,.215,'679953',1.50)
    m.save(BUILDINGS/'town_oasis_terrace.glb')


def redbrick():
    m=Mesh()
    brick='bc5343'
    m.box(0,2.17,0,4.05,4.34,2.94,brick)
    for j in range(135):
        x,y=rng.uniform(-1.86,1.86),rng.randrange(1,30)*.14
        m.box(x,y,1.474,.24,.08,.012,rng.choice(['964536','df7453']))
    for y in [.18,1.59,2.97,4.30,4.49]:
        m.box(0,y,0,4.22,.11,3.08,'fdd8a8')
    m.box(0,4.36,0,4.09,.21,2.97,brick)
    m.box(0,4.50,0,3.9,.09,2.83,DARK)
    for i in range(3):
        for side in [-1,1]:
            x=side*1.34
            window(m,x,.89+1.38*i,1.527,.66,.88,flowers=(i+side)%3==0)
            if i==1:
                rails(m,x,1.74,1.76,1.19,DARK)
        if i:
            window(m,0,.86+1.38*i,1.53,.65,.84)
    entrance(m,0,1.53,'35495e')
    for i in range(3):
        m.box(0,4.63+i*.19,1.41,2.21-i*.54,.24,.28,brick)
        m.box(0,4.76+i*.19,1.41,2.30-i*.54,.055,.34,IVORY)
    m.tube(1.23,4.91,-.53,.46,.77,'a26848',12)
    for y in [4.69,5.18]:
        m.tube(1.23,y,-.53,.48,.058,DARK,12)
    m.lathe(1.23,5.30,-.53,[(0,.57),(.32,.05)],DARK,12)
    for x in [-1.41,-.92]:
        m.box(x,4.80,-.73,.36,.55,.53,brick)
        m.box(x,5.08,-.73,.41,.079,.58,IVORY)
    m.save(BUILDINGS/'town_redbrick.glb')


def garden_flats():
    m=Mesh()
    pine='307569'
    m.box(0,2.04,-.33,3.72,4.08,2.68,'91c7a4')
    for j in range(3):
        y=.72+j*1.34
        m.box(0,y+.65,-.16,4.15,.18,3.33,'fdf4d9')
        for side in [-1,1]:
            x=side*1.26
            window(m,x,y,1.08,.80,.82,pine,flowers=j==0)
            if j:
                rails(m,x,j*1.34,1.41,1.44,pine)
                if (side+j)%3:
                    planter(m,x,j*1.34+.29,1.76,.91,'fa805f')
        if j:
            m.box(0,y,1.20,.85,1.24,.44,pine)
            window(m,0,y,1.46,.50,.66)
    entrance(m,0,1.06,'a7663c')
    m.tube(0,1.47,1.26,.77,.16,pine,18,.85)
    m.box(0,4.19,0,4,.16,3,'628962')
    for x in [-1.79,-.38]:
        m.box(x,4.63,-.55,.09,.93,.09,WOOD)
    for i in range(7):
        m.box(-1.08,5.11,-1+i*.189,1.85,.08,.106,WOOD)
    for i in range(10):
        m.tuft(-1.72+i*.38,4.32,1.18,.252,'457a53')
        m.tuft(-1.72+i*.38,4.56,1.19,.089,'e88691')
    for x,z in [(1.26,-.68),(.45,.23),(1.58,.39)]:
        m.tube(x,4.66,z,.058,.88,WOOD)
        m.tuft(x,5,z,.43,'579770',1.33)
    m.save(BUILDINGS/'town_garden_flats.glb')


def dorm():
    m=Mesh()
    m.box(0,1.60,0,5.02,3.20,2.93,'f0c589')
    for side,c in [(-1,'478093'),(1,'d77c43')]:
        x=1.29*side
        gable(m,x,3.20,0,2.56,3.54,1.13,c,'f9d6a1')
        m.box(x,3.60,1.68,.43,.43,.08,GLASS,pi/4)
        for xx in [x-.56,x+.56]:
            window(m,xx,2.41,1.5,.67,.82,frame=DARK)
        window(m,x,.93,1.5,.82,.91,flowers=True)
        rails(m,x,1.74,1.79,2.30,DARK)
    entrance(m,0,1.56,'427089')
    for x in [-2.44,2.44,0]:
        m.box(x,2.46,1.54,.13,1.61,.16,WOOD)
    m.save(BUILDINGS/'town_twin_dorm.glb')




# Planting is baked in separate blocks. It never covers a north-side commuting lane.
LEAVES = [('316a5d','498a59','74ae5d','a9ce64'),
          ('286c6a','328974','55aa85','97ca78'),
          ('b35679','dd7790','f99caa','ffcad0'),
          ('bd673a','e69040','f5b751','ffe184')]


def tree(m,x,z,s,tone=0,y=0):
    palette = LEAVES[tone]
    m.lathe(x,y,z,[(0,.16*s),(.44*s,.102*s),(1.78*s,.07*s)],'825542',7)
    for side in [-1,1]:
        m.beam((x,y+.85*s,z),(x+.56*side*s,y+1.45*s,z),.096*s,'80513c')
    for i,(dx,dy,dz,r) in enumerate([(0,1.72,-.16,.95),(-.61,1.61,.03,.57),(.54,1.86,0,.61),
                                     (-.24,2.21,.04,.76),(.14,1.75,.54,.49),(.08,2.42,.1,.52)]):
        m.tuft(x+dx*s,y+dy*s,z+dz*s,r*s,palette[[0,1,2,2,1,3][i]],1.04,.95)
    for i in range(6):
        m.tuft(x+rng.uniform(-.58,.56)*s,y+rng.uniform(1.83,2.54)*s,z+.66*s,
               s*rng.uniform(.045,.102),palette[3],.89,1,4)


def bed(m,x,z,w,c='f17766',base=0):
    m.box(x,base+.112,z,w,.224,.59,'bd8665')
    m.box(x,base+.237,z,w+.035,.037,.64,IVORY)
    for i in range(int(4*w)):
        px=x-w*.5+.11+i*.25
        m.tuft(px,base+.35,z,.22,rng.choice(['427f57','498249','619c53']),1,1.42,5)
        for sign in [-1,1]:
            m.tuft(px+rng.uniform(-.09,.09),base+rng.uniform(.50,.6),z+sign*.134,
                   .087,rng.choice([c,c,'fff8cd','ffc755']),.91,1,4)


def canopy(m,x,z,c):
    # A market cart with two wheels and a striped textile awning.
    m.box(x,.59,z,1.72,.75,.86,'b16d47')
    m.box(x,.99,z,1.92,.12,1,'f7d7a2')
    for dx in [-.77,.77]:
        m.box(x+dx,1.57,z,.065,1.54,.074,WOOD)
        for a in range(8):
            m.box(x+dx+cos(a*pi/4)*.256,.30+.25*sin(a*pi/4),z+.48,.22,.083,.092,DARK,a*pi/4+pi/2)
        m.box(x+dx,.3,z+.48,.52,.039,.076,WOOD)
        m.box(x+dx,.3,z+.48,.039,.52,.076,WOOD)
    for i in range(9):
        px=x+.245*(i-4)
        shade=c if not i%2 else IVORY
        for side in [-1,1]:
            m.box(px,2.08,z+.345*side,.246,.074,.756,shade,tilt=side*.36)
            m.box(px,1.85,z+.679*side,.238,.18,.065,shade)
        m.tuft(px,1.27,z,.075,BULB)
    for i in range(3):
        for j in range(6):
            m.tuft(x+(i-1)*.57+rng.uniform(-.21,.21),1.127,z+rng.uniform(-.31,.31),
                   .123,['ffb042','e15649','a4cf57'][i],1.01,1,5)


def table(m,x,z,c):
    m.tube(x,.39,z,.056,.78,WOOD)
    m.tube(x,.78,z,.49,.072,'ffe6be')
    for dx in [-.69,.69]:
        m.tube(x+dx,.33,z,.218,.49,c,9)
    m.tube(x,1.53,z,.034,1.60,WOOD)
    m.lathe(x,2.01,z,[(0,.92),(.2,.76),(.42,.05)],c,10)
    m.tube(x,2.03,z,.923,.041,IVORY)
    m.tuft(x,2.45,z,.08,GOLD)


def gazebo_fountain(m,x,z):
    m.tube(x,.06,z,1.29,.12,'c79473',18)
    m.tube(x,.21,z,1.19,.23,IVORY,18)
    m.tube(x,.332,z,1.02,.019,'52c4ca',18)
    m.lathe(x,.32,z,[(0,.24),(.40,.11),(.52,.57),(.67,.61)],'ffebb9',13)
    m.tube(x,.999,z,.52,.025,'55bccc',13)
    m.tuft(x,1.18,z,.14,'a3eced',2)
    for i in range(6):
        a=i*pi/3
        for j in range(4):
            m.tuft(x+cos(a)*(.61+j*.048),.93-j*j*.049,z+sin(a)*(.61+j*.048),.052,'8adde8',1.44,1,4)


def bunting(m,x1,x2,z,h,lights=False):
    for x in [x1,x2]:
        m.tube(x,h/2,z,.038,h,DARK,7)
        m.tuft(x,h,z,.095,GOLD)
    count=int((x2-x1)/.36)
    ax,ay=x1,h
    for i in range(1,count+1):
        x=x1+(x2-x1)*i/count
        y=h-.44*sin(pi*i/count)
        m.beam((ax,ay,z),(x,y,z),.025,DARK)
        if lights:
            m.tube(x,y-.086,z,.015,.19,DARK,5)
            m.tuft(x,y-.22,z,.11,BULB,1.19)
        else:
            m.face([(x-.13,y,z),(x,y-.30,z),(x+.13,y,z)],
                   ['fc6867','f9bf42','79beb0','fffbde'][i%4])
        ax,ay=x,y


def hedge(m,x,z,w):
    m.box(x,.20,z,w,.40,.64,'416954')
    for i in range(int(w/.54)):
        m.tuft(x-w/2+.27+i*.54,.43,z,.42,rng.choice(['78a34e','679d5d','598859']),1,1,5)


def small_plaza(m,x,z,w,tiles):
    m.box(x,.013,z,w,.026,3.86,tiles)
    m.box(x,.038,z,w-.21,.047,3.64,'efd3aa')
    for i in range(2):
        m.box(x+(w/2-.33)*(-1 if i else 1),.067,z,.063,.014,3.57,tiles)


def make_block(region, i):
    m=Mesh()
    # Terraced embankment behind the street. Shadows break up the hard plinth edge.
    m.box(0,-.24,-12,30,.43,4,'79a776')
    m.box(0,.10,-10.67,30,.56,.29,'cda086')
    m.box(0,.43,-10.67,30,.11,.39,'ffe5c4')
    for j in range(12):
        x=-13.75+j*2.5
        tone=2 if i==2 and j%3 else rng.choice([0,1,0,3 if j%2 else 2])
        tree(m,x+rng.uniform(-.37,.37),rng.uniform(-10,-8.43),rng.uniform(1.06,1.89),tone)
        if j%3==2:
            hedge(m,x-2.44,-7.96,7.56)
    for j in range(7):
        x=-12.75+j*4.25
        # Distant tree crowns and low hills create depth without an opaque skybox.
        m.tuft(x,-1.48,-16-rng.uniform(.2,2),rng.uniform(3.2,5.32),
               rng.choice(['75a995','659884','6c9b90']),1.22,1.23,9)
    for side in [-1,1]:
        if (side<0 and i==0) or (side>0 and i==2):
            m.box(side*16.7,-.28,0,5.4,.45,22,'7ab6b0')
            for j in range(10):
                tree(m,side*rng.uniform(14.8,15.65),-10+2.2*j,rng.uniform(.94,1.45),1 if j%3 else 0)
    # Inset curbs, drainage grilles, low railing and flower troughs.
    for z in [-.86,1.665]:
        for j in range(25):
            m.box(-13.44+j*1.12,.013,z,1.087,.04,.141,'ecdbbe')
    for x in [-11,-4.7,1.7,8.34,12.53]:
        m.box(x,-.019,1.275,.53,.027,.29,'55636b')
        for j in range(6):
            m.box(x-.204+.082*j,-.002,1.275,.023,.014,.25,'939793')
    for x in [-12.91,-8.92,-2.1,5.75,10.8,13.1,-11.65,12.1]:
        z=-.99 if x in [-11.65,12.1] else 1.98
        m.tube(x,.19,z,.101,.38,DARK)
        m.tube(x,1.62,z,.144,.08,DARK)
        m.lathe(x,1.914,z,[(0,.204),(.117,.056)],DARK,8)
        m.tube(x,2.03,z,.027,.1,GOLD)
    for x in [-10.50,-3.78,.05,7.71]:
        bed(m,x,2.02,2.16,['fa7880','fa985c','e99dc1'][i])
    for x in [-5.39,1.60,8.97]:
        m.tube(x,.076,2.05,.318,.16,'e2be8a')
        tree(m,x,2.05,.67,2 if i==2 else 1)
    # Pedestrian courtyards. Keep foreground silhouettes low across sight lines.
    m.box(0,.01,6.95,28,.02,1.44,'dcbb98')
    for j in range(40):
        m.box(-13.65+j*.70,.022,6.95,.66,.014,1.28,'ebd4ad')
    if i==0:
        small_plaza(m,-.35,5.46,4.75,'bd8b68')
        gazebo_fountain(m,-.35,5.36)
        small_plaza(m,8.98,5.56,6.07,'b68062')
        canopy(m,7.38,4.95,'d45848')
        table(m,10.32,5.19,'619b8a')
        for x in [-7.84,-2.29,3.32,8.64]:
            tree(m,x,-3.64,.76,2 if x<0 else 0)
        for x in [-12.79,-8.32,-3.09,2.45,7.83,12.88]:
            bed(m,x,-1.997,.83)
        for x in [-8.08,5.70,12.44]:
            tree(m,x,4.80,.71,rng.choice([1,2,0]))
        hedge(m,-7.82,5.86,2.31)
        hedge(m,8.91,6.18,5.93)
    elif i==1:
        small_plaza(m,4.95,-4.51,2.63,'a76556')
        table(m,4.95,-4.05,'e26056')
        bed(m,5.1,-2.18,2.54)
        for x in [-7.22,-1.69,3.59,6.20,11.6]:
            tree(m,x,-4.64,1.10,3 if x==3.59 else 0)
        for x in [-7.5,-1.49,6.1,11.92]:
            bed(m,x,-2.21,1.02,'ff9940')
        for x in [-12.76,-1.06,12.61]:
            tree(m,x,6.27,.74,1)
        for x in [-7.43,-1.91,5.85]:
            small_plaza(m,x,4.99,1.72,'b88066')
            canopy(m,x,4.63,'eeaa41' if x<0 else 'e26e60')
        bunting(m,-12.8,-7.72,3.69,2.32)
        bunting(m,.08,5.62,3.69,2.32)
    else:
        small_plaza(m,-10.24,-4.96,4.13,'bc8869')
        gazebo_fountain(m,-10.23,-4.77)
        for x in [-12.4,-8.14,.28,7.16]:
            tree(m,x,-4.08,1.29,2)
        for x in [-11.74,-8.92,-.57,.79,7.25]:
            bed(m,x,-2.5,1.25,'e74d87')
        for x in [-12.35,-6.43,-4.44,1.12,7.02,11.85]:
            tree(m,x,5.21,.80,2)
        small_plaza(m,9.07,5.54,4.82,'bd8b68')
        table(m,8.13,5.08,'ce779a')
        table(m,10.31,5.08,'478ea1')
        bunting(m,-11.38,-7.54,3.62,2.49)
        bunting(m,1.87,5.42,3.62,2.46)
    for x in [-12.7,-4.23,.74,4.26,12.07]:
        tree(m,x,8.91,.91,2 if i==2 else rng.choice([1,0,3]))
    for x in [-10.31,-2.32,2.44,10.29]:
        hedge(m,x,10.61,5)
    # Small roofs and planted terraces distinguish repeated background shells.
    if i==0:
        for x in [-10.5, -4]:
            if x < -6:
                gable(m,x,2.44,4.64,3.32,1.61,.80,'975e4e','e9b681')
            else:
                for j in range(4):
                    m.box(x-.71+j*.47,2.54,4.68,.39,.17,.8,'567a8b',tilt=.21)
        # The two nearest homes share a shell but have different rooflines.
        gable(m,-7,3.145,9,3.30,2.64,.81,'485e72','e9cca7')
        m.box(-7.81,3.83,8.77,.37,.79,.45,'a65745')
        m.box(-7.81,4.24,8.77,.47,.10,.55,IVORY)
        for j in range(4):
            m.box(7.97,3.14,8.28+j*.49,2.54,.118,.47,'a57955')
        for x in [7.03,8.96]:
            m.box(x,3.32,8.99,.43,.42,1.67,'dbac80')
            for z in [8.38,8.8,9.21,9.59]:
                m.tuft(x,3.63,z,.28,'47806d')
                m.tuft(x,3.87,z,.115,'fca5bf')
        m.tube(8,3.34,9,.24,.31,IVORY)
        m.tube(8,3.78,9,.033,.9,WOOD)
        m.lathe(8,4.06,9,[(0,.74),(.22,.59),(.35,.06)],'e99047',10)
        hedge(m,2.69,7.83,3.41)
    if i==1:
        gable(m,9.0,2.45,4.75,3.96,1.64,.69,'577d80','edad6d')
        for x in [-10.5,-4.0]:
            for k in [-1,1]:
                m.box(x+k*.75,2.57,4.55,.69,.24,.68,'e2ceae')
                m.tuft(x+k*.75,2.86,4.55,.39,'458061')
    if i==2:
        for x in [-2.5,5]:
            if x>0:
                gable(m,x,2.44,4.75,3.22,1.61,.88,'4f708c','ede1b7')
            else:
                for j in range(4):
                    m.box(x-.98+j*.26,2.04,4.69,.215,.17,.84,'537594',tilt=.21)
        hedge(m,-9.8,8.35,5.6)
        hedge(m,-7.81,9.35,1.7)
        table(m,-7.01,8.51,'e99b57')
    m.save(SCENERY/(region+'.glb'))


def upgrades():
    m=Mesh()
    for x in [-12.42,-6.0,1.47,4.72]:
        bed(m,x,3.24,1.8,'ed528a')
    for x in [-1.9,1.13]:
        m.tube(x,.76,5,.092,1.43,IVORY)
        m.tuft(x,1.58,5,.5,'ee6896')
        m.tuft(x+.18,1.82,5,.26,'ffdcc5')
    for x in [-1.76,1.03]:
        for z in [4.22,5.79]:
            bed(m,x,z,.83,'ed5d86',.06)
    bed(m,-.35,6.59,3.28,'ed5d86',.06)
    m.save(SCENERY/'flowers.glb')
    m=Mesh()
    for x in [-10.32,-4.16,2.20,8.55]:
        bunting(m,x-2.46,x+2.46,2.05,2.45,True)
    m.save(SCENERY/'lanterns.glb')
    m=Mesh()
    small_plaza(m,-1.31,5.03,3.12,'df9582')
    canopy(m,-1.25,4.97,'5a90bc')
    for x in [-2.5,-.12]:
        m.tube(x,.68,4.36,.24,1.26,'b77856')
        m.tuft(x,1.44,4.36,.37,'f98ab1')
        m.tuft(x,1.71,4.36,.25,'ffd6a5')
    m.save(SCENERY/'fair.glb')


def shuttle():
    m=Mesh()
    blue,deep='398391','28596c'
    # Postal minibus, facing +X, axle height 0.20. Wheels are fitted at runtime.
    m.box(0,.59,0,2.95,.70,1.06,blue)
    m.box(0,.97,0,2.9,.65,1.04,IVORY)
    m.box(0,1.32,0,2.99,.106,1.12,deep)
    m.box(-.52,1.388,0,1.49,.036,.78,IVORY)
    m.box(.79,1.388,0,.74,.038,.81,'f6ac50')
    m.box(-.52,1.414,0,.76,.03,.046,deep,angle=0)
    for side in [-1,1]:
        z=.532*side
        m.box(0,.665,z,2.95,.067,.054,'ffb340')
        for ix in range(5):
            m.box(-1.16+ix*.574,1.02,z,.49,.425,.032,GLASS)
        m.box(.55,.76,z*1.03,.46,1.06,.038,deep)
        m.box(.55,1,z*1.08,.35,.39,.024,GLASS)
        m.box(.55,.44,z*1.08,.35,.25,.024,blue)
        m.box(-.34,.48,z*1.045,.41,.23,.018,IVORY)
        for sign in [-1,1]:
            m.beam((-.34,.462,z*1.07),(-.34+.202*sign,.599,z*1.07),.025,'b34937')
        m.box(1.47,.494,.37*side,.04,.13,.168,BULB)
        m.box(-1.47,.5,.37*side,.047,.171,.162,'ea5442')
        m.box(side*1.46,1,0,.048,.449,.92,GLASS)
        m.box(side*1.48,.324,0,.08,.097,1.12,IVORY)
    m.save(SCENERY/'postal_shuttle.glb')


if __name__ == '__main__':
    cottage()
    manor()
    terrace()
    redbrick()
    garden_flats()
    dorm()
    shuttle()
    for index, district in enumerate(['residential','commercial','academy']):
        make_block(district,index)
    upgrades()
