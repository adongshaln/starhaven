"""Rebuild the original Stargrain Valley prototypes under docs/valley-prototypes.

World, building and field meshes use metres with Y up. Materials marked TownGlass
or Lantern are bound to the daylight controller by ValleyWorld.
"""
from math import pi, sin, cos, hypot
from build_neighborhood import (Mesh, ROOT, rng, GLASS, BULB, tree, planter,
                                gable, entrance, window, bunting, IVORY, GOLD)

# Keep the historical prototypes separate from the production GLBs.
OUT = ROOT.parents[1] / 'docs' / 'valley-prototypes'
WOOD = '91482f'
BARK, OAK, CEDAR = '58382d', 'bb7744', '884931'
PINE, SEA, JADE = '23584e', '286373', '47a389'
RUST, PINK, BLUE = 'b94731', 'fc9289', '457196'
STONE, PALE, DEEP = 'b8b09d', 'ffe9bf', '68656e'
SUN, LEAF, LIME = 'ffbe36', '39824b', '92bc42'


def save(m, name):
    m.save(OUT / (name+'.glb'))


def block(m,x,y,z,w,h,d,color,bevel=.09):
    # An octagonal timber or stone block with clipped corners.
    a,b=w/2,d/2
    r=min(a,b,bevel)
    ring=[(-a+r,-b),(a-r,-b),(a,-b+r),(a,b-r),(a-r,b),(-a+r,b),(-a,b-r),(-a,-b+r)]
    top=[(x+i,y+h/2,z+j) for i,j in ring]
    bottom=[(x+i,y-h/2,z+j) for i,j in ring]
    m.face(top[::-1],color)
    m.face(bottom,color,.82)
    for k in range(8):
        m.face([bottom[k-1],top[k-1],top[k],bottom[k]],color, .93 if k%2 else 1)


def barrel(m,x,y,z,s=1,hay=False):
    m.lathe(x,y,z,[(0,.29*s),(.35*s,.34*s),(.72*s,.29*s)],'d99842' if hay else OAK,12)
    for k in [.13,.58]:
        m.tube(x,y+k*s,z,.327*s,.059*s, 'fff1b0' if hay else '59443b',12)
    m.tube(x,y+.728*s,z,.24*s,.018*s,'ffe089' if hay else '905331',12)


def fence(m,x,z,n,along_x=True):
    for i in range(n+1):
        px,pz=x+i*1.1*along_x,z+i*1.1*(not along_x)
        m.box(px,.38,pz,.145,.78,.145,'ae6738')
        m.box(px,.768,pz,.185,.10,.185,'e6ad69')
        if i<n:
            for h in [.26,.56]:
                m.box(px+.55*along_x,h,pz+.55*(not along_x),1.12 if along_x else .085,.143,
                      .085 if along_x else 1.12, 'db9952')


def conifer(m,x,z,h):
    m.tube(x,h*.27,z,h*.048,h*.57,BARK,7)
    for k,c in enumerate(['245547','31694d','478657','63994f']):
        width=h*(.252-k*.03)
        m.lathe(x,h*(.21+k*.143),z,[(0,width*.86),(.036*h,width),(.42*h,.019)],c,8)


def garden(m,x,z,r,tone=0):
    for i in range(6):
        a=i*pi/3
        dx,dz=r*cos(a),r*sin(a)
        m.tuft(x+dx*.52,.27*r,z+dz*.5,r*.55,['3a834b','5b973b','659c4d'][i%3],.97,1,6)
        for j in range(2):
            petal=[['ffad2b','fff1c8','f17660'],['f37d9a','b88ad9','ffdad8']][tone]
            m.tuft(x+dx*.73+rng.uniform(-.12,.12),.82*r,z+dz*.71,
                   r*.18,petal[(i+j)%3],.84,1,5)


def stream(z):
    return 10.21+.52*sin(z*.47-.6)+.36*sin(z*.85)


def banks(m):
    # Triangulated banks leave the river bed open for the water surface.
    for side in [-1,1]:
        last=None
        for i in range(89):
            z=-22+i*.50
            lip=stream(z)+side*(1.28+.16*cos(z*.81))
            point=(lip,0,z)
            edge=(side*32,0,z)
            base=(lip-side*.12,-.68,z)
            if last:
                a,b,c=last
                for face,tint in [([a,point,edge,b],'96bc61'),([a,c,base,point],'996338')]:
                    m.face(face if side>0 else face[::-1],tint)
            last=point,edge,base
            if i%2==0:
                m.tuft(lip,-.19,z,rng.uniform(.32,.57),rng.choice(['797e71','929382','a7a48c']),.65,1.46)
                if abs(z)>1.5 and rng.random()<.55:
                    for j in range(4):
                        m.box(lip+side*.17,.16,z+j*.12,.06,.37+j*.07,.053,'548c43',rng.uniform(-.48,.48))
        for z in [-7.3,-5.6,3.66,6,7.4,8.3]:
            x=stream(z)+side*rng.uniform(.58,1.10)
            m.tube(x,-.215,z,.23,.026,'5caa6a',8)
            m.tube(x+side*.18,-.221,z+.28,.17,.028,'82b961',8)
            m.tuft(x,-.155,z,.105,'ffb4cb',1.13)
    for i in range(19):
        x=7.51+i*.274
        m.box(x,.055+sin(i*pi/18)*.19,0,.261,.14,2.40,'c88749' if i%3 else 'af663a')
    for z in [-1.16,1.16]:
        for i in range(5):
            x=7.48+i*1.245
            y=sin(i*pi/4)*.19
            m.tube(x,.36+y,z,.096,1.16, CEDAR)
            m.tube(x,.966+y,z,.135,.112, PALE)
            if i%2==0:
                m.tube(x,1.15+y,z,.118,.294,BULB)
                m.lathe(x,1.32+y,z,[(0,.204),(.14,.038)],PINE,6)
            if i:
                m.beam((x-1.245,.82+sin((i-1)*pi/4)*.19,z),(x,.82+y,z),.105,OAK)
                m.beam((x-1.245,.48+sin((i-1)*pi/4)*.19,z),(x,.48+y,z),.081,CEDAR)


def landscape():
    m=Mesh()
    banks(m)
    # Path through the arrival bridge, central clearing and farmstead.
    for x,z,w,d in [(.1,3.69,2.34,18.5),(-1.0,-2.47,18.6,1.57),
                    (4.68,.02,8.6,1.9),(-5.68,2.76,8.94,8.95),(5,1.26,1.63,2.7)]:
        block(m,x,.006+rng.random()*.007,z,w,.021,d,'dcaf70',.36)
    m.tube(.56,.035,.15,2.48,.05,'d99d5d',28)
    for i in range(42):
        a=i*pi/21
        x,z=.56+2.25*cos(a),.15+2.25*sin(a)
        m.tube(x,.065,z,.181,.048,rng.choice(['ead19c','f9deb3','e9c88e']),7)
    # Footpath paving with individually worn stones.
    for i in range(3):
        for j in range(30):
            z=j*.49-5.32
            if abs(z)<2.52: continue
            m.tube(-.52+i*.62+rng.uniform(-.08,.08),.021,z,.315,.049,
                   rng.choice(['ecc996','e7bf83','f2d09a']),7,.725)
        for j in range(10):
            m.tube(2.94+j*.49,.027,-.45+i*.45,.254,.046,'e9bf83',7,.78)
    for i in range(480):
        x,z=rng.uniform(-13,8),rng.uniform(-10,10)
        path=(abs(z+2.47)<.63 or abs(x)<.93 or (x>2 and abs(z)<.8))
        if not path and (-10<x<-1 and -1.72<z<7.19 or (x-.5)**2+z*z<6.02): continue
        color=rng.choice(['c59154','ffe2a0','ecbd75'] if path else ['79a54d','bed468','749f45'])
        m.tube(x,.034 if path else .004,z,rng.uniform(.029,.106),.015,color,5,.67)
        if not path and i%4==1:
            for j in range(3):
                m.box(x+j*.072,.08,z,.038,.18,.03,'5e9746',.73-j*.68)
    # Stone ledges, distant meadows, pines and orchards on the hillside.
    for i in range(21):
        x=-21+i*2.1
        m.tuft(x,-.52,-15+rng.uniform(-1.7,.4),rng.uniform(2.7,4.2),
               rng.choice(['579357','80a854','59936d']),1.15,1.31,9)
        m.tuft(x,1,-22,5.7,rng.choice(['48918a','6199a0','44857b']),1.35,1,9)
        m.tuft(x,-.23,-10.8,1.72,rng.choice(['8d8771','c0af8d','958675']),.86,1.08)
        tree(m,x,-9.3+rng.uniform(-.42,.42),rng.uniform(1.14,1.72),rng.choice([1,0,0,3,2]))
        conifer(m,x-.95,-10.23,rng.uniform(3.41,6.37))
    for j in range(18):
        z=-10+j*1.38
        for side in [-1,1]:
            x=side*(rng.uniform(12.4,14.9) if side<0 else rng.uniform(13.4,15.12))
            if side>0 and abs(z)<1.43: continue
            conifer(m,x+1.8*side,z-1.02,rng.uniform(3.5,5.1))
            tree(m,x,z,rng.uniform(1.06,1.58),rng.choice([0,0,1,2,3]))
    for i in range(14):
        x=-13+i*2
        tree(m,x,11+rng.uniform(-.9,1.1),rng.uniform(.94,1.32),rng.choice([1,0,2]))
    for x,z,s,t in [(-10.95,-5.32,1.4,2),(-6,-6.58,1.32,3),(7.69,-7.49,1.14,2),
                     (7.53,6.36,1.17,2),(-11.39,4.9,.81,3),(2.21,7.86,.85,1),(-9.55,8.88,.79,1)]:
        tree(m,x,z,s,t)
    for x,z in [(-10.73,-4.17),(-10.75,4.74),(-10.83,1.07),(-5.5,-6.13),(1.85,-6.11),
                (7.75,-2.74),(6.86,5.11),(2.19,5.40),(3.6,6.01),(6.5,7.45),
                (-8.23,8.27),(-5.71,8.67),(1.98,7.74),(-10.49,7.17),(-1.61,8.19)]:
        garden(m,x,z,rng.uniform(.52,.89),rng.choice([0,1]))
    fence(m,-10.48,-1.61,8,False)
    fence(m,-10.45,7.63,8)
    fence(m,2.13,5.91,4)
    fence(m,-9.38,-7.51,6)
    fence(m,3.21,-7.63,4)
    for x,z in [(-10.5,-1.66),(-10.5,7.62),(-1.61,7.62),(6.57,5.92),
                (2.07,2.63),(2.15,-2.43),(-2.09,-2.71),(7.41,-1.73)]:
        m.tube(x,.83,z,.071,1.7,BARK,8)
        m.tube(x,.2,z,.148,.4,DEEP,8)
        m.tube(x,1.72,z,.19,.085,GOLD,6)
        m.tube(x,1.95,z,.186,.437,BULB,6)
        m.lathe(x,2.17,z,[(0,.287),(.18,.081)],SEA,6)
        m.tuft(x,2.414,z,.068,GOLD)
    # Road sign and small produce stand at the footbridge.
    m.box(6.85,.8,-1.65,.094,1.6,.11,CEDAR)
    for y,tint in [(1.52,SEA),(1.19,'a65a2f')]:
        m.box(6.84,y,-1.58,1.04,.30,.08,tint)
        for sign in [-1,1]:
            m.box(7.16,y+.048*sign,-1.53,.18,.042,.04,IVORY,-sign*.64)
    save(m,'valley')


def star(m,x,y,z,r,c):
    for i in range(8):
        a=i*pi/4
        b=(i+1)*pi/4
        s=r if i%2==0 else r*.39
        t=r if i%2==1 else r*.39
        p=(x+s*cos(a),y+s*sin(a),z)
        q=(x+t*cos(b),y+t*sin(b),z)
        m.face([(x,y,z+r*.29),p,q],c,.83 if i%2 else 1)
        m.face([(x,y,z-r*.29),q,p],c)


def altar():
    m=Mesh()
    # Polished octagonal limestone, lapis, gilt inlays and a broken coronet.
    for y,r,h,c in [(.10,1.85,.19,'aa8569'),(.22,1.78,.095,IVORY),(.33,1.52,.18,'b09d86'),
                    (.443,1.49,.092,'f3d796'),(.50,1.32,.06,SEA),(.55,1.19,.07,'78cbb4'),
                    (.606,.93,.06,'fff2bf'),(.70,.73,.16,'986447'),(.81,.66,.08,GOLD)]:
        m.tube(0,y,0,r,h,c,12)
    m.lathe(0,.82,0,[(0,.66),(.18,.42),(.41,.45),(.62,.79)],SEA,12)
    for y,r,c in [(.99,.48,IVORY),(1.31,.711,GOLD),(1.46,.82,GOLD),(1.54,.68,BULB)]:
        m.tube(0,y,0,r,.075,c,12)
    for i in range(12):
        a=i*pi/6
        x,z=1.45*cos(a),1.45*sin(a)
        m.tuft(x*.78,.65,z*.78,.094,'ffed95',1.7,.81)
        if i in [0,6,8,10]:
            h=1.04 if i in [0,6] else 1.91
            m.tube(x,.41+h/2,z,.20,h,'fae5b8',6)
            for y in [.52,.62,.31+h,.44+h]:
                m.tube(x,y,z,.256,.077,'d38a37',6)
            m.lathe(x,.48+h,z,[(0,.118),(.29,.227),(.61,.014)],'79f2e7',6)
            m.tube(x,h+.59,z,.17,.065,GOLD)
        if i in [1,5,7,11]:
            garden(m,x*1.27,z*1.20,.50,1)
    for i in range(18):
        a=i*pi/18
        m.box(1.108*cos(a+.087),1.98+1.108*sin(a+.087),-.94,.216,.081,.098,GOLD,a+.087+pi/2)
    star(m,0,3.17,-.94,.29,SUN)
    star(m,0,1.19,.545,.24,SUN)
    for i in range(10):
        x=(i-4.5)*.15
        m.box(x,.35,.95+.20*abs(x),.09,.062,.77,OAK,tilt=.16)
    save(m,'altar')
    m=Mesh()
    m.lathe(0,0,0,[(-.67,.01),(-.12,.423),(.29,.36),(.68,.015)],'57f3f4',6)
    save(m,'heartstone')
    m=Mesh()
    for i in range(12):
        a=i*pi/6
        m.box(.56*cos(a),0,.56*sin(a),.091,.098,.091,GOLD,pi/4)
    save(m,'corona')


def field():
    for wet in [False,True]:
        m=Mesh()
        block(m,0,.071,0,2.49,.134,2.43,'7c4829',.16)
        for side in [-1,1]:
            m.box(1.216*side,.14,0,.069,.142,2.33,'d69b65')
            m.box(0,.14,side*1.172,2.45,.142,.068,'b57947')
            for sign in [-1,1]:
                m.tube(side*1.193,.163,sign*1.147,.086,.205,OAK,6)
        for i in range(3):
            x=(i-1)*.75
            block(m,x,.184,0,.70,.130,2.17,'68412d' if wet else 'ab6338',.118)
            for j in range(20):
                m.tuft(x+rng.uniform(-.301,.301),.251,rng.uniform(-1,1),rng.uniform(.026,.073),
                       rng.choice(['926248','452923','77513f'] if wet else ['874326','d08442','bb733b']),.45,1,4)
        save(m,'watered' if wet else 'soil')
    m=Mesh()
    for i in range(10):
        x,z=rng.uniform(-1.04,1.04),rng.uniform(-.87,.87)
        m.tuft(x,.083,z,rng.uniform(.105,.31),'839948',.54)
        for j in range(3):
            m.box(x+(j-1)*.06,.17,z,.054,.32,.04,'61943a',(j-1)*.54)
    m.box(0,.07,0,2.52,.115,2.46,'96b454')
    garden(m,.79,.6,.40)
    m.box(-.5,.32,.34,.07,.51,.07,BARK)
    m.box(-.5,.62,.34,.63,.29,.06,OAK)
    m.box(-.50,.61,.38,.17,.119,.025,'ffde97')
    save(m,'meadow')


def leaf(m,x,y,z,angle,s,c,lift=.56):
    # Double-sided folded leaves.
    ux,uz=cos(angle),sin(angle)
    a=(x,y,z)
    b=(x+s*ux,y+lift*s,z+s*uz)
    for sign in [-1,1]:
        p=(x+s*(ux*.48-uz*.31*sign),y+s*(lift*.55+.11),z+s*(uz*.48+ux*.31*sign))
        m.face([a,b,p],c)
        m.face([a,p,b],c,.82)


def crop(m,kind,x,y,z,s,phase):
    for j in range(5):
        leaf(m,x,y,z,j*1.26+phase,.272*s,rng.choice(['39893a','74a831','a6cc35']),.83)
    if kind=='sprout':return
    if kind=='wheat':
        for k in range(5):
            a=k*2.5+phase
            dx,dz=cos(a)*.143,sin(a)*.143
            h=s*(.53+.066*k)
            m.tube(x+dx,y+h/2,z+dz,.023,h,'d7ae32',5)
            leaf(m,x+dx,y+h*.33,z+dz,a,.193,'eecc51',1.18)
            for j in range(4):
                m.tuft(x+dx+(-1)**j*.029,y+h+j*.069,z+dz,.066,'ffe478' if j%2 else 'efa12b',1.58,1,4)
    elif kind=='carrot':
        m.lathe(x,y,z,[(0,.095),(.15*s,.20*s),(.27*s,.183*s),(.326*s,.08*s)],'ff8225',9)
        for k in range(4):
            a=k*1.64+phase
            leaf(m,x,y+.27*s,z,a,.24*s,'2d923e' if k%2 else '76bc38',1.52)
            m.tuft(x+.143*cos(a),y+.52*s,z+.143*sin(a),.095,'58af3e',1.47,1,5)
    elif kind=='tomato':
        m.tube(x,y+.55*s,z,.035,1.10*s,OAK,6)
        for k in range(8):
            a=k*2.4+phase
            leaf(m,x,y+k*.1*s,z,a,.33*s,'478c32' if k%2 else '6ca731',.49)
            if k%2:
                dx,dz=cos(a)*.19,sin(a)*.19
                m.tuft(x+dx,y+(.22+k*.084)*s,z+dz,.154*s,'dc3926' if k!=1 else 'ff6342',1,1,7)
                m.tuft(x+dx,y+(.37+k*.084)*s,z+dz,.082*s,'427932',.54,1,5)
    elif kind=='pumpkin':
        for j in range(7):
            a=j*pi*2/7
            m.tuft(x+.167*s*cos(a),y+.209*s,z+.167*s*sin(a),.178*s,
                   'ed771c' if j%2 else 'ff9d1a',1.32,1,6)
        m.tube(x,y+.44*s,z,.064,.24,'647a28',6)
        leaf(m,x,y+.42*s,z,phase,.212,'479549')


def produce():
    for kind in ['sprout','wheat','carrot','tomato','pumpkin']:
        m=Mesh()
        for row in range(3):
            for col in range(3):
                crop(m,kind,(col-1)*.75+rng.uniform(-.034,.034),0,(row-1)*.70,rng.uniform(.86,1.047),rng.random()*pi)
        save(m,kind)
        m=Mesh()
        crop(m,kind,0,0,0,1,0)
        save(m,'sample_'+kind)
    m=Mesh()
    m.lathe(0,0,0,[(0,.21),(.11,.23),(.45,.20)],'489eaa')
    m.tube(0,.465,0,.22,.06,'d5dfdb')
    m.box(.31,.25,0,.46,.095,.105,'a3c9bf',.54)
    m.box(.516,.379,0,.09,.19,.19,'566878',.5)
    for i in range(11):
        a=i*pi/10
        m.box(.27*cos(a),.42+.26*sin(a),0,.09,.046,.058,'305862',a+pi/2)
    save(m,'watering_can')


def tent(m,x,z,s,col):
    # Canvas sleeping tents with a separate opening and a double flysheet.
    for side in [-1,1]:
        m.box(x+side*.553*s,.803*s,z,2.035*s,.075*s,2.31*s,col,-side*.977)
        m.box(x+side*.562*s,.843*s,z+.96*s,2.08*s,.108*s,.084*s,IVORY,-side*.977)
    m.face([(x-1.102*s,.03,z+.89*s),(x+1.102*s,.03,z+.89*s),(x,1.65*s,z+.89*s)],col)
    m.face([(x-.49*s,.031,z+.91*s),(x+.49*s,.031,z+.91*s),(x,1.36*s,z+.91*s)],'493c46')
    m.box(x,1.671*s,z,.096*s,.084*s,2.72*s,CEDAR)
    m.box(x-.42*s,.047,z+1.172*s,.44*s,.095,.37*s,'df874c')


def sites():
    m=Mesh()
    tent(m,-.87,-.15,1.18,'e68f49')
    tent(m,1.23,-.13,.76,'7db7b5')
    barrel(m,1.43,0,.99,.79)
    bunting(m,-1.92,1.96,1.47,2.25)
    save(m,'camp')
    m=Mesh()
    for x in [-1.05,1.05]:
        m.box(x,.49,-.36,.095,1.01,.095,WOOD)
    for i in range(4):
        m.box(0,.29+i*.195,-.36,2.4,.17,.079,OAK)
    for j in range(3):
        for i in range(3-j):
            barrel(m,-.52+i*.56+.28*j,.54*j,.27,.84,True)
    m.box(-1,.85,.75,.085,1.58,.072,'86572e',.12)
    m.tube(-1.08,1.34,.75,.22,.31,'d6a953')
    m.tube(-1.08,1.243,.75,.363,.093,'efba4b')
    save(m,'hay')
    m=Mesh()
    for i in range(3):
        m.tuft(-.64+i*.66,.21,-.24,.47,'809580',.81,1.04,7)
    m.tube(0,.085,.33,.57,.17,'8e6a43')
    m.tube(0,.18,.33,.46,.028,'64c1bc')
    barrel(m,.8,0,.29,.88)
    save(m,'spring')
    m=Mesh()
    for z in [-.8,.63]:
        m.box(0,.41,z,2.62,.81,1.06,OAK)
        m.box(0,.856,z,2.52,.075,.95,'72452d')
        for k in range(5):
            m.tube(k*.48-.96,1.12,z,.194,.46,'b45a3c')
            for a in range(5):
                leaf(m,k*.48-.96,1.28,z,a*1.256,.33,LEAF,1)
    save(m,'nursery')
    m=Mesh()
    tent(m,.21,-.37,.98,'cb5540')
    for i in range(4):
        m.box(-.64,.137+i*.22,.86,1.67-i*.06,.19,.83,'b27b49' if i%2 else 'd19151')
    barrel(m,.69,0,1,.85)
    save(m,'lumber')
    m=Mesh()
    for i in range(12):
        a=i*pi/6
        m.tuft(.70*cos(a),.143,.70*sin(a),.196,'847b70',.84,.91,6)
    for sign in [-1,1]:
        m.box(sign*.785,.72,0,.102,1.59,.112,CEDAR,-.19*sign)
        m.box(0,.18,sign*.182,1.056,.167,.163,OAK,.09*sign)
    m.box(0,1.365,0,1.82,.11,.11,WOOD)
    m.box(0,1.204,0,.043,.43,.043,DEEP)
    m.lathe(0,.627,0,[(0,.18),(.13,.37),(.33,.367),(.38,.277)],'37404c')
    m.tube(0,1.03,0,.28,.043,DEEP)
    for j in range(6):
        a=j*pi/3
        m.tuft(.23*cos(a),.42,.24*sin(a),.145,BULB,2.06)
    for side in [-1,1]:
        m.box(1.162*side,.293,0,.39,.22,1.78,WOOD)
        for z in [-.65,.65]:
            m.tube(1.162*side,.149,z,.14,.29,BARK)
    save(m,'fire')


def windmill():
    m=Mesh()
    m.tube(0,.084,0,1.83,.163,'ada185',14)
    m.lathe(0,.12,0,[(0,1.48),(1.63,1.21),(1.92,1.15),(3.52,.91)],'ffe2ad',12)
    for y,r,t,c in [(.36,1.526,.20,CEDAR),(1.89,1.42,.181,OAK),(2.03,1.52,.153,WOOD),
                    (3.54,1.027,.16,CEDAR),(3.71,1.16,.16,GOLD)]:
        m.tube(0,y,0,r,t,c,12)
    entrance(m,0,1.35,PINE)
    for side in [-1,1]:
        window(m,side*.785,1.11,1.09,.41,.62,frame=WOOD)
    for i in range(18):
        a=i*pi/9
        m.tube(1.414*cos(a),2.28,1.414*sin(a),.042,.49,WOOD,6)
    m.lathe(0,3.74,0,[(0,1.36),(.19,1.23),(.84,.53),(1.27,.071)],'ae3925',12)
    for i in range(4):
        m.tube(0,3.82+i*.28,0,1.35-i*.31,.075,'d35834',12)
    m.tube(0,5.1,0,.053,.73,GOLD)
    m.tuft(0,5.49,0,.118,SUN)
    save(m,'mill')
    m=Mesh()
    for i in range(4):
        angle=i*pi/2
        def blade(x,y,w,h,c,z):
            m.box(x*cos(angle)-y*sin(angle),y*cos(angle)+x*sin(angle),z,w,h,.065,c,angle)
        blade(1.02,0,2.05,.114,CEDAR,0)
        blade(1.275,.247,1.50,.416,IVORY,.021)
        blade(1.277,.452,1.59,.044,OAK,.06)
        for j in range(6):
            blade(.576+j*.288,.245,.033,.435,'ce9255',.083)
        blade(1.801,.246,.163,.393,'ce563e',.06)
    m.tuft(0,0,.124,.247,'8d4e34')
    m.tuft(0,0,.284,.139,GOLD)
    save(m,'blades')


def well():
    m=Mesh()
    m.tube(0,.125,0,1.33,.24,'ad9573',12)
    m.tube(0,.581,0,.885,.861,'cabc96',14)
    for y in [.34,.55,.78,.97]:
        m.tube(0,y,0,.952,.048,'927858',14)
    m.tube(0,1.03,0,1.021,.113,IVORY,14)
    m.tube(0,1.095,0,.835,.041,'379cbb',16)
    for side in [-1,1]:
        m.box(side*.967,1.37,0,.14,2.54,.18,WOOD)
        m.box(side*.967,1.34,0,.192,.17,.208,GOLD)
    m.box(0,1.936,0,2.321,.114,.16,WOOD)
    m.box(0,1.675,0,.036,.566,.036,WOOD)
    barrel(m,0,1.114,0,.522)
    gable(m,0,2.39,0,2.53,1.68,.72,'327774','c69a61')
    star(m,0,2.64,.824,.221,GOLD)
    garden(m,-.887,.76,.41)
    save(m,'well')


def townhall():
    m=Mesh()
    block(m,0,.11,0,4.76,.22,3.25,'b69978')
    m.box(0,1.34,-.32,4.26,2.55,2.14,'e8a55f')
    for side in [-1,1]:
        x=side*1.408
        gable(m,x,2.47,-.27,1.814,2.749,.91,'337774','ffebc6')
        window(m,x,1.40,.804,.779,1.10,flowers=True)
        m.box(x,2.27,.82,1.44,.11,.17,IVORY)
        for j in range(3):
            m.box(x+(j-1)*.61,.404,.81,.105,.451,.111,WOOD)
    m.box(0,1.97,.105,1.644,3.74,2.321,'faf0ce')
    entrance(m,0,1.299,SEA)
    for side in [-1,1]:
        m.box(side*.759,2.035,1.28,.102,3.78,.103,'9d4e35')
        m.box(side*.681,1.06,1.59,.135,1.97,.13,'a35739')
    m.box(0,2,1.35,1.916,.21,.811,RUST)
    m.box(0,3.83,.112,2.012,.245,2.78,WOOD)
    gable(m,0,3.93,.155,2.15,2.89,1.24,'286778','ffd590')
    m.tube(0,5.4,0,.042,.71,GOLD)
    star(m,0,5.89,0,.34,GOLD)
    for i in range(16):
        a=i*pi/8
        m.box(.564*cos(a),2.931+.564*sin(a),1.32,.239,.086,.116,'b27837',a+pi/2)
        m.box(.47*cos(a),2.931+.47*sin(a),1.37,.044,.072,.075,SEA,a)
    m.beam((0,2.93,1.388),(.262,3.17,1.388),.06,BARK)
    m.beam((0,2.93,1.388),(-.06,3.36,1.388),.052,BARK)
    star(m,0,4.34,1.519,.31,GOLD)
    save(m,'hall')


def greenhouse():
    m=Mesh()
    block(m,0,.19,0,3.121,.37,2.603,STONE)
    m.box(0,1.13,0,2.81,1.62,2.215,'73b8ae')
    for i in range(5):
        m.box((i-2)*.685,1.20,1.122,.073,1.722,.091,'ffefc5')
        m.box((i-2)*.685,1.20,-1.12,.079,1.722,.101,PALE)
    for y in [.551,1.44,2.063]:
        m.box(0,y,0,2.996,.083,2.36,'f7dfab')
    for side in [-1,1]:
        m.box(side*.725,2.41,0,1.671,.117,2.365,'459b92',-side*.445)
        for j in range(5):
            m.box(side*.725,2.474,(j-2)*.584,1.641,.079,.067,PALE,-side*.445)
        m.face([(-1.48,2.06,side*1.118),(1.48,2.06,side*1.118),(0,2.76,side*1.118)],'87d2bb')
        planter(m,side*.971,.693,1.298,.741,'ff5151')
    entrance(m,0,1.169,'297264')
    m.box(0,2.812,0,.13,.131,2.528,PALE)
    save(m,'glasshouse')


def barn():
    m=Mesh()
    m.box(0,1.21,-.23,2.58,2.4,2.31,'b64733')
    for x in [-1.221,-.701,0,.701,1.221]:
        m.box(x,1.17,.988,.096,2.341,.11,PALE if abs(x)>.78 else OAK)
    gable(m,0,2.38,-.23,3.09,2.91,1.22,'344d60','bc5936')
    m.box(0,.865,1.09,1.66,1.651,.14,'99412b')
    for s in [-1,1]:
        m.box(s*.812,.858,1.166,.108,1.70,.087,IVORY)
        m.box(0,.862,1.185,2.28,.102,.097,IVORY,s*.762)
        m.box(0,1.71,1.16,1.88,.111,.14,IVORY)
    window(m,0,2.661,1.14,.51,.53)
    for i in range(3):
        barrel(m,-.948+i*.522,0,1.638,.762,True)
    save(m,'barn')


def kitchen():
    m=Mesh()
    block(m,0,.074,0,3.929,.145,2.843,'c89d69')
    for side in [-1,1]:
        m.box(1.629*side,1.243,-.719,.115,2.446,.144,WOOD)
        m.tube(side*1.207,1.948,-.692,.16,.368,BULB,8)
        m.tube(side*1.207,2.125,-.692,.179,.069,GOLD,8)
    for i in range(11):
        for side in [-1,1]:
            m.box((i-5)*.35,2.46,-.63+side*.557,.35,.074,1.189,
                  'd6553d' if i%2 else IVORY,tilt=side*.30)
        m.box((i-5)*.35,2.162,.467,.34,.22,.085,'d6553d' if i%2 else IVORY)
    m.box(0,.768,.406,3.32,.151,1.081,WOOD)
    for x in [-1.25,1.25]:
        m.box(x,.45,.406,.18,.661,.65,CEDAR)
    for x in [-1.11,-.385,.385,1.11]:
        m.tube(x,.881,.539,.263,.065,IVORY,12)
        m.tuft(x,.971,.539,.159,'ec8e34',.735)
        m.tube(x,.355,1.241,.31,.463,'985232')
    m.lathe(0,.79,-.646,[(0,.30),(.181,.457),(.476,.43)],'404853')
    m.tube(0,1.273,-.646,.389,.04,'d76632')
    for i in range(8):
        m.tuft(.267*cos(i*pi/4),1.278,-.646+.244*sin(i*pi/4),.082,LEAF if i%2 else 'ffc858')
    save(m,'kitchen')


if __name__=='__main__':
    OUT.mkdir(parents=True, exist_ok=True)
    rng.seed(108)
    landscape()
    altar()
    field()
    produce()
    sites()
    windmill()
    well()
    townhall()
    greenhouse()
    barn()
    kitchen()
