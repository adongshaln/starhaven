"""Four Seasons miniature models, using the valley authors' bevel and pigment kit.
Run with Blender 5.2 --background --factory-startup --python-exit-code 1
--python tools/settlement/build_models.py -- [all|garden|...]. Source deliveries
are only read. These models and the classic scene have independent exports.
"""
from math import cos, sin, pi, tau, sqrt, atan2, exp
import os
from pathlib import Path
from random import Random
import sys
import bpy

ROOT = Path(__file__).resolve().parents[2]
SUPPLY = ROOT / "模型交付"
OUT = Path(os.environ.get("STARHAVEN_MODELS", ROOT / "assets/library/settlement"))
sys.path[:0] = [str(SUPPLY / "common"), str(SUPPLY / "E/source")]
import valley_kit as k
import build_group_e as valley

WHITE, CREAM, DARK, WOOD, LIGHT = 'FAF0CE', 'F5E5BF', '613B2B', 'B87743', 'DCA15D'
GREEN, BLUE, TILE, PEACH, MOSS = '286A60', '276876', 'C95339', 'F69A66', '689E5B'
GLASS, GOLD, LAMP, METAL = 'TownGlass', 'StarBrass', 'Lantern', 'WroughtIron'
STONE, STEEL = '9F9A8C', '48606E'
GROUPS = {}


def asset(group, name=None):
    def add(fn):
        GROUPS.setdefault(group, {})[name or fn.__name__] = fn
        return fn
    return add


def box(x, y, z, w, h, d, color, bevel=.012, rot=(0, 0, 0)):
    return k.add_box((w, h, d), (x, y, z), color, rot_g=rot, bevel=bevel, bevel_seg=1)


def rod(x, y, z, r, height, color, r1=None, steps=12, rot=(0, 0, 0)):
    return k.add_cyl(r, r if r1 is None else r1, height, (x, y, z), color,
                     seg=steps, bevel_caps=min(.005, height*.1, r*.1), rot_g=rot)


def tube(pts, radius, color, n=8):
    return k.add_tube_path(pts, radius, color, seg=n)


def ball(x, y, z, a, b, c, color, seg=10, noise=0, tilt=(0, 0, 0)):
    return k.add_sphere((a, b, c), (x, y, z), color, rot_g=tilt, seg=seg,
                        rings=max(4, seg//2+1), noise=noise, smooth=not noise)


def hoop(x, y, z, radius, thick, color, plane='xz', seg=16):
    def pt(ang):
        a, b = radius*cos(ang), radius*sin(ang)
        return (x+a, y, z+b) if plane=='xz' else ((x+a, y+b, z) if plane=='xy' else (x, y+b, z+a))
    tube([pt(tau*i/seg) for i in range(seg+1)], thick, color)


def star(x, y, z, r, color=GOLD):
    return k.add_star_3d((x, y, z), r, r*.5, .04, 5, color)


@asset('garden')
def riverside():
    # The new river is lined up with the usable banks on the half-metre grid.
    old_stream, old_width = valley.stream_x, valley.lip_half_width
    old_height, old_tint = valley.terrain_height, valley.terrain_face_color
    blend=lambda z:valley.smoothstep(8.8, 15.0, abs(z))
    valley.stream_x=lambda z:10.25+.08*sin(z*.87)+blend(z)*(old_stream(z)-10.25)
    valley.lip_half_width=lambda z:1.73+.032*cos(z*2)+blend(z)*(old_width(z)-1.73)
    def lower_east(x,z):
        power=max(valley.smoothstep(9.3,13.,abs(z)),valley.smoothstep(22.,26.,x))
        value=old_height(x,z)
        return value*power if x>12.5 and value>0 else value
    def ground(x,y,z):
        if -10.12<x<-1.30 and -1.68<z<7.41 and abs(y)<.05:
            return "86B355"
        return old_tint(x,y,z)
    valley.terrain_height=lower_east
    valley.terrain_face_color=ground
    valley.build_terrain()
    valley.build_river_flora()
    # Move complete tree origins before creating their branches and crowns.
    def shift(fn):
        def shifted(origin,*args,**kwargs):
            x,y,z=origin
            if x>12.45 and abs(z)<10.1:
                x+=9.74
                y=lower_east(x,z)-.08
            return fn((x,y,z),*args,**kwargs)
        return shifted
    full,lean,pine=k.add_tree_broadleaf,valley.add_lean_broadleaf,k.add_tree_conifer
    k.add_tree_broadleaf,valley.add_lean_broadleaf,k.add_tree_conifer=map(shift,[full,lean,pine])
    valley.build_forest_framing()
    k.add_tree_broadleaf,valley.add_lean_broadleaf,k.add_tree_conifer=full,lean,pine
    for i in range(8):
        x,z=22.7+.33*sin(i*1.73), -8.8+i*2.65
        if i in [2,3,5]:continue
        valley.add_lean_broadleaf((x, lower_east(x,z), z), .95, [1,0,2,3][i%4], 2500+i)
    for x,z in [(24,-10.2), (22,-11.1),(25,-12), (21.3,-13.7),(24,-14)]:
        k.add_tree_conifer((x, lower_east(x,z)-.1,z), height=4+.5*sin(x), seed=240+int(x+z))
    for i in range(35):
        x,z=-16+i*1.16,10.7+.66*cos(i)
        if abs(x-10.)<2.2 or abs(x)<1.5:continue
        valley.add_lean_flower_cluster((x,lower_east(x,z),z),radius=.47,tone=i%2,seed=403+i)
    valley.stream_x, valley.lip_half_width=old_stream,old_width
    valley.terrain_height,valley.terrain_face_color=old_height,old_tint


@asset('garden')
def bridge():
    valley.build_bridge()
    for o in bpy.data.objects:
        o.location.x-=9.96
        o.location.z+=.016


@asset('garden')
def lantern():
    valley.STREETLAMP_POS=[(0,0)]
    valley.build_streetlamps()


@asset('garden')
def fence():
    box(-.193,.32,0,.11,.64,.11,WOOD,.019)
    box(-.193,.644,0,.123,.048,.122,LIGHT)
    for y in [.205,.48]:
        box(.036,y,0,.445,.084,.064,LIGHT,.009)
        rod(-.19,y,.06,.014,.012,DARK,steps=6,rot=(pi/2,0,0))


@asset('garden')
def sign():
    rod(0,.14,0,.174,.28,STONE,.141,8)
    box(0,.72,0,.105,1.22,.103,WOOD)
    for i in range(3):
        x=(-1)**i
        y=.68+.22*i
        box(x*.07,y,.072,.685,.185,.07,[LIGHT,WHITE,BLUE][i],.017)
        box(.414*x,y,.074,.131,.131,.064,[LIGHT,WHITE,BLUE][i],.007,(0,0,.7854))
        for dx in [-.16,.06]:rod(dx*x,y,.109,.016,.015,GOLD,steps=6,rot=(pi/2,0,0))
    rod(0,1.29,0,.151,.132,BLUE,.03,7)
    ball(0,1.38,0,.042,.042,.042,GOLD)


def paver(index):
    def cobble():
        r=Random(index)
        valley.add_lean_box((.50,.026,.50),(0,.005,0),'DCBD81',bevel=0.,smooth=False)
        if index!=2:
            for x,z,a,b in [[(.021,0,.197,.211)],[(-.022,-.013,.157,.193)],[],[(.086,.09,.136,.126),(-.128,-.09,.085,.103)]][index]:
                valley.add_chamfer_disc(1,.010,(x,.019+r.uniform(0,.002),z),r.choice(['E6CC93','E4C58C','E5C78F','ECD29E']),
                    seg=r.randint(5,8),scale_xz=(a,b),rot_g=(0,r.random()*.8,0),chamfer=.002,smooth=False)
    return cobble

for idx in range(4):asset('garden','tile'+str(idx))(paver(idx))


@asset('garden')
def tree():
    k.add_tree_broadleaf((0,0,0),.79,2,7765)
    valley.add_lean_flower_cluster((.21,0,.30),radius=.25,tone=1,seed=309)


@asset('garden')
def shrub():
    k.add_flower_clump((-.195,0,.025),radius=.264,tone=0,seed=442)
    k.add_flower_clump((.175,0,-.02),radius=.258,tone=1,seed=608)


@asset('garden')
def bench():
    for x in [-.524,.524]:
        box(x,.25,0,.09,.49,.435,GREEN,.022)
        box(x,.568,-.191,.087,.55,.087,GREEN)
        box(x,.545,.048,.069,.069,.354,WOOD)
    for i in range(3):
        box(0,.414,-.11+i*.125,1.436,.078,.117,LIGHT if i==1 else WOOD)
    for y in [.616,.767]:
        box(0,y,-.15,1.44,.14,.076,LIGHT)
        for x in [-.525,.525]:rod(x,y,-.10,.02,.015,GOLD,steps=7,rot=(pi/2,0,0))


@asset('garden')
def arch():
    for x in [-.837,.837]:
        box(x,1,0,.134,1.96,.147,CREAM)
        for y in [.08,.22,1.77,1.89]:
            box(x,y,0,.221,.107,.206,GREEN)
        k.add_lantern_fixture((x,1.64,.145),scale=.62,hanging=True)
        k.add_flower_clump((x,0,0),radius=.21,tone=0,seed=int(463+x*2))
    for z in [-.095,.095]:
        tube([(.84*cos(i*pi/16),1.89+.442*sin(i*pi/16),z) for i in range(17)],.049,WHITE)
    for i in range(15):
        x=.84*cos(pi*i/14)
        y=1.92+.445*sin(pi*i/14)
        ball(x,y,0,.191,.12,.154,[MOSS,'447F5A','96C163'][i%3],6,.13)
        ball(x-.03,y,.141,.062,.064,.055,['FB8F8A','FFECA2','FFF3D0'][i%3],7)
    star(0,2.296,.187,.18)


@asset('garden')
def tuft():
    for i in range(5):k.add_leaf_3d((0,0,0),i*2.18,.65,.205+.06*cos(i),.057,.014,.04,'6C9D35',seg_len=3)


@asset('garden')
def sprig():
    valley.add_lean_flower_cluster((0,0,0),radius=.365,tone=0,seed=702)


@asset('garden')
def undergrowth():
    for i in range(4):
        ball(.52*cos(1.72*i),.235+.09*sin(i),.35*sin(1.72*i),.59,.49,.60,['4A8E64','639E49','99BA56','70B357'][i],7,.13)
    valley.add_lean_flower_cluster((.27,0,.73),radius=.41,tone=1,seed=31)


def wall_base(x,z,w,d,h,tint,frame=WOOD,base=.17):
    box(x,base/2,z,w+.16,base,d+.16,STONE,.043)
    box(x,h/2+base*.5,z,w,h-base,d,tint,.033)
    for y,depth,col in [(base+.057,.10,LIGHT),(h-.07,.14,frame)]:
        box(x,y,z,w+.068,depth,d+.069,col)
    for ix in [-1,1]:
        for iz in [-1,1]:
            box(x+ix*(w/2-.044),h/2,z+iz*(d/2-.044),.128,h,.128,frame)


def roof(x,h,z,w,d,pitch,color,wall=CREAM,stroke=WHITE,seed=1):
    k.add_shingled_gable_roof((x,h,z),w,d,pitch,overhang=.157,
                              eave_thick=.097,roof_hex=color,trim_hex=stroke,
                              wall_hex=wall,tile_rows=5,tile_cols=9,seed=seed)


def stack(x,z,h,y=0,r=.29,body='B4563B',cap=STONE):
    rod(x,y+h*.5,z,r*1.3,h,body,r,10)
    for i in range(6):
        b=i/6
        rod(x,y+h*(.15+.15*i),z,r*(1.34-.32*b),.048,DARK if i%3 else cap,steps=10)
    for dy,rr in [(-.13,1.28),(.025,1.37)]:rod(x,y+h+dy,z,r*rr,.094,cap,steps=10)
    rod(x,y+h+.078,z,r*.86,.017,'392B2C',steps=10)


def crate(x,y,z,s=.48,fruit=None):
    box(x,y+.39*s,z,s*.97,s*.75,s*.97,WOOD,.01)
    for i in [-1,1]:
        for dy in [.13,.37,.62]:
            box(x,y+dy*s,z+i*s*.5,s,s*.2,s*.075,LIGHT,.005)
        for j in [-1,1]:
            box(x+j*s*.46,y+.4*s,z+i*.495*s,s*.12,s*.81,s*.13,WOOD,.009)
    if fruit:
        for i in range(3):
            for j in range(3):
                ball(x+(i-1)*s*.27,y+s*(.778+.022*sin(i*1.7+j)),z+(j-1)*s*.29,
                     s*.155,s*.154,s*.16,fruit[(i+j)%len(fruit)],7)
    else:
        box(x,y+.389*s,z+.553*s,s*1.14,.143*s,.09*s,CREAM,.006,(0,0,.561))


def flowerpot(x,y,z,shade=0):
    rod(x,y+.119,z,.114,.25,TILE,.177,9)
    rod(x,y+.225,z,.19,.058,PEACH,steps=9)
    k.add_flower_clump((x,y+.225,z),radius=.173,tone=shade,seed=502)


def cargo_hook(x,z,height,roll=.76):
    box(x,height*.5,z,.117,height,.143,DARK)
    box(x+.325,height-.19,z,.114,1.08,.117,WOOD,.016,(0,0,-roll))
    box(x+.44,height,z,1.12,.103,.157,WOOD)
    tube([(x+.863,height,z),(x+.863,height-.61,z),(x+.925,height-.72,z),(x+.977,height-.62,z)],.022,METAL,6)


@asset('industry')
def smeltery():
    # Copper cupola with reinforced chimney, glowing brick arch and mixing pipe.
    wall_base(-.515,-.27,2.22,2.14,1.94,'D18A59',DARK)
    roof(-.515,1.94,-.27,2.22,2.14,.74,'436478','D19B65',LIGHT)
    for x in [-1.55,-.55,.516]:box(x,1.00,.846,.08,1.83,.099,DARK)
    for z in [-.824,.18]:
        k.add_recessed_window((-1.63,1.084,z),.515,.65,facing="-X",frame_hex=LIGHT)
    k.add_recessed_window((-.102,1.111,.832),.57,.741,frame_hex=LIGHT)
    k.add_door_entrance((-1.05,.164,.851),.688,1.314,door_hex='395561',frame_hex=LIGHT)
    for x in [-1.404,.31]:
        box(x,2.128,.863,.067,.653,.080,DARK,.008,(0,0,(-1 if x<0 else 1)*.995))
    star(-.515,2.195,.892,.19)
    x,z=1.016,.294
    rod(x,.16,z,.818,.32,STONE,steps=12)
    k.add_lathe([(0,.666),(.3,.715),(1.1,.707),(1.38,.683),(1.91,.398),(2,.385)],
                (x,.22,z),'B5472C',seg=12,smooth=False)
    for y,r in [(.387,.71),(1.296,.72),(1.581,.683),(2.11,.443)]:
        rod(x,y,z,r,.10,METAL,steps=12)
        for i in range(12):ball(x+r*cos(i*tau/12),y,z+r*sin(i*tau/12),.033,.032,.031,GOLD,6)
    stack(x,z,1.44,2.076,.295)
    for i in range(9):
        a=i*pi/8
        box(x+.37*cos(a),.856+.364*sin(a),1.009,.156,.171,.123,'D4B598',.018,(0,0,a))
    for dx in [-.368,.368]:
        for i in range(3):box(x+dx,.451+i*.155,1.014,.147,.138,.143,'D2AF8A')
    box(x,.686,1.031,.536,.609,.057,'411D21',.022)
    for i in range(6):
        ball(x+(i-2.5)*.075,.565,1.089,.053,.138+.067*sin(i*2.34),.044,LAMP,8)
    for y in [.518,.692,.855]:box(x,y,1.127,.529,.034,.035,METAL)
    tube([(.39,1.38,-.693),(1.08,1.38,-.661),(1.11,1.24,-.35)],.109,'AgedCopper',10)
    k.add_barrel((-1.55,0,1.15),.77)
    crate(.08,0,1.36,.481)
    for i in range(4):
        box(.08,.432+.097*(i//2),1.252+(i%2)*.206,.36,.096,.169,'AgedCopper',.028)
    box(1.033,.086,1.285,.846,.143,.354,STONE,.033)


@asset('industry')
def mine_station():
    # Sloping timber headframe with a brass pulley, platform and ore cart.
    box(0,.075,0,2.77,.15,2.27,STONE,.031)
    for side in [-1,1]:
        x=side*.851
        box(x,1.01,-.273,.239,1.874,.241,DARK,.017,(0,0,.136*side))
        box(x,1.00,-.874,.219,1.87,.22,WOOD,.017,(0,0,.136*side))
        for z in [-.273,-.874]:
            for y in [.36,1.58]:box(x+side*(1-y)*.135,y,z,.278,.167,.277,METAL,.012)
        k.add_lantern_fixture((side*.887,1.112,-.058),scale=.85,hanging=True)
    for z in [-.22,-.891]:box(0,1.936,z,2.38,.196,.216,LIGHT)
    for i in range(8):box(0,2.1,-1.08+.142*i,2.59,.112,.134,WOOD)
    for x in [-.36,.36]:
        box(x,2.419,-.522,.138,.767,.133,DARK)
    hoop(0,2.596,-.355,.503,.067,GOLD,'xy',20)
    for i in range(5):box(0,2.596,-.355,.98,.043,.06,METAL,.01,(0,0,i*pi/5))
    rod(0,2.596,-.35,.135,.39,GOLD,steps=10,rot=(pi/2,0,0))
    for x in [-.518,.518]:
        tube([(x,2.6,-.393),(x,1.05,-.31)],.024,DARK)
    for j in range(6):box(0,.185,-.69+.33*j,1.14,.075,.148,WOOD)
    for x in [-.39,.39]:box(x,.241,.054,.070,.062,2.1,STEEL)
    for x in [-.42,.42]:
        for z in [.22,.78]:rod(x,.395,z,.15,.103,METAL,rot=(0,0,pi/2))
    box(0,.648,.49,.899,.408,.962,STEEL,.052)
    for y in [.535,.831]:box(0,y,.49,.962,.07,1.015,GOLD)
    rng=Random(49)
    for i in range(18):
        ball(rng.uniform(-.333,.333),rng.uniform(.831,.964),rng.uniform(.194,.784),
             .125,.112,.134,rng.choice(['B5613F','C7814F','523D39','797574']),6,.21)
    crate(-1.01,.145,.814,.456)
    k.add_barrel((1.07,.15,.573),.81)


@asset('industry')
def shed():
    # Broad open machine bay, skylights, spare wheels and a small work office.
    box(0,.06,0,4.77,.12,3.78,STONE,.041)
    for x in [-2.13,.65,2.13]:
        for z in [-1.62,1.363]:
            box(x,1.15,z,.169,2.18,.169,CREAM)
            box(x,.34,z,.232,.558,.225,WOOD)
    for x in [-2.135,2.135]:
        box(x,1.106,-.105,.121,2.037,3.12,GREEN)
        for i in range(8):box(x*1.031,.804,-1.428+i*.377,.032,1.39,.07,'467F6C')
        for i in [-.916,.03,.916]:
            k.add_recessed_window((x*1.028,1.458,i),.61,.711,'+X' if x>0 else '-X',frame_hex=CREAM)
    box(0,1.11,-1.618,4.27,2.032,.102,GREEN)
    box(1.386,1.102,1.376,1.47,2.054,.142,GREEN)
    roof(0,2.16,-.09,4.44,3.147,.94,'337977','437965',CREAM)
    box(0,2.096,1.552,4.477,.181,.156,WOOD)
    k.add_door_entrance((1.382,.12,1.471),.843,1.449,door_hex='D6944E')
    for j in range(10):
        box(-1.945+j*.259,1.924,1.563,.257,.169,.4,LIGHT if j%2 else WHITE,.013,(.21,0,0))
    for i in range(6):box(0,2.525,1.564,.647,.047,.06,CREAM,.006,(0,0,i*pi/6))
    hoop(0,2.525,1.586,.345,.058,LIGHT,'xy',18)
    rod(0,2.525,1.6,.075,.137,GOLD,steps=9,rot=(pi/2,0,0))
    for i in range(2):
        hoop(-1.984,.534,.24-.23*i,.36,.099,METAL,'yz',18)
    k.add_barrel((1.806,.12,-.994),1.0)
    crate(.86,.12,-.997,.624)


@asset('industry')
def oven():
    # Bakery with a scalloped canvas awning, a side oven and bread shelves.
    wall_base(-.293,-.223,1.8,1.81,1.782,'FFE2A1',WOOD)
    roof(-.293,1.789,-.223,1.844,1.886,.733,'BD5363','FFD69A')
    k.add_recessed_window((-1.209,1.03,-.3),.81,.714,'-X',shutter_hex=BLUE,flowerbox=True)
    k.add_recessed_window((-.484,1.117,.718),1.144,.688,frame_hex=WHITE)
    for i in range(10):
        x=-1.212+i*.196
        tint=['FDF0CD','CF6356'][i%2]
        box(x,1.663,.94,.196,.073,.732,tint,.012,(.326,0,0))
        ball(x,1.545,1.254,.1,.131,.04,tint,8)
    box(-.375,.447,.967,1.59,.623,.447,WOOD,.026)
    box(-.375,.765,.97,1.706,.079,.556,LIGHT)
    for x in [-.855,-.385,.114]:
        for z in [.874,1.115]:
            ball(x,.88,z,.195,.099,.105,'E69841',10)
            for dx in [-.09,0,.09]:box(x+dx,.97,z,.023,.013,.108,'FDD387',.004,(0,.323,0))
    rod(.919,.52,-.188,.45,1.017,'B1583B',steps=10)
    ball(.913,1.132,-.19,.465,.426,.482,'E99159')
    stack(.903,-.287,1.39,1.14,.186,body='AD533F',cap=CREAM)
    k.add_door_entrance((-.355,.158,-1.143),.819,1.337,'-Z',door_hex='3D846E')
    flowerpot(.857,0,.86)
    ball(-.29,2.069,.795,.337,.149,.079,'D88537',10,tilt=(0,0,.235))


@asset('industry')
def compost():
    for i in range(7):box(0,.051,-.847+i*.267,1.951,.109,.24,WOOD)
    for x in [-.451,.451]:
        for a in [-1,1]:
            for j in range(4):
                box(x,.198+j*.196,.588*a,.873,.13,.076,LIGHT if j%2 else WOOD)
                box(x+a*.41,.198+j*.196,0,.069,.127,1.155,WOOD)
        for z in [-.584,.58]:
            for dx in [-.391,.391]:box(x+dx,.523,z,.076,.911,.076,GREEN)
        for i in range(6):
            ball(x+.141*cos(i),.647,.36*sin(i),.232,.20+.08*sin(i),.236,
                 ['77A83E','528642','CF923D'][i%3] if x<0 else DARK,6,.14)
    box(0,1.2,-.628,.086,1.557,.086,DARK)
    box(0,1.695,-.55,.76,.477,.082,GREEN)
    for i in [-1,1]:ball(i*.088,1.712,-.487,.074,.144,.038,'B9D452',8,tilt=(0,0,-i*.63))
    k.add_flower_clump((.395,.116,.777),radius=.235,tone=1,seed=459)


@asset('coast')
def dorm():
    # A stepped L-shaped lodge with shared balcony and a blush gabled stairwell.
    wall_base(.702,-.356,2.301,2.474,3.069,'F1C48F',GREEN)
    roof(.702,3.069,-.356,2.34,2.542,.745,'347D74','FADAAA')
    wall_base(-1.199,-.158,1.535,2.882,3.493,'E89076',WHITE)
    roof(-1.199,3.493,-.158,1.566,2.932,.793,'AB4143','E67F68')
    k.add_door_entrance((-1.21,.161,1.299),.863,1.358,door_hex='356860')
    for i in range(4):box(-1.20,.027+i*.043,1.75-i*.11,1.275-i*.06,.066,.251,'BBAE96')
    k.add_recessed_window((-1.206,2.46,1.296),.766,.885,shutter_hex=GREEN,flowerbox=True,seed=15)
    star(-1.19,3.668,1.351,.196)
    for i in [-.041,.696,1.445]:
        for y in [1.023,2.437]:k.add_recessed_window((i,y,.904),.497,.81,frame_hex=WHITE)
    for x,z0,side in [(-1.983,-.13,'-X'),(1.87,-.34,'+X')]:
        for z in [-.635,.635]:
            for y in [.957,2.372]:
                k.add_recessed_window((x,y,z0+z),.55,.8,side,flowerbox=y<1.1,seed=int(y*12+x))
    box(.715,1.715,1.123,2.471,.159,.796,WOOD)
    box(.715,2.221,1.499,2.473,.07,.093,WHITE)
    for i in range(15):
        box(-.445+i*.163,1.987,1.502,.053,.461,.052,WHITE)
    for x in [-.42,1.838]:
        box(x,.872,1.396,.106,1.696,.106,GREEN)
        flowerpot(x,0,1.635)
    for z in [-.71,.315]:
        tube([(-1.98,3.37,z),(-2.058,2.06,z),(-2.058,.18,z)],.029,'AgedCopper')
    stack(.922,-1.182,.909,3.17,.17)
    for j in range(3):box(.18+j*.379,1.98,1.53,.307,.444,.044,[PEACH,BLUE,'F0B2B1'][j],.017)


def beacon(x,y,z,scale=1,paint=TILE):
    def part(at,h,r,r2,color):
        rod(x,y+at*scale,z,r*scale,h*scale,color,r2*scale,12)
    for i in range(5):
        part(i*.373+.183,.38,.49-.038*i,.454-.038*i,WHITE if i%2==0 else paint)
    part(.092,.189,.607,.55,STONE)
    part(1.891,.106,.506,.536,BLUE)
    part(2.158,.51,.25,.25,LAMP)
    for j in range(8):
        a=tau*j/8
        for d,h,o in [(.291,.464,2.174),(.437,.242,2.065)]:
            rod(x+d*cos(a)*scale,y+o*scale,z+d*sin(a)*scale,.024*scale,h*scale,METAL,steps=6)
    hoop(x,y+2.184*scale,z,.44*scale,.017*scale,GOLD)
    part(2.563,.341,.488,.043,BLUE)
    ball(x,y+2.781*scale,z,.073*scale,.08*scale,.071*scale,GOLD)
    for j in range(2):
        ball(x,y+(.603+j*.73)*scale,z+(.426-.067*j)*scale,.083*scale,.092*scale,.048*scale,GLASS,8)


@asset('coast')
def pier():
    # Negative Z meets dry land, positive Z extends over the water.
    for j in range(19):
        x=.21 if j>12 else 0
        box(x,.087,-1.839+j*.197,3.376 if j>12 else 3.758,.13,.182,[LIGHT,WOOD,'BD824D','CA975A'][j%4],.019)
    for x in [-1.67,1.67]:
        for z in [-1.675,-.13,1.59]:
            rod(x,-.055,z,.131,1.341,WOOD,steps=9)
            for y in [.375,.437,.499]:rod(x,y,z,.15,.062,CREAM,steps=9)
            rod(x,.624,z,.155,.062,DARK,steps=9)
        for z in [-1.68,-.13]:
            tube([(x,.382,z),(x,.222,z+.8),(x,.395,z+1.624)],.034,DARK)
    beacon(-1.034,.152,-.781,1.17)
    crate(.932,.156,-1.26,.652)
    crate(1.33,.156,-.528,.462,['C5402F','EDAD34','ED6C41'])
    k.add_barrel((.754,.161,-.483),scale=.812)
    for j in range(3):hoop(.935,.192+j*.044,.82,.295,.028,'F5D49D')
    hoop(-1.18,.245,1.097,.24,.064,'DF4837')
    for j in range(4):
        box(-1.18+.241*cos(j*pi/2),.245,1.097+.241*sin(j*pi/2),.143,.14,.115,WHITE,.033)
    for x in [-1.667,1.667]:
        rod(x,.928,1.59,.051,.725,DARK,steps=8)
        k.add_lantern_fixture((x,1.321,1.59),.653)


@asset('coast')
def boat():
    # Curved hull tapers at each end, with a painted sheer line and brass prow.
    for base,h,a,b,col in [(-.20,.25,.65,.87,'254655'),(.021,.29,.88,1.0,'287985'),(.187,.089,.992,1.02,WHITE),(.265,.079,1.02,1.05,TILE)]:
        k.add_lathe([(0,a),(h,b)],(0,base-h*.5,0),col,seg=18,scale_xz=(.755,1.691),smooth=False)
    k.add_lathe([(0,1.0),(.048,1.0)],(0,.292,0),WOOD,seg=18,scale_xz=(.7,1.609))
    for i in range(10):
        z=-1.395+i*.316
        box(0,.344,z,sqrt(max(.008,1-(z/1.584)**2))*1.301,.03,.293,LIGHT if i%2 else 'D2904A',.013)
    box(0,.816,-.319,1.104,.925,1.185,'FFF1D1',.05)
    for x in [-.566,.566]:
        for z in [-.595,-.063]:k.add_recessed_window((x,.921,z),.324,.40,'-X' if x<0 else '+X',frame_hex=BLUE)
        for z in [-.763,.071,.718]:hoop(x*1.32,.243,z,.133,.043,METAL,'yz')
    k.add_recessed_window((0,.934,.292),.857,.453,frame_hex=BLUE,cols=3)
    box(0,1.343,-.296,1.339,.144,1.414,BLUE,.067)
    box(0,1.417,-.296,1.287,.055,1.398,WHITE,.029)
    rod(.236,1.628,-.589,.102,.484,'C84E37',steps=10)
    rod(.236,1.834,-.589,.121,.133,METAL,steps=10)
    rod(0,1.832,-.012,.033,.835,LIGHT,steps=8)
    box(.23,2.093,-.023,.451,.202,.038,'F39B2E',.013,(0,-.1,-.08))
    ball(0,2.25,0,.065,.062,.062,LAMP)
    crate(.083,.357,.835,.513)
    for s in [-1,1]:
        pts=[(s*.615,.649,.23),(s*.546,.625,.923),(s*.292,.623,1.377),(0,.623,1.506)]
        tube(pts,.021,WHITE)
        for x,y,z in pts[:-1]:rod(x,.51,z,.019,.292,METAL,steps=7)


@asset('coast')
def observatory():
    rod(0,.143,0,1.343,.286,STONE,steps=14)
    rod(0,1.023,0,1.219,1.68,'F6CE94',1.097,14)
    for i in range(10):
        a=i*tau/10
        x,z=1.156*sin(a),1.156*cos(a)
        if i:box(x,1.059,z,.40,.753,.141,WHITE,.029,(0,a,0))
        if i:box(x*1.052,1.059,z*1.052,.314,.654,.09,GLASS,.016,(0,a,0))
        rod(1.238*sin(a),2.061,1.238*cos(a),.025,.372,METAL,steps=6)
    hoop(0,2.245,0,1.254,.031,GOLD)
    rod(0,1.876,0,1.368,.125,BLUE,steps=16)
    for i in range(3):
        rod(0,1.978+.077*i,0,1.095-.058*i,.093,'AgedCopper',steps=16)
    ball(0,2.145,0,1.02,.919,1.021,'28717A',18)
    for j in range(6):
        a=j*pi/6
        tube([(cos(a)*cos(i*pi/18)*1.011,2.18+sin(i*pi/18)*.911,sin(a)*cos(i*pi/18)*1.011) for i in range(19)],.018,GOLD)
    for dx in [-.216,.216]:
        tube([(dx,2.19+.876*sin(i*pi/14),.99*cos(i*pi/14)) for i in range(15)],.047,CREAM)
    k.add_door_entrance((0,.163,1.175),.627,1.237,door_hex=GREEN)
    for t,r,l,col in [(.714,.167,1.067,DARK),(1.249,.203,.292,GOLD),(1.406,.161,.079,'44748C'),(.843,.191,.072,GOLD)]:
        rod(0,2.443+.574*t,.092+.819*t,r,l,col,steps=14,rot=(.96,0,0))
    rod(0,3.172,0,.029,.433,GOLD)
    star(0,3.461,0,.173)


@asset('coast')
def hub():
    wall_base(.758,-.413,1.702,2.47,2.216,'F4C075',DARK)
    roof(.758,2.201,-.413,1.741,2.491,.653,'4C6F76','ECB56B')
    k.add_door_entrance((.802,.158,.855),.888,1.437,door_hex='3A6965')
    for z in [-.96,.04]:k.add_recessed_window((1.641,1.121,z),.661,.812,'+X')
    for i in range(10):box(-1.006,.148,-1.46+i*.323,1.804,.296,.303,LIGHT)
    for z in [-1.526,1.248]:
        for x in [-1.753,-.208]:box(x,.998,z,.139,1.977,.131,WOOD)
    for i in range(7):
        box(-.945,1.984,-1.486+i*.452,2.017,.113,.448,WHITE if i%2 else BLUE,.014,(0,0,.12))
    for x,z in [(-1.358,-1.003),(-.553,-1.002),(-.629,-.173),(-1.345,.509)]:
        crate(x,.301,z,.641)
        if z<-.5:crate(x,.813,z,.503)
    cargo_hook(-1.252,1.631,1.501)
    k.add_barrel((1.415,.007,1.294),.916)
    star(.755,2.283,.906,.148)


@asset('coast')
def outpost():
    wall_base(-.14,-.289,2.946,2.6,1.924,'F7D4A0',WOOD)
    roof(-.14,1.924,-.289,2.975,2.61,.915,'279383','FFD9A5')
    k.add_door_entrance((-.582,.17,1.045),.877,1.39,door_hex='466E88')
    k.add_recessed_window((.648,1.13,1.041),.58,.749,flowerbox=True)
    beacon(1.45,0,-.941,1.253,BLUE)
    k.add_barrel((-1.264,0,1.55),1.05)
    crate(.87,0,1.572,.781)
    crate(1.634,0,1.439,.571,['DF6036','E8A138'])


def seedling(name,x,z,s,idx,young=False):
    def leaf(i,y,sweep,reach,w,col,curl=.29):
        k.add_leaf_3d((x,y*s,z),i*2.39+idx,sweep,reach*s,w*s,.016*s,curl,col,seg_len=4)
    foliage=['41843C','67A33B','90BF36','509A53','85B431']
    if name=='bean':
        rod(x,.385*s,z,.027*s,.82*s,LIGHT,.021*s,6)
        tube([(x+.035*sin(i*1.41),i*.075*s,z+.045*cos(i*1.41)) for i in range(11)],.016*s,'4B9143',5)
        for j in range(7):leaf(j,.12+j*.091,.34,.27,.209,foliage[j%5],.24)
        for i in range(3):
            a=2.1*i+.331*idx
            ax,az=x+.165*s*sin(a),z+.174*s*cos(a)
            y=(.454+i*.118)*s
            tube([(x,y+.052*s,z),(ax,y,az)],.011*s,'5B9231',5)
            if young:
                for j in range(3):ball(ax+.04*cos(j*2.1),y+.04*sin(j*2.1),az,.042,.047,.038,'F5D6DD',6)
            else:
                pts=[(ax+.037*sin(i*pi/5)*s,y-.059*i*s,az+.028*i*s) for i in range(6)]
                tube(pts,[v*s for v in [.018,.053,.061,.055,.04,.004]],'ABCF3A',6)
                for bx,by,bz in pts[1:4]:ball(bx,by,bz,.058*s,.061*s,.059*s,'A5CB41',6)
    elif name=='corn':
        rod(x,.657*s,z,.043*s,1.326*s,'5F8E39',.021*s,7)
        for i in range(7):leaf(i,.145+i*.136,.54,.432,.143,foliage[i%5],.473)
        if not young:
            for sign in [-1,1]:
                ax,az=x+.097*s*sign,z+.077*s
                by=(.87 if sign==1 else .659)*s
                ball(ax,by,az,.106*s,.192*s,.091*s,'F8B626',10,tilt=(0,0,-.254*sign))
                for p in range(3):
                    for j in range(4):
                        yy=(j-1.5)*.061*s
                        ball(ax+(p-1)*.046*s+yy*.22*sign,by+yy,az+.083*s,.027*s,.035*s,.023*s,
                             'FFDE58' if (p+j)%2 else 'F5CB35',6)
                k.add_leaf_3d((ax,by-.165*s,az),0 if sign==1 else pi,1.096,.281*s,.114*s,.01*s,.21,'80AA28',4)
        for j in [-1,0,1]:
            tube([(x,1.2*s,z),(x+j*.094*s,(1.437-.05*abs(j))*s,z-.015)], [.026*s,.006*s], 'E8BC58',5)
    elif name=='radish':
        k.add_lathe([(-.059,.021),(.032,.144),(.155,.179),(.226,.155),(.273,.087)],
                    (x,0,z),'FFF4D8',seg=10,scale_xz=(s,s))
        ball(x,.235,z,.142*s,.067,.142*s,'C5CF73',8)
        for i in range(7):leaf(i,.219/s,.568+.17*(i%3),.361,.18,foliage[(i+2)%5])
    elif name=='spinach':
        for j in range(11):
            a=j*2.399+idx
            tilt=.589+.071*j
            size=(.33-.01*j)*s
            u=size*cos(tilt)*.72
            v=size*sin(tilt)*.72
            bx,bz=x+u*cos(a),z-u*sin(a)
            leaf(j,.035,tilt,.347,.24,foliage[(j+1)%5],.048)
            tube([(x,.022,z),(bx,v+.095*s,bz)],.006*s,'C0D974',4)
        ball(x,.237*s,z,.067*s,.143*s,.071*s,'AECB5E',7)


def crop_model(name,stage):
    def build():
        if stage=='sample':
            seedling(name,0,0,1.19,1)
        else:
            rng=Random(9511)
            for i in range(9):
                x,z=.757*(i%3-1),.703*(i//3-1)
                seedling(name,x,z,rng.uniform(.91,1.05)*(.593 if stage=='young' else 1),i,stage=='young')
    return build

for name in ['bean','corn','radish','spinach']:
    for phase,model in [('ripe',name),('young',name+'_young'),('sample','sample_'+name)]:
        asset('harvest',model)(crop_model(name,phase))


@asset('harvest')
def tractor(parked=True):
    # A compact vermilion tractor, +Z is forward. Paired chevrons on each tire.
    box(0,.539,-.06,.74,.293,1.981,'35505A',.049)
    box(0,.928,.419,.783,.546,1.078,'D54A37',.1)
    box(0,.817,.446,.823,.109,1.078,'FEBD42',.044)
    box(0,.925,.976,.543,.378,.07,'353E42',.027)
    for i in range(6):box(0,.787+i*.053,1.024,.484,.022,.034,CREAM,.008)
    box(0,.58,1.039,1.117,.14,.175,STEEL,.024)
    for side in [-1,1]:
        rod(.309*side,1.077,1.026,.084,.078,LAMP,rot=(pi/2,0,0))
        for z,rad in ([(-.637,.449),(.671,.284)] if parked else []):
            x=.548*side
            y=rad+.06
            for dx,r,l,c in [(0,1,.287,'293638'),(.146,.636,.044,'D64328'),(.164,.475,.05,CREAM),(.199,.182,.067,METAL)]:
                rod(x+side*dx,y,z,rad*r,l,c,steps=20,rot=(0,0,pi/2))
            for i in range(14):
                a=i*tau/14
                box(x,y+rad*sin(a),z+rad*cos(a),.297,.22*rad,.091,'344343',.011,(-a,0,0))
        box(.547*side,1.147 if not parked else 1.042,-.622,.425,.109,1.075,'D64D35',.039)
        if parked:
            box(.422*side,1.412,-.944,.066,1.034,.065,STEEL,.011)
            rod(.419*side,2.112,-.754,.059,.113,LAMP,steps=8)
        else:
            rod(.617*side,1.245,-1.021,.053,.073,LAMP,steps=8)
    if parked:
        box(0,1.973,-.578,1.088,.132,1.062,'FBCE7B',.042)
    else:
        rod(0,1.067,-1.018,.086,.951,'E4AE54',steps=11,rot=(0,0,pi/2))
        for sign in [-1,1]:
            rod(.336*sign,1.067,-1.018,.097,.078,WOOD,steps=11,rot=(0,0,pi/2))
    box(0,.936,-.593,.49,.107,.434,DARK,.047)
    box(0,1.077,-.832,.489,.287,.114,DARK,.041,(-.13,0,0))
    tube([(0,1.037,-.098),(0,1.249,-.277)],.024,METAL)
    hoop(0,1.263,-.27,.17,.027,METAL)
    rod(-.22,1.452,.449,.056,.629,METAL,steps=8)
    rod(-.22,1.773,.449,.083,.05,STEEL,steps=8)
    box(0,.27,-1.123,1.75,.094,.168,BLUE,.013)
    for j in range(8):box(-.754+j*.212,.178,-1.20,.069,.213,.108,STEEL,.012,(.18,0,0))


@asset('tractor_parts')
def working_tractor():
    tractor(False)


def rubber(rad):
    def build():
        for dx,r,l,c in [(0,1,.287,'273238'),(.146,.636,.044,'D64328'),(.164,.475,.05,CREAM),(.199,.182,.067,METAL)]:
            rod(dx,0,0,rad*r,l,c,steps=20,rot=(0,0,pi/2))
        for i in range(16):
            a=i*tau/16
            box(0,rad*sin(a),rad*cos(a),.297,.254*rad,.097,'344343',.011,(-a,0,0))
        for i in range(6):
            a=i*pi/3
            ball(.193,rad*.322*sin(a),rad*.322*cos(a),.017,.02,.02,METAL,6)
    return build


asset('tractor_parts','wheel_back')(rubber(.449))
asset('tractor_parts','wheel_front')(rubber(.284))


def sprinkler(tier):
    def build():
        rod(0,.082,0,.224,.15,STONE,steps=8)
        rod(0,.329,0,.085,.585,'AgedCopper',.057,8)
        for y in [.159,.512,.668]:rod(0,y,0,.115,.086,GOLD,steps=10)
        ball(0,.602,0,.149,.16,.148,['E17E46',BLUE,'3C8551'][tier])
        for i in range(2+tier):
            a=tau*i/(2+tier)
            tube([(0,.645,0),(.184*cos(a),.652,.184*sin(a)),(.284*cos(a),.743,.284*sin(a))],
                 [.046,.039,.055],GOLD,6)
        if tier==2:
            hoop(0,.81,0,.163,.026,TILE)
            rod(0,.807,0,.057,.122,DARK)
    return build

for index in range(3):asset('harvest','spray'+str(4<<index))(sprinkler(index))


@asset('harvest')
def foundation():
    for x in [-1,1]:
        for z in [-1,1]:
            box(x,.76,z,.118,1.51,.114,WOOD)
            for y in [.226,.72,1.21]:rod(x,y,z,.103,.108,CREAM,steps=8)
        for y in [.272,1.286]:
            box(x,y,0,.061,.124,2.079,LIGHT)
    for z in [-1,1]:
        box(0,1.286,z,2.089,.098,.061,LIGHT)
        box(0,.779,z,2.234,.094,.063,WOOD,.013,(0,0,.451))
    for i in range(6):box(.217,.112+.12*i,.467,1.615-.057*i,.112,.335,LIGHT)
    crate(-.54,0,-.517,.714)
    k.add_barrel((.523,0,-.68),.984)
    box(.912,1.67,-1.006,.53,.295,.055,TILE)
    star(.899,1.683,-.962,.13)


@asset('harvest')
def sluice():
    box(0,.057,0,3.506,.095,.36,'379FA5')
    for z in [-.186,.186]:
        for i in range(5):box(-1.4+.7*i,.113,z,.688,.201,.088,'C9B699',.018)
    for i in range(5):box(.71*i-1.511,.118,.051*sin(i),.143,.009,.034,'B8DED6',.004)


@asset('fields')
def aspen():
    valley.add_lean_broadleaf((0,-.12,0),scale=1.22,palette_idx=0,seed=826)


@asset('fields')
def fir():
    k.add_tree_conifer((0,-.097,0),height=4.07,seed=116)


@asset('fields')
def birch():
    k.add_lathe([(0,.169),(.52,.127),(2.76,.076),(3.602,.045)],(0,-.106,0),'F7F1D6',seg=7)
    for i in range(8):
        a=i*2.4
        ball(.098*cos(a),.28*i+.157,.098*sin(a),.063,.044,.061,'645646',6)
    for i in range(3):
        tube([(0,1.12+i*.32,0),(.37*cos(i*tau/3),2+i*.42,.47*sin(i*tau/3))],[.077,.035],'F8ECDC',5)
        ball(.39*cos(i*tau/3),2.26+i*.42,.44*sin(i*tau/3),.69,.795,.626,['73A644','9FBC49','A8C655'][i],8,.124)
    ball(.042,3.467,-.139,.678,.787,.601,'CFE66A',8,.154)


@asset('fields')
def rock():
    ball(0,.23,0,.774,.607,.716,'8B9580',6,.264)
    ball(.53,.132,.301,.308,.417,.394,'A7AA99',7,.149)
    ball(-.173,.581,-.045,.48,.211,.538,'6C964C',7,.174)


@asset('fields')
def stump():
    rod(0,.256,0,.442,.573,'865536',.361,8)
    for i in range(6):
        a=i*tau/6.
        tube([(.64*sin(a),0,.64*cos(a)),(.199*sin(a),.198,.199*cos(a))],[.071,.187],DARK,6)
    rod(0,.551,0,.295,.018,'DCA45E',steps=8)
    hoop(0,.566,0,.147,.015,WOOD,seg=9)
    valley.add_lean_flower_cluster((.363,0,-.293),radius=.31,tone=0,seed=738)


@asset('fields')
def banner():
    rod(0,.114,0,.335,.32,STONE,.291,8)
    rod(0,1.53,0,.096,3.12,LIGHT,.073,8)
    rod(0,3.04,0,.108,.084,GOLD)
    ball(0,3.15,0,.094,.103,.092,GOLD)
    for i in range(6):
        box(.125+i*.233,2.622-.099*cos(.74*i),.081*sin(i*.9),.247,.658,.049,
            '27817C' if i<5 else CREAM,.018,(0,-.281*cos(.9*i),0))
    star(.663,2.615,.151,.225,WHITE)
    k.add_lantern_fixture((-.151,1.67,0),scale=1.03)


@asset('fields')
def reed():
    for i in range(9):
        a=i*2.41
        x,z=.116*cos(a),.086*sin(a)
        k.add_leaf_3d((x,0,z),a,.969,.59+.153*sin(i),.104,.013,.174,'69993F',4)
        if i%3==1:
            tube([(x,0,z),(x*1.09,.745,z*1.11)],.017,'547743',5)
            rod(x*1.09,.743,z*1.11,.046,.263,'9E5934',.038,6)


@asset('fields')
def wooden_gate():
    for side in [-1,1]:
        x=side*1.18
        box(x,1.46,0,.173,2.94,.182,WOOD,.024)
        box(x,.228,0,.304,.452,.346,STONE,.029)
        k.add_lantern_fixture((x,2.16,.188),scale=1.147)
        box(x*.77,2.512,0,.14,.937,.139,LIGHT,.015,(0,0,side*.73))
        k.add_flower_clump((x-.07,0,.289),radius=.373,tone=0,seed=int(476+x))
    box(0,2.806,0,3.2,.232,.196,LIGHT)
    box(0,3.041,0,2.14,.647,.235,BLUE,.034)
    for i in [-1,0,1]:star(i*.509,3.074,.147,.198 if i==0 else .121)
    for side in [-1,1]:
        box(0,3.467,.117*side,2.392,.085,.392,GREEN,.024,(side*.47,0,0))
    box(0,3.554,0,2.432,.081,.101,GOLD,.013)


@asset('fields')
def surveying():
    for side in [-1,1]:
        box(side*.738,.677,0,.109,1.302,.115,WOOD,.011)
        box(side*.738,1.401,0,.146,.228,.138,WHITE)
    box(0,1.034,0,1.707,.682,.165,LIGHT,.044)
    box(0,1.034,.087,1.554,.579,.029,BLUE,.018)
    box(0,1.404,0,1.894,.094,.319,WOOD,.019)
    for i in [-1,1]:rod(i*.7,1.046,.123,.034,.034,GOLD,steps=6,rot=(pi/2,0,0))
    valley.add_lean_flower_cluster((.663,0,.082),.382,1,803)


@asset('school')
def classroom():
    # Cutaway classroom, with three usable bookcases and a raised oak dais.
    rng=Random(892)
    box(0,-.173,0,10.142,.31,7.07,DARK,.095)
    for j in range(22):
        box(0,-.013,-3.339+j*.318,10,.039,.313,rng.choice(['E1AD6D','D9A263','DDA16D']),.006)
    box(0,1.825,-3.403,10.07,3.661,.163,'F8E5BE',.025)
    for i in range(40):box(-4.873+i*.25,.517,-3.304,.24,1.043,.101,'799F89',.007)
    box(0,1.052,-3.22,10.06,.082,.094,GREEN)
    box(0,3.608,-3.238,10.14,.196,.249,DARK,.033)
    for x in [-4.867,-3.072,3.072,4.867]:box(x,1.754,-3.237,.135,3.58,.127,WOOD)
    box(0,.092,-2.402,6.291,.18,1.701,WOOD,.037)
    box(0,1.889,-3.164,5.607,1.883,.171,LIGHT,.048)
    box(0,1.896,-3.064,5.396,1.697,.061,'235643',.018)
    box(0,1.013,-3.004,5.729,.127,.234,WOOD)
    box(-1.361,1.119,-3.002,.253,.087,.119,'335175')
    for i in range(3):
        rod(1.413+i*.261,1.098,-3,.024,.229,[WHITE,'94DFD2','E9AAAD'][i],steps=7,rot=(0,0,pi/2))
    rod(0,3.197,-3.14,.302,.149,GOLD,steps=18,rot=(pi/2,0,0))
    rod(0,3.197,-3.058,.255,.042,WHITE,steps=18,rot=(pi/2,0,0))
    box(.024,3.254,-3.021,.013,.149,.014,DARK,.003,(0,0,-.332))
    box(-.057,3.198,-3.009,.121,.024,.024,DARK,.003)
    for side in [-1,1]:
        x=side*3.977
        box(x,1.115,-2.973,1.525,2.226,.608,WOOD)
        for j in range(4):
            box(x,.401+j*.512,-2.617,1.339,.435,.128,DARK)
            for i in range(8):
                h=rng.uniform(.239,.428)
                box(x-.563+i*.153,.188+j*.512+h/2,-2.542,.127,h,.161,
                    rng.choice(['51718D','CC5839','E9BA5D','F7E5B8','87AC79','56959A']),.01,(0,0,.04))
        flowerpot(x+side*.415,2.232,-2.968,int(side>0))
        rod(x-side*.22,2.347,-2.845,.084,.213,CREAM)
        k.add_lantern_fixture((x-side*.22,2.579,-2.84),1.527)
    for z in [-2.199,.284,2.338]:
        box(-4.944,1.796,z,.167,3.448,.203,WOOD)
    for z in [-1.073,1.277]:
        box(-4.976,1.772,z,.09,3.482,2.247,CREAM)
        k.add_recessed_window((-4.879,2.076,z),1.953,2.318,'+X',cols=3,rows=3)
    for side in [-1,1]:
        for row in range(3):
            x=side*3.677
            z=-1.161+row*1.599
            for dx in [-.566,.565]:
                for dz in [-.234,.232]:box(x+dx,.322,z+dz,.063,.649,.064,STEEL)
            box(x,.67,z,1.433,.092,.734,LIGHT,.026)
            box(x,.553,z+.239,1.276,.153,.142,WOOD)
            box(x+.276,.732,z,.501,.049,.34,BLUE,.01,(0,-.178,0))
            box(x+.264,.768,z,.463,.02,.327,WHITE,.003,(0,-.178,0))
    box(.04,.016,-.062,4.36,.038,2.885,'6B9E89',.034)
    box(.04,.035,-.062,4.101,.019,2.643,'91B39B',.024)


@asset('school')
def examination():
    for dx in [-1.307,1.319]:
        for dz in [-.348,.33]:
            box(dx,.34,dz,.093,.67,.102,WOOD)
    box(0,.636,0,2.877,.145,.925,DARK,.031)
    box(0,.716,0,2.978,.094,.981,LIGHT,.037)
    for i in range(3):
        yaw=-.132+.19*i
        x=-.509+i*.457
        box(x,.785,0,.382,.018,.508,WHITE,.006,(0,yaw,0))
        for j in range(5):
            shift=.17-j*.078
            box(x+sin(yaw)*shift,.798,cos(yaw)*shift,.287,.007,.009,'99B1A9',.001,(0,yaw,0))
        box(x-.075,.799,-.14,.146,.01,.026,BLUE,.001,(0,yaw,0))
    for j in range(3):
        box(-1.059,.801+.086*j,-.035,.399,.075,.32,[BLUE,'BA5154','548569'][j],.007,(0,j*.136,0))
        box(-1.046,.801+.086*j,-.027,.364,.046,.328,'FFE7C3',.003,(0,j*.136,0))
    rod(.696,.809,-.176,.082,.054,TILE,steps=11)
    rod(.696,.866,-.176,.032,.128,DARK,steps=9)
    ball(.696,.932,-.176,.051,.037,.057,GOLD)


@asset('school')
def pass_stamp():
    rod(0,.021,0,.157,.038,TILE,steps=16)
    rod(0,.044,0,.128,.026,'FED274',steps=16)
    star(0,.06,0,.113,TILE).rotation_euler.rotate_axis('X',-pi/2)


def crystal(x,y,z,s,outer,cap,rot=(0,0,0),facets=6):
    k.add_lathe([(0,.123*s),(.20*s,.179*s),(.588*s,.154*s),(.842*s,.016*s)],
        (x,y,z),outer,seg=facets,smooth=False,rot_g=rot)
    # Tiny mineral veins around the stalk.
    if cap:rod(x,y+.036*s,z,.198*s,.072*s,cap,steps=facets)


def vein(tone):
    def model():
        rng=Random(404)
        for i in range(16):
            a=i*tau/16.
            b=rng.uniform(.34,.65)
            ball(.725*cos(a),.168,.596*sin(a),b,.296+sin(a*2.7)*.149,b*.748,
                 rng.choice(['585268','585365','646678','615F64','807474']),7,.185)
        ball(0,.332,-.052,.941,.577,.84,'797078',7,.136)
        palette={
            'copper':['D65E36','F78848','FFA766','D6743E','B95333'],
            'iron':['B26451','E5977B','DFBA93','99513F','9CA3A1'],
            'quartz':['5FCBD4','9FECD9','7CD4C2','B6D9DD','5C99E8'],
            'coal':['343446','27303D','39465A','565562','37354B']
        }[tone]
        for i in range(11):
            a=i*2.399
            r=rng.uniform(.19,.814)
            x,z=r*cos(a),r*sin(a)*.88
            y=.449 if r<.42 else .248
            s=1.0+rng.random()*.481-(r-.42)*1.12
            if tone in ['quartz','copper']:
                crystal(x,y,z,s*(1.26 if tone=='quartz' else .976),palette[i%5],None,(z*.816,0,-x*.572),6 if tone=='quartz' else 5)
            else:
                ball(x,y+.364,z,s*.283,s*.486,s*.33,palette[i%5],6,.263,(0,y,x*.872))
        for i in range(19):
            a=i*tau/19.
            r=rng.uniform(.827,1.08)
            ball(r*cos(a),.315,r*sin(a)*.78,.121,.11,.126,palette[i%5],5,.22)
    return model

for ore in ['copper','iron','quartz','coal']:asset('mine','vein_'+ore)(vein(ore))


@asset('mine')
def rail_cart():
    for x in [-.518,.518]:
        for z in [-.452,.452]:
            for offset,radius,surface in [(0,.252,METAL),(.07,.19,'718088'),(.101,.081,GOLD)]:
                rod(x+offset*(1 if x>0 else -1),.261,z,radius,.139 if not offset else .044,surface,steps=12,rot=(0,0,pi/2))
    box(0,.483,0,1.327,.18,1.46,'364355',.023)
    for side in [-1,1]:
        box(.593*side,.867,0,.111,.699,1.252,'4E6A72',.027,(0,0,-.18*side))
        box(0,.867,.615*side,1.209,.699,.111,'537586',.027,(.18*side,0,0))
        for y in [.62,1.177]:
            box(.641*side,y,0,.115,.089,1.34,'B18A53')
            box(0,y,.678*side,1.395,.094,.091,'CCA55B')
        for y in [.729,.91,1.062]:
            for dx in [-.429,.429]:
                rod(dx,y,.696*side,.029,.025,GOLD,steps=6,rot=(pi/2,0,0))
    star(0,.862,.707,.17)
    k.add_lantern_fixture((.411,1.03,.837),.982,hanging=True)


def portal(x,y,z,scale=1.):
    s=scale
    for a in [-1,1]:
        bx=x+1.493*s*a
        box(bx,y+1.511*s,z,.347*s,3.022*s,.534*s,'965738',.038)
        box(bx,y+.283*s,z,.481*s,.544*s,.647*s,'646071',.039)
        for v in [.779,2.577]:
            box(bx,y+v*s,z,.404*s,.189*s,.588*s,METAL)
            for delta in [-.109,.109]:ball(bx+delta*s,y+v*s,z+.296*s,.041*s,.041*s,.021*s,GOLD,6)
        box(bx-a*.401*s,y+2.426*s,z,.218*s,1.247*s,.311*s,'B57741',.018,(0,0,.776*a))
        tube([(bx,y+.93*s,z+.338*s),(bx,y+1.814*s,z+.346*s)],[.031*s,.031*s],DARK)
        k.add_lantern_fixture((bx,y+1.855*s,z+.401*s),scale=s*1.49,hanging=True)
    box(x,y+3.017*s,z,3.98*s,.348*s,.479*s,WOOD,.026)
    for j in range(9):box(x+(j-4)*s*.359,y+3.26*s,z,.247*s,.156*s,.623*s,'91583E')


@asset('mine')
def shaft():
    rng=Random(674)
    colors=['545267','564C5E','716777','615D73','6C657B','857182','536375']
    box(0,-.31,0,24,.49,18,'474157',.06)
    for layer in range(3):
        for j in range(21):
            x=(j-10)*.978
            z=-3.74-rng.random()*.91
            if abs(x)<1.42 and layer<2:continue
            mid=layer*1.527
            h=rng.uniform(1.105,1.84)
            ball(x,mid+.30,z,1.07,h,.937,colors[(layer+j)%len(colors)],6,.169)
            if layer==0 and j%3==1:
                crystal(x+.15,.39,z+.716,.939,'439B99',None,(.4,.23,.22))
    box(0,1.538,-6.531,4.044,3.299,.381,'191C31')
    for j in range(2):portal(0,0,-2.869-j*2.131,1.04-.091*j)
    for side in [-1,1]:
        for j in range(11):
            x=(6.28+.594*rng.random())*side
            z=-4.31+1.166*j
            h=1.59+.674*rng.random() if j<7 else .624
            ball(x,.289,z,1.461,h,1.311,rng.choice(colors),6,.286)
            if j<7:ball(x+.35*side,1.61,z,1.073,h,1.192,rng.choice(colors),7,.27)
            if j%3==0:
                for m in [-1,1]:crystal(x-.921*side,.21,z+m*.224,.741,'439C99',None,(.189,0,side*.274))
        for j in range(6):
            x=(1.941+j*.633)*side
            z=-2.477-.235*sin(j*1.69)
            ball(x,.194,z,.631,.826+.374*sin(j*1.48),.72,rng.choice(colors),7,.188)
        for j in range(7):
            x=side*(2.44+j*.561)
            z=3.66+.318*sin(j*1.8)
            ball(x,.112,z,.682,.73,.592,rng.choice(colors),6,.211)
    for i in range(101):
        x,z=rng.uniform(-5.7,5.7),rng.uniform(-3,4)
        if abs(x)<.83:continue
        size=.133+rng.random()*.354
        ball(x,-.064,z,size,.107,size*.753,rng.choice(colors),5,.156)
    for i in range(29):
        z=-7.36+i*.51
        box(0,.021,z,1.55,.103,.186,WOOD if i%3 else DARK,.011)
        for x in [-.61,.61]:rod(x,.071,z,.033,.034,STEEL,steps=6)
    for x in [-.511,.511]:
        box(x,.14,-.185,.101,.142,14.8,'718791',.009)
        box(x,.229,-.185,.126,.035,14.8,'ADBABB',.006)
    for x,z in [(-4.74,-1.08),(4.614,-1.87),(4.387,2.149)]:
        box(x,1.28,z,.161,2.585,.169,WOOD,.02)
        box(x+.085,2.57,z,.693,.113,.173,LIGHT)
        tube([(x+.323,2.521,z),(x+.323,2.36,z)],.017,METAL)
        k.add_lantern_fixture((x+.323,2.129,z),scale=1.573,hanging=True)
    crate(-4.732,0,1.348,.838)
    crate(-3.927,0,1.75,.629)
    k.add_barrel((3.957,0,-1.297),1.13)
    tube([(-5.9,3.623,-2.23),(-3.818,2.978,-2.173),(-2.431,2.968,-2.352),(0,3.413,-2.821),
          (2.841,2.822,-2.341),(4.38,3.051,-2.237),(5.923,3.568,-2.61)],.02,METAL,6)
    for x in [-4.49,-3.212,2.849,4.21]:ball(x,2.96,-2.312,.075,.146,.074,LAMP,8)


@asset('seas')
def pontoon():
    for i in range(18):
        box(0,.169,1.98-i*.233,2.31-.068*(i%3),.151,.217,['BD7946','D58E52','DEA362'][i%3],.011)
    for side in [-1,1]:
        for z in [-1.876,0,1.827]:
            rod(side*1.021,-.20,z,.149,1.693,WOOD,.116,9)
            for dy in range(3):rod(side*1.021,.427+dy*.051,z,.145,.041,'E3BB77',steps=9)
        for dx in [1.834,-1.841]:
            tube([(side*1.021,.463,0),(side*1.021,.245,dx*.478),(side*1.021,.454,dx)],.021,DARK)
    for x in [-.884,.884]:
        k.add_lantern_fixture((x,.779,-1.723),.953)
    k.add_barrel((.589,.223,.037),.68)
    for i in range(4):hoop(-.448,.256+i*.034,-.189,.219,.021,CREAM,seg=12)


@asset('seas')
def navigation_light():
    beacon(0,.0,0,1.224)
    rod(0,.113,0,.852,.227,STONE,.781,12)
    valley.add_lean_flower_cluster((.433,.02,.661),.312,0,505)


@asset('seas')
def cistern():
    rod(0,.174,0,1.076,.354,STONE,steps=12)
    rod(0,.556,0,.917,.611,BLUE,steps=16)
    hoop(0,.789,0,.934,.066,'AgedCopper')
    rod(0,.833,0,.891,.026,'WellWater',steps=16)
    for s in [-1,1]:
        box(s*.862,.912,0,.142,1.826,.141,WOOD,.022)
        tube([(s*.882,1.629,0),(s*1.123,1.629,0),(s*1.123,.642,0),(s*1.27,.638,0)],.062,GOLD)
        for j in range(5):
            box(s*(.249*j+.141),1.581+.105*j,0,.305,.097,1.284,CREAM if j%2 else BLUE,.011,(0,0,s*.411))
    rod(0,1.344,0,.115,.582,'AgedCopper',steps=9)
    for i in range(2):k.add_barrel((.751+i*.473,0,.762),.628)


@asset('seas')
def island_rail():
    for i in range(5):
        x=-1.128+i*.569
        box(x,.066,0,.209,.137,1.29,WOOD,.015)
    for z in [-.403,.403]:box(0,.174,z,2.786,.108,.072,STEEL)
    cargo_hook(-1.276,-.769,1.956)
    for i in range(3):
        rod(.213,.591+.236*i,.082,.183,1.811,WOOD,steps=9,rot=(0,0,pi/2))
        rod(1.121,.591+.236*i,.082,.152,.019,LIGHT,steps=9,rot=(0,0,pi/2))
    for x in [-.323,.629]:box(x,.778,.073,.086,.906,.38,DARK)
    crate(-.928,0,.75,.591)


@asset('seas')
def wind_tower():
    for x in [-.521,.521]:
        for z in [-.513,.513]:
            box(x,1.356,z,.122,2.716,.122,WOOD,.009,(.217*z,0,-.214*x))
            rod(x,.193,z,.171,.32,STONE,steps=7)
    for y in [.686,1.447,2.238]:
        for z in [-.549,.549]:box(0,y,z,1.311,.144,.126,LIGHT)
    rod(0,2.586,.087,.527,.493,BLUE,.491,8)
    rod(0,2.995,.087,.637,.435,TILE,.034,8)
    rod(0,2.612,.594,.187,.612,GOLD,steps=10,rot=(pi/2,0,0))
    k.add_barrel((.802,0,.65),.851)


@asset('seas')
def wreck():
    for i in range(9):
        a=tau*i/9.
        box(.633*cos(a),.151,.653*sin(a),.393,.308+.14*cos(i),.506,'8E9180',.036,(0,-a,.121*sin(i*2)))
    for s in [-1,1]:
        box(.569*s,.818,-.089,.15,1.247,.144,'97694A',.009,(0,0,s*.149))
    box(-.166,.559,.516,1.674,.205,.189,'88664F',.022,(.2,.24,.313))
    rod(0,.346,0,.656,.125,'808879',steps=12)
    for j in range(4):
        valley.add_lean_flower_cluster((.681*cos(j*1.57),0,.682*sin(j*1.57)),.382,j%2,395+j)
    crystal(0,.387,0,1.26,'6BD7C7',GOLD,(.1,0,.077))


@asset('seas')
def palm():
    tube([(0,0,0),(.116,.65,0),(.117,1.429,.135),(-.092,2.251,.213),(-.34,2.842,.293)],
         [.197,.169,.137,.137,.108],'9F633C')
    for i in range(10):
        a=i*2.399
        k.add_leaf_3d((-.329,2.789,.272),a,.142+.632*(i%3)/3,1.065+.271*sin(i),.47,.041,.707,
                      ['468353','39836A','87B94B','72AC46'][i%4],5)
    for i in range(4):
        ball(-.324+.156*cos(i*1.97),2.592,.269+.146*sin(i*1.97),.214,.201,.211,'B47631',7,.093)


@asset('seas')
def buoy():
    rod(0,.124,0,.353,.24,TILE,.292,12)
    rod(0,.289,0,.266,.13,CREAM,.226,12)
    rod(0,.467,0,.231,.257,TILE,.053,9)
    rod(0,.833,0,.035,.522,DARK,steps=7)
    ball(0,1.112,0,.123,.155,.128,LAMP)
    rod(0,1.261,0,.139,.125,TILE,.029,8)


@asset('seas')
def cargo():
    crate(-.121,0,.279,.883)
    crate(.573,0,-.252,.594,['ED6448','EEC05C','D4794F'])
    k.add_barrel((-.673,0,-.415),.827)
    box(-.131,.721,.31,.658,.061,.318,CREAM,.021,(0,.167,0))


@asset('life')
def seed_sack():
    k.add_lathe([(-.092,.052),(-.063,.091),(.047,.084),(.086,.053),(.105,.071)],
        (0,0,0),'CF904F',seg=10,scale_xz=(1,.778))
    hoop(0,.058,0,.069,.009,CREAM)
    for i in range(6):
        a=i*2.399
        ball(.036*cos(a),.098,.036*sin(a),.026,.015,.016,'FFCC5F',7)
    ball(-.012,-.006,.071,.014,.039,.008,'588C38',8,tilt=(0,0,.49))
    ball(.016,-.005,.071,.017,.037,.008,'9ABC45',8,tilt=(0,0,-.62))


@asset('life')
def hamper():
    k.add_lathe([(-.087,.153),(-.044,.173),(.062,.198),(.107,.188)],
                (0,0,0),'BB7140',seg=11,scale_xz=(1.14,.874))
    for i in range(6):
        y=-.069+.029*i
        a=.178+.006*i
        tube([(a*1.105*cos(j*pi/8),y,a*.846*sin(j*pi/8)) for j in range(17)],.011,LIGHT,6)
    for i in range(13):
        a=i*tau/13.
        tube([(.168*cos(a),-.077,.139*sin(a)),(.219*cos(a),.092,.18*sin(a))],.009,'A85B26',6)
    for i in range(6):
        x,z=(i%3-1)*.099,(i//3-.5)*.12
        ball(x,.125,z,.061,.063,.062,['D95339','FFA83F','E75642','BECC54'][i%4],8)
        k.add_leaf_3d((x,.182,z),2.34*i,.316,.069,.037,.004,.11,MOSS,3)
    for side in [-1,1]:
        tube([(side*.19,.04,-.041),(side*.241,.061,-.04),(side*.242,.066,.045),
              (side*.186,.05,.043)],.018,CREAM,6)


@asset('life')
def wood_bundle():
    for i in range(3):
        y,z=.05+.099*(i//2),-.051+.104*(i%2)
        if i==2:z=0
        rod(0,y,z,.063,.527,'895433',steps=8,rot=(0,0,pi/2))
        for side in [-1,1]:
            rod(.267*side,y,z,.052,.013,'E1B46F',steps=8,rot=(0,0,pi/2))
    for offset in [-.178,.178]:hoop(offset,.086,0,.117,.017,CREAM,'yz',9)


@asset('life')
def lunch():
    box(0,0,0,.406,.069,.287,'9F613A',.022)
    for side in [-1,1]:
        box(0,.041,side*.126,.411,.062,.032,LIGHT,.006)
        box(.189*side,.041,0,.032,.062,.259,LIGHT,.006)
    for j in range(3):
        x=(j-1)*.102
        ball(x,.062,.01,.059,.057,.085,'F3B248' if j else 'FFD46B',10)
        for dz in [-.029,.009,.037]:
            box(x,.112,dz,.054,.006,.011,CREAM,.002,(0,.21,0))


@asset('life')
def garden_box():
    crate(.035,.012,-.022,.493,['F4B540','CB4A36','DE7E32'])
    k.add_barrel((-.369,0,.096),.446)
    k.add_flower_clump((.217,0,.346),.151,0,911)


@asset('life')
def farm_table():
    for j in range(11):box(0,.712,-.528+.108*j,2.56,.085,.099,LIGHT if j%3 else WOOD,.009)
    for side in [-1,1]:
        for sign in [-1,1]:
            box(.963*side,.332,.342*sign,.117,.716,.114,WOOD,.013)
        box(1.031*side,.442,0,.112,.091,1.914,'A5743D')
        box(0,.47,side*.943,2.561,.102,.279,LIGHT)
        for x in [-.861,0,.861]:
            rod(x,.775,.353*side,.166,.044,WHITE,steps=13)
            ball(x,.844,.354*side,.106,.063,.106,'FAC56B',9)
            for dx in [-.051,.008,.064]:
                box(x+dx,.899,.343*side,.022,.015,.106,CREAM,.005,(0,.221,0))
            rod(x+.274,.827,.324*side,.072,.132,GREEN,.077,10)
            rod(x+.274,.896,.324*side,.059,.021,'C06F47',steps=10)
    flowerpot(0,.742,0)


@asset('life')
def garland():
    for side in [-1,1]:
        box(2.5*side,1.394,0,.087,2.796,.081,WOOD,.014)
        rod(2.5*side,.136,0,.156,.261,STONE,.138,8)
        ball(2.5*side,2.816,0,.067,.071,.067,GOLD,7)
    pts=[]
    for i in range(21):
        x=-2.5+i*.25
        y=2.305+.414*(x/2.5)**2
        pts.append((x,y,0))
        if i%2:
            tint=['D95549','F4D274','FAEAC1','37857C','FF9977'][i%5]
            for j in range(3):
                box(x,y-.054-.081*j,0,.298-.099*j,.083,.021,tint,.006,(0,0,.148*x))
        if i%4==2:
            tube([(x,y-.01,0),(x,y-.148,0)],.012,DARK,6)
            ball(x,y-.204,0,.101,.131,.099,LAMP,8)
    tube(pts,.014,CREAM,6)


@asset('life')
def sky_lamp():
    k.add_lathe([(-.079,.136),(.097,.272),(.362,.311),(.564,.238),(.611,.134)],
                 (0,0,0),'EF8B4D',seg=10)
    for y in [-.062,.614]:
        rod(0,y,0,.17,.071,DARK,steps=10)
    for i in range(6):
        a=i*tau/6.
        tube([(.145*cos(a),-.059,.145*sin(a)),(.312*cos(a),.262,.312*sin(a)),(.145*cos(a),.611,.145*sin(a))],.011,'E85538',6)
    ball(0,.266,.023,.292,.237,.294,LAMP,10)
    tube([(0,-.061,0),(0,-.263,0)],.018,LIGHT)
    star(0,-.236,0,.083)


@asset('life')
def bloom():
    k.add_flower_clump((-.216,.043,0),.433,0,544)
    k.add_flower_clump((.224,.044,-.064),.453,1,455)
    for z in [-.231,.247]:box(0,.086,z,1.071,.154,.082,LIGHT,.023)
    for x in [-.49,.49]:box(x,.077,0,.09,.147,.519,WOOD,.017)


@asset("ferry")
def river_raft():
    # One-person chain ferry with a brass fairlead, tarred float barrels,
    # rope fenders and a cargo hook. The deck is the local datum.
    for side in [-1,1]:
        for i in [-1,1]:
            x,z=i*.298,side*.294
            rod(x,-.21,z,.154,.563,'88502B',.157,12,(0,0,pi/2))
            for dx in [-.204,.204]:
                rod(x+dx,-.21,z,.162,.039,STEEL,rot=(0,0,pi/2))
        box(0,-.064,side*.31,1.323,.102,.095,DARK,.009)
        for dx in [-.51,.51]:
            rod(dx,.163,.468*side,.045,.468,WOOD,.04,9)
            rod(dx,.388,.468*side,.049,.049,GOLD)
            for j in range(3):rod(dx,.227+.032*j,.468*side,.051,.026,CREAM,steps=10)
        tube([(-.518,.299,side*.468),(0,.246,side*.468),(.518,.299,side*.468)],.022,'D1A674',8)
        tube([(-.604,.078,side*.461),(.604,.078,side*.461)],.049,GREEN,8)
    for i in range(10):
        x=(i-4.5)*.129
        box(x,-.034,0,.123,.068,.943,[LIGHT,WOOD,'E7B473'][i%3],.007)
        for side in [-1,1]:rod(x,.003,side*.339,.011,.008,DARK,steps=6)
    box(-.25,.201,-.472,.196,.37,.108,BLUE)
    hoop(-.25,.297,-.527,.136,.02,GOLD,'xy')
    k.add_lantern_fixture((.49,.536,-.46),.43)
    for j in range(3):hoop(-.394,.021+j*.026,.31,.112,.017,CREAM)

@asset("ferry")
def river_post():
    for side in [-1,1]:
        rod(0,-.12,side*.494,.088,1.149,WOOD,.076,11)
        for j in range(3):rod(0,.236+j*.045,side*.494,.094,.037,'EDD69F',steps=11)
        rod(0,.437,side*.494,.09,.06,GOLD,steps=11)
        k.add_lantern_fixture((0,.575,side*.494),.446)
    for j in range(4):
        box(-.06+j*.102,.028,0,.092,.056,.955,'BD8359' if j%2 else LIGHT,.007)


@asset("hothouse")
def wintergarden():
    """Open-sided interior. The four planting beds are populated by the save."""
    panel='GreenhousePane'
    brass='C68B4B'
    cedar='9F653B'
    pale='A8D3AE'
    rail='327C70'
    rng=Random(428)
    box(0,-.382,0,9.93,.677,8.91,'895534',.103)
    box(0,-.26,0,10.016,.13,9.026,brass,.032)
    box(0,-.076,0,9.92,.092,8.85,'AB8762',.022)
    for j in range(23):
        z=(j-11)*.379
        for x,w in [(-3.15,3.31),(0.0,2.956),(3.13,3.282)]:
            box(x,-.024,z,w,.067,.366,rng.choice(['D69B60','E4AB68','E1B376','E1AA65']),.009)
    for side in [-1,1]:
        for i in range(14):
            z=-3.959+i*.611
            box(side*4.782,.146,z,.276,.294,.603,'BB8F66' if i%4 else LIGHT,.019)
        for i in range(7):
            z=-3.521+i*1.205
            if i<6:
                h=2.93 if i<5 else 1.42
                box(side*4.781,.278+h*.5,z,.033,h,1.228,panel,.004)
                box(side*4.781,1.024,z,.063,.064,1.231,rail,.006)
                if h>2:
                    box(side*4.781,2.13,z,.063,.056,1.231,pale,.006)
                    box(side*4.781,3.218,z,.142,.157,1.231,rail,.011)
                else:box(side*4.781,1.733,z,.119,.089,1.231,rail)
            h=3.287 if i<=5 else 1.777
            x=side*4.781
            z-=.603
            box(x,h*.5,z,.131,h,.105,rail,.01)
            box(x,.378,z,.238,.221,.179,brass)
            box(x,h-.112,z,.159,.154,.149,brass)
            if i<4:
                box(x-side*.332,3.408,z,.099,1.043,.126,rail,.012,(0,0,side*.853))
                box(x-side*.532,3.685,z,.844,.091,.11,pale,.009,(0,0,-side*.416))
            if i in [1,5]:k.add_lantern_fixture((side*4.481,2.21,z),.985,True)
    for i in range(11):
        x=(i-5)*.951
        y=5.301-abs(x)*.416
        box(x,y*.5,-4.209,.106,y,.13,rail)
        box(x,.351,-4.209,.23,.175,.196,brass)
        if i<10:
            box(x+.476,1.884,-4.204,.947,3.181,.05,panel,.006)
            box(x+.476,.151,-4.209,.94,.3,.316,rng.choice(['B48556','AD7946']),.018)
            more=min(y,5.301-abs(x+.951)*.416)-3.34
            if more>.08:box(x+.476,3.33+more*.5,-4.211,.936,more,.044,panel,.005)
    for y in [1.12,2.341,3.322]:box(0,y,-4.19,9.77,.085,.13,rail,.007)
    for side in [-1,1]:
        box(side*2.387,4.352,-4.192,5.198,.182,.22,rail,.018,(0,0,-side*.399))
        box(side*2.39,4.305,-3.751,5.218,.04,.894,panel,.004,(0,0,-side*.399))
        box(side*2.39,4.298,-3.311,5.271,.134,.134,rail,.017,(0,0,-side*.399))
        for x in [1.114,2.536,3.832]:
            box(x*side,5.305-x*.416,-3.736,.105,.091,.922,pale,.007)
        ball(side*.269,4.099,-4.085,.356,.032,.135,'73AD50',9,tilt=(0,0,.677*side))
    rod(0,5.31,-3.783,.143,1.252,brass,steps=10,rot=(pi/2,0,0))
    rod(0,4.013,-4.091,.411,.099,rail,steps=20,rot=(pi/2,0,0))
    rod(0,4.013,-4.025,.34,.067,CREAM,steps=20,rot=(pi/2,0,0))
    for i in range(12):
        ang=i*pi/6
        box(.263*sin(ang),4.013+.263*cos(ang),-3.975,.025,.061,.017,WOOD,.004,(0,0,-ang))
    tube([(-.126,4.107,-3.956),(.0,4.013,-3.956),(.11,4.213,-3.956)],.022,rail,7)
    # Propagation shelf. Each seed pot has individual leaves and a label.
    for x in [-3.98,-2.49,-.823,.963,2.457,3.976]:
        box(x,.658,-3.711,.115,1.327,.145,WOOD)
    for y in [.289,1.017]:
        box(0,y,-3.613,8.312,.127,.746,LIGHT)
        box(0,y-.113,-3.312,8.29,.133,.123,cedar)
    for i in range(16):
        x=-3.768+i*.498
        if i%3==0:
            flowerpot(x,1.082,-3.578,i%4)
        else:
            var_height=rng.uniform(.27,.55)
            rod(x,1.206,-3.575,.126,.267,TILE,.184,steps=10)
            rod(x,1.318,-3.575,.199,.067,PEACH,steps=10)
            rod(x,1.364,-3.575,.161,.028,'563826',steps=10)
            tube([(x,1.329,-3.573),(x-.05,1.422+var_height,-3.584)],.018,'6F9942',6)
            for j in range(4):
                s=(-1)**j
                ball(x+.079*s,1.405+j*var_height*.26,-3.585,.173,.042,.093,['70AE46','89B746'][j%2],7,tilt=(0,i*.334+j*.084,.602*s))
            box(x+.123,1.35,-3.421,.083,.111,.021,CREAM,.006,(0,0,.24))
    for x in [-3.621,-2.981,-1.632,.966,2.49,3.62]:
        crate(x,.361,-3.64,.523,['E87947','FAC255','D24B38'])
    for x in [-3.587,-1.779,1.211,3.695]:
        for corner in [-1,1]:
            tube([(x,3.292,-3.287),(x+.19*corner,2.528,-3.291)],.015,brass)
        rod(x,2.479,-3.28,.169,.264,'B15B39',.253)
        rod(x,2.592,-3.28,.265,.074,PEACH)
        k.add_flower_clump((x,2.592,-3.28),.236,1 if x>0 else 2,seed=int(31+x*2))
        for i in range(3):
            xx=x+(i-1)*.168
            for j in range(6-i):
                ball(xx+.035*(-1)**j,2.577-j*.093,-3.075+.056*cos(j),.091,.081,.061,
                     ['488D48','71B447','7FBB58'][(i+j)%3],7,tilt=(0,.2*j,.33))
    # Water supply, filter and pipe valves.
    for x in [-4.22,4.221]:
        k.add_barrel((x,.022,-2.393),1.286,open_top=True)
        rod(x,1.051,-2.393,.374,.031,'4DA4B4',steps=16)
        tube([(x,1.042,-2.393),(x,1.41,-2.393),(x,1.52,-2.271),(x,1.52,-2.076),
              (x,1.397,-1.946),(x,.184,-1.949),(x,.098,-1.812),(x,.098,2.296)],.061,brass)
        for y in [.23,.913,1.362]:rod(x,y,-1.949,.089,.12,rail)
        hoop(x,1.137,-1.816,.138,.026,TILE,'xy',12)
        for a in [0,pi/3,-pi/3]:box(x,1.137,-1.816,.04,.269,.04,TILE,.005,(0,0,a))
        rod(x,1.137,-1.886,.051,.226,GOLD,steps=9,rot=(pi/2,0,0))
    for i in range(4):
        z=-1.21+i*.614
        for x in [-4.035,4.035]:
            if x<0:
                rod(x,.201,z,.157,.396,TILE,.263,10)
                rod(x,.369,z,.285,.108,PEACH,steps=10)
                k.add_flower_clump((x,.421,z),.288,i%4,seed=77+i)
            else:crate(x,.046,z,.514,['FFA652','FFDF74','CF8242'])
    for side in [-1,1]:
        for i in range(4):
            x=side*(1.496+i*.962)
            box(x,.157,4.121,.961,.323,.41,'B56C43',.016)
            box(x,.325,4.121,.926,.067,.354,'553631')
            for d in [-.217,.217]:k.add_flower_clump((x+d,.339,4.146),.217,i%4,seed=221+i)
        box(side*1.011,.122,4.305,.161,.26,.232,rail)
        box(side*1.011,.254,4.305,.18,.043,.239,brass)
    for i in range(3):box(0,-.065-i*.121,4.51+i*.197,2.063,.126,.261,LIGHT)
    crate(-3.872,.034,2.356,.704,['C34132','F35E38','D74D34'])
    k.add_barrel((3.941,.034,2.215),.961)
    box(4.032,.961,2.884,.084,1.921,.083,LIGHT,.01,(0,0,-.295))
    box(3.751,.118,2.889,.531,.095,.221,STEEL)
    for x in [3.56,3.66,3.759,3.859,3.956]:box(x,.051,2.97,.028,.132,.047,STEEL,.004)


@asset("moments")
def common_room():
    """Open timber room. The rear window is a real opening onto the valley."""
    rng=Random(891)
    box(0,-.143,0,9.243,.248,8.012,'5B3828',.087)
    for i in range(28):
        z=-3.819+i*.283
        for x in [-3.073,0,3.073]:
            box(x,-.017,z,3.066,.048,.277,rng.choice(['A96F49','BD8852','B87B4D','C79058']),.006)
    box(0,.36,-2.167,9.23,.722,.22,'DBB376',.017)
    for side in [-1,1]:
        x=side*3.268
        box(x,2.08,-2.181,2.672,2.791,.216,'EECE98')
        box(4.56*side,1.622,.649,.164,3.231,5.687,CREAM,.025)
        for z in [-2.093,.634,3.422]:
            box(4.443*side,1.644,z,.187,3.37,.16,WOOD,.015)
        for y in [.122,.768]:box(4.425*side,y,.66,.11,.117,5.63,WOOD,.017)
        k.add_recessed_window((4.45*side,1.979,-.798),2.1,2.072,'-X' if side==1 else '+X',cols=3,rows=2)
        box(x,1.424,-2.004,1.761,1.914,.124,'A76A3F')
        box(x,1.424,-1.945,1.637,1.788,.061,'AD8156')
        for i in range(8):
            left=x+(i%4-1.5)*.386
            y=1.273+(i//4)*.556
            box(left,y,-1.882,.359,.441,.025,rng.choice([CREAM,WHITE,'C9E4D7','F6C989']),.005,(0,0,rng.uniform(-.095,.095)))
            for j in range(3):box(left,y+.036-j*.064,-1.866,.205-.036*(j%2),.015,.016,WOOD,.002)
            ball(left,y+.183,-1.854,.036,.033,.033,BLUE if side>0 else TILE,7)
        box(side*2.136,1.754,-1.903,.137,3.598,.154,DARK,.017)
        # Gathered curtains with individual folds and ties.
        for dx in range(7):
            tone=['3E8679','29695F','4B927A'][dx%3]
            x0=1.291+dx*.16
            x1=1.82+dx*.054
            x2=1.462+dx*.114
            z=-1.811-.047*cos(dx*2.41)
            tube([(side*x0,3.308,z),(side*(x0*.7+x1*.3),2.636,z-.03),(side*x1,1.344,z),
                  (side*(x1*.43+x2*.57),.801,z+.036),(side*x2,.49+.07*cos(dx),z+.021)],.112,tone,9)
        box(1.989*side,1.355,-1.679,.585,.116,.183,'DEAB4A',.044)
        tube([(side*1.881,1.379,-1.528),(side*1.756,1.13,-1.573),(side*1.793,.977,-1.611)],.034,GOLD)
        rod(side*1.793,.957,-1.588,.054,.193,GOLD,.03)
        for j in range(5):
            box(side*(2.738+j*.388),.35,-2.021,.379,.74,.116,'91603C')
        tube([(3.81*side,3.213,-1.499),(3.81*side,2.579,-1.499)],.022,DARK)
        k.add_lantern_fixture((side*3.81,2.452,-1.5),1.44,True)
    box(0,3.405,-2.096,9.264,.241,.326,'6F402D',.018)
    for y in [.737,2.996]:box(0,y,-2.037,4.016,.112,.172,WOOD,.014)
    box(0,.76,-1.895,3.93,.099,.365,LIGHT,.015)
    for x in [-1.931,-.757,.748,1.945]:box(x,1.931,-2.033,.072,2.316,.141,WOOD)
    box(0,2.277,-2.042,3.981,.064,.126,WOOD)
    for x in [1.24,1.53,-1.32]:
        flowerpot(x,.81,-1.927,0 if x>0 else 1)
    for i in range(32):
        box((i-15.5)*.277,.318,-2.028,.269,.67,.06,'97623D' if i%2 else '895532',.012)
    # Woven geometric rug, warm stripe edging, short fringe.
    box(0,.022,.503,5.57,.023,3.954,'597A74',.013)
    box(0,.038,.503,5.251,.012,3.763,'CF9958',.006)
    box(0,.05,.503,5.134,.012,3.593,'40695D',.005)
    for i in range(32):
        for side in [-1,1]:
            box((i-15.5)*.168,.021,.503+side*2.016,.046,.019,.121,'E1C792',.004)
            box((i-15.5)*.155,.063,.503+side*1.647,.073,.009,.073,'B8914D',.002,(0,pi/4,0))
    for i in range(-6,7):
        for j in range(-3,4):
            box(i*.375,.062,.546+j*.401,.108,.011,.108,'517C66',.005,(0,pi/4,0))


@asset("moments")
def evening_player():
    # Spinning record is a separate child in-engine.
    box(0,.084,0,.541,.168,.426,'7B4234',.032)
    box(0,.168,0,.516,.025,.392,WHITE,.009)
    box(0,.334,-.188,.517,.329,.054,'915036',.019,(-.227,0,0))
    box(0,.339,-.156,.448,.264,.037,'EDC897',.009,(-.227,0,0))
    for x in [-.199,.199]:
        rod(x,.082,.222,.044,.044,GOLD,steps=14,rot=(pi/2,0,0))
    for i in range(9):
        box((i-4)*.029,.08,.211,.012,.08,.018,'432C26',.002)
    rod(-.036,.2,.009,.168,.047,'2F3541',steps=21)
    rod(-.036,.228,.009,.055,.012,'FCB459',steps=13)
    rod(-.036,.243,.009,.011,.033,CREAM)
    rod(.177,.197,-.086,.044,.073,STEEL)
    tube([(.177,.231,-.086),(.173,.267,-.046),(.077,.251,.096)],.011,GOLD)
    box(.077,.233,.096,.036,.028,.05,TILE,.005,(0,-.67,0))


@asset("picnic")
def bank_path():
    # A short walk upstream, beyond the lots the player can transform.
    rng=Random(9823)
    for side in [-1.,1.]:
        edge=1.23 if side<0 else 4.712
        box(edge+side*13,-.547,0,26,1.074,46,'94BB53' if side<0 else '81B664',.248)
        for i in range(52):
            z=i*.473-14.
            x=edge+.16*sin(z*.88)+.12*cos(z*2.45)
            ball(x,-.31,z,.47,.284,.631,'8FBC5B' if i%3==0 else '9BBE5F',8,.064)
            if i%5==0:ball(x-side*.137,-.15,z,.336,.292,.477,['8D9581','AAA48C'][i%2],7,.158)
            if i%4==0:
                x0=x+side*.147
                for j in range(5):
                    k.add_leaf_3d((x0+.086*sin(j*9.),-.138,z+.11*cos(j*.84)),j*2.,.93,.649+rng.random()*.15,.089,.014,.124,
                                  ['639449','93C94F','76B351'][j%3],seg_len=3)
            if i%3==0:
                for j in range(2):
                    rad=rng.uniform(.143,.242)
                    k.add_cyl(rad,rad*.87,.037,(x-side*(.311+rng.random()*.371),-.161,z+j*.36),'6B9E57',seg=9,rot_g=(.023,0,.053))
            if i%6==2:
                k.add_flower_clump((x+.738*side,.001,z),.273,i%4,seed=758+i)
        for i in range(18):
            z=(i-11)*1.49
            x=(edge+side*(1.02+rng.random()*2.85))
            if side<0 and z>-2.3 and z<6.:continue
            if i%3:
                k.add_tree_broadleaf((x,-.08,z),.86+rng.random()*.473,i%4,seed=261+i)
            else:k.add_tree_conifer((x,-.08,z),3.2+1.9*rng.random(),seed=123+i)
    # Flower-speckled bank in the foreground.
    for x,z,t in [(-2.22,-1.13,0),(-1.123,-1.392,1),(-1.511,.893,2),(.707,.851,3),(.711,-1.248,0),(-.867,1.319,2),(-1.65,1.54,0)]:
        k.add_flower_clump((x,.01,z),.214,t,seed=701+t)
    for i in range(94):
        x=rng.uniform(-3.34,1.128)
        z=rng.uniform(-3.322,2.06)
        if abs(x)<.836 and abs(z)<.824:continue
        for a in [-.831,.12,1.95]:
            k.add_leaf_3d((x,.0,z),rng.random()+a,rng.uniform(.52,.92),rng.uniform(.116,.234),.064,.018,.065,
                          ['5FA047','AED85C','89C54E'][i%3],seg_len=3)
    k.add_tree_broadleaf((-2.231,-.012,-1.067),1.284,1,seed=879)
    for i in range(9):
        x=-2.228+.168*cos(i)
        z=.218*sin(i)-1.061
        tube([(x,.298,z),(x+.127*cos(i),.078,z+.145*sin(i)),(x+.393*cos(i),-.051,z+.383*sin(i))],
             [.098,.071,.018],'855336',7)


@asset("picnic")
def smooth_stone():
    k.add_cyl(.625,.556,.394,(0,.178,0),'B8B29B',seg=9,scale_xz=(1.35,.877),bevel_caps=.082)
    k.add_cyl(.533,.51,.049,(.009,.362,.014),'CCC4A5',seg=9,scale_xz=(1.35,.888),bevel_caps=.018)
    for i in range(3):
        ball(-.61+.063*i,.047,.24+.129*i,.238,.168,.169,['7C8A6B','9B987A','AFB480'][i],8,.062)
    for j in range(5):
        ball(.6+.082*cos(j),.196+.139*sin(j),.169+.093*cos(j*1.216),.091,.061,.072,'A7B674',8,.061)


@asset("prizes")
def rose_lattice():
    for x in [-.451,.451]:
        box(x,.428,0,.076,.883,.083,WHITE)
        box(x,.863,0,.116,.052,.122,LIGHT)
        ball(x,.929,0,.062,.077,.062,GOLD)
    for y in [.143,.736]:
        box(0,y,.006,.968,.072,.081,CREAM)
    for i in [-1,1]:
        box(0,.431,.0,.067,.971,.059,WHITE,.009,(0,0,i*.934))
    for i in range(5):
        x=i*.208-.425
        c=['EC745C','F7C675','FE97A3','EE886C','FFF2CF'][i]
        y=.48+.181*sin(1.38*i+.12)
        tube([(x+.076,0,.096),(x+.056,.211,.13),(x-.017,y,.09),(x+.03,.773+.064*sin(i),.078)],.021,'497537')
        for j in range(5):
            a=i*.791+2.12*j
            k.add_leaf_3d((x+.002,.122+j*.126,.091),a,.67,.217,.137,.019,.049,
                          '5B8837' if j%2 else '7DB646',seg_len=4)
        for j in range(6):
            a=j*tau/6
            ball(x+.063*cos(a),y+.061*sin(a),.139,.063,.053,.042,c,8,tilt=(.13,0,a))
        ball(x,y,.165,.047,.046,.037,'F9CE54')
        ball(x+.03,.803+.064*sin(i),.097,.055,.069,.061,c,9)


@asset("prizes")
def boat_beacon():
    # Carved little boat on a pedestal. The floating version has no pedestal.
    for x in [-.214,.214]:
        box(x,.116,0,.096,.211,.252,WOOD)
        box(x,.049,0,.141,.101,.314,DARK)
    lampboat(.197)


def lampboat(lift=.0):
    k.add_cyl(.288,.473,.154,(0,lift+.07,0),BLUE,seg=10,scale_xz=(1,.51))
    k.add_cyl(.466,.483,.034,(0,lift+.158,0),GOLD,seg=10,scale_xz=(1,.51))
    box(0,lift+.174,.0,.544,.033,.329,LIGHT,.01)
    rod(0,lift+.215,0,.146,.091,TILE)
    for i in range(8):
        a=tau*i/8
        c=['F2945B','FECA78','F26855','FFE9AB'][i%4]
        k.add_leaf_3d((0,lift+.211,0),a,.584,.246,.122,.037,.042,c,seg_len=4)
    rod(0,lift+.339,0,.106,.231,LAMP,.097,10)
    for h in [.241,.456]:rod(0,lift+h,0,.115,.021,GOLD,steps=10)
    ball(0,lift+.508,0,.039,.093,.039,LAMP)
    for side in [-1,1]:
        tube([(.258*side,lift+.179,0),(.421*side,lift+.217,0),(.473*side,lift+.277,0)],.027,BLUE)


@asset("prizes")
def water_lily():
    lampboat()


@asset("prizes")
def harvest_cart():
    for side in [-1,1]:
        z=side*.413
        hoop(-.118,.279,z,.246,.035,'5F4A32','xy',16)
        hoop(-.118,.279,z,.205,.023,'B67539','xy',16)
        for i in range(5):
            box(-.118,.279,z,.033,.421,.04,WOOD,.006,(0,0,pi*i/5))
        rod(-.118,.279,z,.059,.099,GOLD,steps=9,rot=(pi/2,0,0))
        box(.441,.254,side*.261,.666,.064,.068,WOOD,.011,(0,0,.101))
        for h in [.368,.505,.621]:box(-.132,h,z*.824,1.094,.101,.052,LIGHT if h!=.505 else WOOD)
        for x in [-.626,.354]:box(x,.434,.326*side,.071,.535,.072,WOOD)
    for x in [-.651,.407]:
        for h in [.368,.505,.621]:box(x,h,0,.061,.103,.647,WOOD)
    box(.466,.127,0,.067,.256,.418,DARK)
    box(-.121,.302,.0,1.112,.083,.662,WOOD)
    for i in range(8):
        x=-.518+.253*(i%4)
        z=.139 if i%2 else -.145
        y=.637 if i<4 else .746
        if i>3:x+=.047;z=-z
        for r in range(6):
            a=tau*r/6
            ball(x+.063*cos(a),y,z+.062*sin(a),.099,.117,.093,'F3A12F' if i%2 else 'E87729',9)
        rod(x,y+.133,z,.022,.103,'6E8836',rot=(.16,0,.12))
    for i in range(10):
        x=-.618+i*.071
        dx=-.127+i*.017
        h=1.171+.14*cos(1.324*i)
        tube([(x,.605,-.226),(x+dx*.47,h-.211,-.222),(x+dx,h,-.174)],.013,'B3772A')
        for j in range(5):
            ball(x+dx+(-1)**j*.031,h+j*.053,-.163,.034,.071,.034,'FFD073',7,tilt=(.1,0,.573*(-1)**j))


@asset("prizes")
def frost_globe():
    for i,(y,r,clr) in enumerate([(.076,.473,DARK),(.144,.414,GOLD),(.203,.4,BLUE),(.255,.425,GOLD),(.289,.382,'D8E9FF')]):
        rod(0,y,0,r,.15 if i==0 else .064,clr,steps=20)
    for i in range(6):
        a=tau*i/6
        ball(.413*cos(a),.2,.413*sin(a),.027,.032,.031,LAMP,8)
    for i in range(3):
        x,z=[(-.16,-.073),(.084,-.131),(.153,.101)][i]
        s=1. if i<2 else .73
        for j in range(3):
            rod(x,.376+(.085+.137*j)*s,z,(.184-.031*j)*s,.246*s,GREEN,.0,10)
            rod(x,.416+(.085+.137*j)*s,z,(.159-.031*j)*s,.215*s,'DBF6FF',.0,10)
    ball(0,.586,.0,.452,.471,.452,'GreenhousePane',28)
    for side in [-1,1]:
        hoop(0,.589,0,.464,.012,GOLD,'yz' if side>0 else 'xy',32)
    star(.002,1.104,.0,.136,LAMP)
    rod(0,1.028,0,.054,.095,GOLD)
    for i in range(22):
        a=i*1.167
        ball(.327*cos(a),.634+.276*sin(a*1.39),.311*sin(a),.013,.014,.013,LAMP if i%3==0 else 'E1F4FF',6)


@asset("prizes")
def four_winds():
    for y,r,h,shade in [(.134,.974,.265,'A79071'),(.271,.947,.076,CREAM),(.327,.878,.12,WOOD),(.415,.712,.131,GREEN)]:
        rod(0,y,0,r,h,shade,steps=24)
    for i in range(14):
        a=i*tau/14
        k.add_flower_clump((.778*sin(a),.366,.776*cos(a)),.143,i%4,seed=721+i)
    for x in [-.393,.393]:
        box(x,.829,-.206,.131,.921,.154,WOOD)
        box(x,1.001,-.206,.158,.105,.175,GOLD)
        for side in [-1,1]:
            box(x+.146*side,.612,-.211,.077,.507,.077,LIGHT,.012,(0,0,side*.561))
    for z,rad,h,clr in [(-.193,.791,.25,WOOD),(-.029,.757,.118,GOLD),(.039,.701,.101,GREEN),(.105,.623,.037,CREAM)]:
        rod(0,1.419,z,rad,h,clr,steps=32,rot=(pi/2,0,0))
    for i in range(12):
        a=i*tau/12
        box(.549*sin(a),1.419+.549*cos(a),.136,.049,.139 if i%3==0 else .088,.043,GREEN,.006,(0,0,-a))
        ball(.674*sin(a),1.419+.674*cos(a),.095,.036,.036,.024,LAMP,8)
    for i in range(4):
        a=i*pi*.5+pi*.25
        star(.359*sin(a),1.419+.359*cos(a),.139,.093,['E6897B','60BDB9','ECAD38','739CD4'][i])
    rod(0,1.419,.206,.069,.135,GOLD,steps=14,rot=(pi/2,0,0))
    star(0,2.281,-.124,.243,GOLD)
    for x in [-.622,.622]:
        rod(x,1.067,-.22,.068,1.45,GREEN)
        k.add_lantern_fixture((x,2.08,-.222),1.082,False)


@asset("fair")
def fair_stage():
    rng=Random(234)
    box(0,-.483,0,15.44,.734,7.321,'8E5236',.09)
    for side in [-1,1]:
        for j in range(18):
            z=-3.367+j*.396
            box(side*3.82,-.069,z,7.624,.124,.381,rng.choice(['DA9651','D1904E','E39E55','C3864D']),.012)
            for nail in [0.051,7.532]:
                rod(side*nail,-.001,z,.026,.012,DARK,steps=7)
        box(0,-.22,side*3.641,15.37,.091,.106,LIGHT)
        for i in range(11):
            z=-3.5+i*.684
            box(side*7.567,-.063,z,.421,.149,.66,DARK)
        for j in range(5):
            x=side*(2.036+j*1.31)
            for h in [.339,.787]:
                box(x+.259*side,h,3.286,1.34,.106,.11,WOOD)
            box(x-side*.366,.513,3.282,.151,1.16,.138,'91502C')
            rod(x-side*.366,1.014,3.282,.137,.143,GOLD,steps=8)
        for x in [-7.473,-3.762,0,3.762,7.473]:
            if side<0:continue
            box(x,1.759,-3.433,.171,3.761,.188,WOOD)
            star(x,3.75,-3.431,.215)
    for j in range(4):
        box(0,-.078-.176*j,3.733+.314*j,3.214+.109*j,.192,.354,LIGHT,.022)
    for i in range(31):
        x=-7.338+i*.489
        box(x,-.386,3.688,.461,.249,.042,BLUE if i%2 else GREEN)
        ball(x,-.365,3.714,.063,.064,.033,GOLD,7)
    for i in [-1,1]:
        for x in [1.683,6.973]:k.add_lantern_fixture((x*i,1.274,3.287),1.143)
    for j in range(4):
        x0=-7.471+j*3.735
        pts=[]
        for i in range(21):
            u=i/20
            pts.append((x0+u*3.735,3.584-.527*sin(u*pi),-3.422))
        tube(pts,.022,DARK,6)
        for i in range(1,10):
            x,y,z=pts[i*2]
            if i%2:
                rod(x,y-.069,z,.053,.11,GOLD,steps=8)
                ball(x,y-.183,z,.101,.123,.114,LAMP,8)
            else:
                k.add_cyl(.012,.246,.358,(x,y-.189,z),[TILE,LIGHT,BLUE,PEACH][(i//2+j)%4],
                    seg=3,scale_xz=(.825,.103),bevel_caps=.0)


def stall(color,trim):
    # Woven fabric is bent around the ridge, with a scalloped awning.
    for x in [-1.469,1.469]:
        for z in [-.806,.772]:
            box(x,1.599,z,.125,3.19,.132,WOOD,.011)
            box(x,.107,z,.222,.23,.207,DARK,.012)
            box(x,2.867,z,.185,.143,.154,GOLD)
    for z in [-.81,.779]:
        box(0,3.062,z,3.206,.145,.167,DARK,.013)
    for j in range(9):
        x=(j-4)*.384
        shade=[color,trim][j%2]
        for side in [-1,1]:
            box(x,3.335,side*.613,.391,.091,1.393,shade,.018,(side*.43,0.,0))
        box(x,2.959,1.212,.387,.231,.087,shade,.01)
        rod(x,2.863,1.218,.191,.099,shade,steps=12,rot=(pi/2,0,0))
    box(0,3.64,0,3.699,.102,.169,color)
    box(0,.413,.619,2.827,.79,.656,'AC6E3F',.022)
    for i in range(11):box((i-5)*.24,.395,.941,.222,.657,.076,LIGHT if i%2 else WOOD,.009)
    box(0,.848,.661,3.053,.139,.936,LIGHT,.025)
    box(0,.252,.998,2.765,.362,.032,color)
    box(0,.51,.999,2.817,.039,.043,trim,.004)
    for x in [-1.328,1.328]:
        k.add_lantern_fixture((x,2.443,.594),.865,True)
        box(x,1.273,-.694,.139,1.947,.103,WOOD)
    box(.0,1.297,-.682,2.54,1.517,.083,trim)
    for i in range(4):
        box(.0,.517+i*.416,-.624,2.679,.066,.065,color)
    for x in [-1.19,1.19]:
        box(x,1.378,-.619,.061,1.631,.067,color)
    for x in [-1.27,1.27]:star(x,.277,1.072,.097,GOLD)


@asset("fair")
def spring_stand():
    stall('D97569','FFF0CE')
    for s in [-1,1]:
        flowerpot(s*1.184,.921,.834,0 if s<0 else 1)
        k.add_flower_clump((s*1.521,.0,1.165),.349,int(s>0),seed=85)
    for x in [-.97,.919]:
        box(x,1.788,-.54,.398,.521,.026,'FFFAD9',.013,(0.,0,.091))
        for i in range(3):box(x,1.776-i*.071,-.517,.279,.026,.016,WOOD,.003)
        ball(x,1.973,-.512,.038,.036,.026,'E8494F',7)


@asset("fair")
def summer_stand():
    stall('236071','8BC3B0')
    for side in [-1,1]:
        k.add_barrel((1.424*side,.0,1.18),.718)
        for i in range(2):
            x=side*(.746+.349*i)
            h=1.58+.24*i
            tube([(x,3.12,.051),(x,h+.159,.051)],.015,DARK)
            ball(x,h,.05,.152,.208,.157,LAMP if i==0 else TILE)
            rod(x,h-.187,.05,.094,.076,GOLD)


@asset("fair")
def winter_stand():
    for side in [-1,1]:
        x=side*1.603
        box(x,1.398,-.789,.163,2.789,.147,DARK)
        rod(x,2.831,-.789,.143,.112,GOLD,steps=10)
        star(x,3.035,-.787,.165,LAMP)
        k.add_lantern_fixture((x,2.016,-.59),1.137)
    for j in range(14):
        box((j-6.5)*.222,1.462,-.793,.211,2.424,.097,'356575' if j%2 else '285465')
    for y in [.241,2.703]:box(.0,y,-.775,3.419,.153,.144,LIGHT)
    for side in [-1,1]:
        for i in range(4):
            star(side*(.495+.267*i),1.988+.242*sin(i+.177),-.69,.134 if i%2 else .09,CREAM)
        box(side*1.19,.356,.538,.282,.751,.652,WOOD)
        box(side*1.19,.221,.538,.352,.093,.782,GOLD)
    box(0,.804,.669,3.011,.157,.943,WOOD,.022)
    box(0,.891,.652,2.806,.025,.881,'90B3B3')
    box(0,.497,1.168,2.776,.818,.045,'266473')
    for y in [.191,.823]:box(.0,y,1.201,2.844,.068,.036,CREAM,.005)
    star(0,.485,1.244,.279,'FCD166')
    for x in [-.71,.71]:
        box(x,.514,1.214,.818,.053,.035,'EDCEA5')
        flowerpot(x*1.5,.923,.779,2)


@asset("fair")
def autumn_table():
    for x in [-1.18,1.18]:
        for z in [-.418,.421]:box(x,.367,z,.153,.729,.167,WOOD)
    for j in range(7):box(0,.758,(j-3)*.188,3.216,.115,.182,LIGHT if j%2 else WOOD)
    box(0,.826,0,.946,.031,1.403,'B35327',.003)
    for side in [-1,1]:
        box(0,.555,side*.674,.92,.62,.035,'B35327',.006)
        for x in [-.811,1.034]:
            rod(x,.855,side*.263,.274,.051,CREAM,steps=16)
            rod(x,.883,side*.263,.221,.025,'FAF2DA',steps=16)
            for i in range(2):box(x+.321+.03*i,.858,side*.314,.025,.03,.417,DARK,.006)
            rod(x-.326,.94,side*.391,.079,.19,BLUE,.102,10)
            rod(x-.326,1.033,side*.391,.081,.021,'AF6932',steps=10)
        for x in [-.368,.368]:box(x,.847,0,.042,.027,1.405,'EEC988',.003)
    for x in [-1.301,1.453]:
        rod(x,.943,0,.062,.227,CREAM)
        ball(x,1.104,0,.044,.091,.044,LAMP)


@asset("fair")
def pumpkin_dish():
    rod(0,.029,0,.502,.054,CREAM,steps=18)
    for i in range(10):
        a=i*tau/10
        ball(.26*sin(a),.223,.259*cos(a),.152,.169,.168,'E4762B' if i%2 else 'F09B38',9)
        ball(.268*sin(a),.352,.264*cos(a),.098,.06,.093,'FDB14F')
    rod(0,.346,0,.224,.054,'F7E4AD')
    for i in range(9):
        a=i*tau/9
        ball(.171*sin(a),.393,.165*cos(a),.056,.046,.054,'7DB44B' if i%2 else WHITE)
    ball(.027,.421,.075,.089,.038,.074,TILE)


@asset("fair")
def carrot_pot():
    rod(0,.205,0,.326,.406,'875646',.421,16)
    rod(0,.409,0,.438,.073,GOLD,steps=16)
    rod(0,.444,0,.388,.013,'F98D43',steps=17)
    for x in [-.441,.441]:hoop(x,.377,0,.125,.038,'524641','xy',12)
    for i in range(15):
        a=i*tau/8
        r=.14 if i<8 else .272
        box(sin(a)*r,.456,cos(a)*r,.086,.043,.078,['77AF53',WHITE,'DE5F1F'][i%3],.016,(0,a,0))
    tube([(.091,.471,.0),(.383,.867,.024)],.035,WOOD)
    ball(.088,.471,.0,.097,.031,.121,'E3AC6B')


@asset("fair")
def roasted_corn():
    box(0,.067,0,.735,.134,.956,'623D32',.02)
    box(0,.137,0,.693,.037,.886,'E69A54',.014)
    for x in [-.21,.0,.21]:
        rod(x,.231,0,.096,.783,'DE831E',.096,10,(pi/2,0,0))
        for i in range(9):
            for j in range(5):
                a=.731*j
                ball(x+.089*cos(a),.243+.092*sin(a),(i-4)*.079,.039,.044,.045,
                     'FFD656' if (i*j)%4 else 'EFAB27',7)


@asset("trail")
def tide_pole():
    for side in [-1,1]:
        rod(side*.234,.552,.0,.113,1.34,'6C4938',.09,9)
        for y in [.139,.169,.199,1.065,1.095]:rod(side*.234,y,.0,.117,.026,CREAM,steps=9)
    box(.0,.676,-.038,.497,.791,.131,'B48A63',.021)
    for i in range(11):
        box(.0,.367+i*.059,.041,.369 if i%5==0 else .219,.024,.023,WHITE if i%2 else TILE,.005)
    box(.0,.697,.079,.622,.048,.041,'34789B',.006)
    k.add_lantern_fixture((-.238,1.467,.0),.789)
    tube([(.229,1.18,0),(.227,1.729,.0)],.032,'806241')
    box(.463,1.552,.0,.476,.27,.041,'488D8D',.016)
    star(.433,1.531,.038,.102,GOLD)
    k.add_flower_clump((.237,.006,.142),.178,2,seed=478)


@asset("trail")
def seaglass():
    for i in range(8):
        a=i*2.37
        r=.181*(i%3)+.044
        x,z=r*cos(a),r*sin(a)
        h=.211+.147*sin(i*.33)
        k.add_cyl(.116,.149,h,(x,h*.462,z),['1EADA9','4CD5CD','70E6CE','539DD2'][i%4],seg=6,rot_g=(.24,0,-.247),bevel_caps=.024)
        k.add_cyl(.152,.018,.173,(x+.047,h+.064,z+.056),['79EFF2','ABF1DC','2AC6DD'][i%3],seg=6,rot_g=(.24,0,-.247))
    for i in range(5):
        a=i*1.318
        ball(.449*cos(a),.036,.431*sin(a),.123,.116,.111,'BEB096',8,.11)


@asset("trail")
def tidal_crate():
    for x in [-.307,.307]:
        box(x,.179,.0,.146,.342,.849,'814F32')
    for j in range(8):
        box((j-3.5)*.111,.338,.0,.11,.136,.881,['B46D37','DA904B'][j%2],.012)
    crate(.032,.413,-.137,.577,['43C9BB','93E6F2','1BA8A4'])
    ball(-.261,.581,.164,.207,.169,.19,'E4B977',7,.115)
    hoop(-.232,.712,.176,.139,.025,'A67B49')
    for i in range(4):hoop(.206,.433+.029*i,.244,.127,.021,CREAM)


@asset("trail")
def trail_marker():
    box(.0,.514,.0,.092,1.136,.096,'815637',.015)
    box(.0,.261,.0,.153,.315,.165,WOOD,.012)
    box(.0,.886,.037,.677,.337,.082,GREEN,.031)
    star(0,.901,.093,.131,CREAM)
    rod(.0,1.086,.0,.084,.052,GOLD)
    ball(0,1.191,0,.063,.116,.064,PEACH)
    for i in range(4):
        a=i*pi*.5
        ball(.1*cos(a),.041,.112*sin(a),.093,.091,.091,'9E997A',7,.132)


@asset("trail")
def field_journal():
    box(0,.032,.0,.522,.059,.371,BLUE,.016,(0,.193,0))
    box(.0,.086,.0,.498,.073,.341,WHITE,.008,(0,.193,0))
    box(.0,.127,.0,.526,.031,.371,'377B7B',.011,(0,.193,0))
    star(.0,.145,.0,.103,GOLD)
    for j in range(5):
        rod(-.241,.086,-.089+j*.056,.018,.151,GOLD,steps=8)
    tube([(.301,.064,.072),(.274,.143,-.18),(.017,.297,-.38)],.036,LIGHT,8)



# The survey grid uses metres. The warehouse side of the quay rests on six
# dry rows, with another four rows for piles and a rope-railed landing.
@asset('landing')
def wharf_deck():
    for z in [-2.12, .39, 2.31]:
        for x in [-2.253, -1.04, 1.05, 2.246]:
            rod(x, -.502, z, .106, 2.358 if abs(x)>1.72 else .94, DARK, .09, 9)
            if abs(x)<1.72: continue
            for r in range(3):rod(x,.429+r*.044,z,.117,.037,CREAM,steps=9)
        box(0,-.132,z,4.69,.124,.171,WOOD)
    for i in range(21):
        z=-2.33+i*.232
        box(0,-.031,z,4.702,.12,.221,['AD603F','C98753','B87A45','CC8550'][i%4])
        for x in [-2.061,2.065]:
            rod(x,.031,z,.017,.007,METAL,steps=6)
    for sign in [-1,1]:
        x=2.248*sign
        for start,end in [(-2.12,.39),(.39,2.31)]:
            tube([(x,.461-.241*sin(pi*i/12),start+(end-start)*i/12) for i in range(13)],.027,CREAM)
        k.add_lantern_fixture((x,.91,-2.123),.741)
        k.add_lantern_fixture((x,.91,2.311),.861)
    cargo_hook(1.182,1.136,2.07)
    for i in range(5):hoop(-1.588,.072+.043*i,1.267,.291,.023,'F4C286',seg=15)
    hoop(1.617,.043,1.922,.267,.071,TILE)
    for i in range(4):
        a=pi*.5*i
        tube([(1.617+.267*cos(a+j*.1),.044,1.922+.267*sin(a+j*.1)) for j in [-1,0,1]],.077,CREAM)
    for x in [-1.371,-.867]:box(x,-.381,2.445,.077,.983,.057,DARK)
    for i in range(4):box(-1.115,-.073-i*.218,2.448,.529,.049,.066,LIGHT)
    crate(-.854,.048,1.584,.562,['669536','ABDA50','F8EF7D'])
    crate(-1.725,.026,-1.681,.614)
    k.add_barrel((1.81,.034,-.123),.814)

@asset('landing')
def packing_tent():
    # Scalloped coral and canvas roof with a brass weighing scale.
    for x in [-1.241,1.241]:
        for z in [-.742,.753]:
            rod(x,1.,z,.053,2.,WOOD,.039,8)
            rod(x,.123,z,.079,.246,DARK,steps=8)
    for z in [-.742,.753]:box(0,1.93,z,2.684,.091,.132,WOOD)
    for i in range(9):
        x=(i-4)*.308
        tone=['D95444','FFEED0'][i%2]
        for sign in [-1,1]:
            box(x,2.131,sign*.458,.311,.067,1.04,tone,.013,(sign*.476,0,0))
            box(x,1.831,sign*.927,.307,.211,.061,tone,.019)
            ball(x,1.732,sign*.925,.154,.086,.039,tone,8)
    tube([(-1.238,1.69,-.679),(-.422,1.475,-.548),(.6,1.495,-.671),(1.238,1.69,-.679)],.013,DARK)
    for i in range(7):ball(-1.001+i*.33,1.392+.135*abs(i-3)/3,-.602,.041,.081,.042,LAMP)
    for x in [-1.041,.232]:
        for z in [-.14,.402]:box(x,.378,z,.103,.754,.116,WOOD)
    for i in range(4):box(-.379,.757,-.201+i*.209,1.567,.104,.193,'D29654')
    rod(-.827,.829,.037,.156,.074,METAL)
    rod(-.827,1.082,.037,.029,.471,GOLD)
    rod(-.827,1.163,.106,.177,.119,STEEL,steps=18,rot=(pi*.5,0,0))
    rod(-.827,1.163,.184,.138,.039,CREAM,steps=18,rot=(pi*.5,0,0))
    box(-.827,1.2,.217,.011,.13,.018,TILE,.001,(0,0,-.372))
    rod(-.827,1.348,.046,.136,.066,GOLD,.221)
    crate(-.148,.823,.071,.451,['FFCE5C','F08A42'])
    for i in range(3):box(.234,.824+.019*i,.411,.244,.019,.176,WHITE,.004,(0,.134*i,0))
    k.add_barrel((.94,.0,-.319),.873)
    crate(.833,.02,.478,.633,['779A33','A8C93C'])
    flowerpot(-1.327,0,.958,2)

@asset('landing')
def shore_pump():
    box(0,.112,0,.74,.217,.518,'514339')
    rod(.04,.394,0,.213,.374,'377877',steps=12,rot=(0,0,pi*.5))
    for sign in [-1,1]:
        rod(sign*.194,.397,0,.226,.067,METAL,steps=12,rot=(0,0,pi*.5))
        rod(sign*.26,.397,0,.118,.081,GOLD,steps=12,rot=(0,0,pi*.5))
    tube([(-.342,.017,-.422),(-.342,.298,-.422),(-.342,.391,-.326),(-.342,.391,0)],.052,'A65C33')
    tube([(.313,.389,0),(.394,.394,0),(.462,.308,0),(.462,.011,0)],.071,'CF824C')
    rod(.04,.621,0,.053,.172,GOLD,steps=8)
    hoop(.04,.73,0,.16,.023,TILE)
    for i in range(3):
        a=tau/3*i
        tube([(.04,.73,0),(.04+.14*cos(a),.73,.14*sin(a))],.012,TILE)
    rod(-.028,.477,.219,.107,.054,METAL,steps=12,rot=(pi*.5,0,0))
    rod(-.028,.477,.255,.082,.027,CREAM,steps=12,rot=(pi*.5,0,0))
    box(-.019,.511,.274,.008,.088,.01,TILE,.001,(0,0,-.467))

@asset('landing')
def stepping_stones():
    for i in range(9):
        x=.089*sin(i*1.346)
        z=-1.27+i*.316
        box(x,.027,z,1.212+.174*cos(i*1.853),.082,.309+sin(i)*.013,
            ['CEB192','DEC09A','D1AE88'][i%3],.038,(0,.063*cos(i),0))
        if i%3:box(x+.899*(-1 if i%2 else 1),.018,z,.316,.067,.265,'E5C6A4',.027,(0,.264,0))



@asset('work_rows')
def cut_rows():
    rng=Random(2931)
    for x in [-.9,-.45,0,.45,.9]:
        for i in range(9):
            z=-.978+i*.239+rng.uniform(-.035,.035)
            for j in range(3):
                dx=rng.uniform(-.089,.089)
                h=rng.uniform(.064,.157)
                rod(x+dx,.5*h,z+rng.uniform(-.043,.065),.019,h,rng.choice(['DDB252','BC954E','90A84D']),.009,5,rot=(dx,0,-dx*2.29))
            if i%3==0:
                box(x+.129,.047,z+.07,.045,.039,.244,'DFB662',.004,(0,rng.uniform(-.911,.911),.042))

@asset('work_rows')
def seeded_rows():
    rng=Random(9512)
    for x in [-.9,-.45,0,.45,.9]:
        for i in range(7):
            z=-.965+i*.321
            ball(x,-.026,z,.142,.069,.151,rng.choice(['9B5D3B','9A5836','A06943']),6,.06)
            for j in range(2):ball(x+rng.uniform(-.046,.046),.041,z+rng.uniform(-.067,.067),.019,.018,.032,'F2CF82',6)

@asset('work_rows')
def field_cart():
    # A folding field bin, tied canvas rim and two offset spoked wheels.
    for sign in [-1,1]:
        x=sign*.576
        rod(x,.336,0,.343,.113,'394849',steps=16,rot=(0,0,pi*.5))
        rod(x+sign*.066,.336,0,.241,.097,WOOD,steps=15,rot=(0,0,pi*.5))
        rod(x+sign*.125,.336,0,.089,.097,CREAM,steps=9,rot=(0,0,pi*.5))
        for i in range(6):
            a=tau*i/6
            tube([(x+sign*.117,.336,0),(x+sign*.117,.336+.257*cos(a),.257*sin(a))],.021,CREAM)
        box(.414*sign,.512,.576,.067,.084,1.93,WOOD,.009,(.14,0,0))
    box(0,.457,0,1.02,.171,1.284,DARK)
    for x in [-.479,.479]:
        for z in [-.59,.59]:box(x,.802,z,.082,.671,.082,LIGHT)
    for i in range(3):
        for sign in [-1,1]:
            box(.475*sign,.616+.192*i,.0,.067,.168,1.116,['B97543','C58F50',GREEN][i])
            box(.0,.616+.192*i,.595*sign,.942,.168,.077,['B97543','C58F50',GREEN][i])
    for i in range(11):
        for j in range(8):
            y=.969+.24*cos((i-5)*.275)*cos((j-3.51)*.334)
            ball((j-3.51)*.111,y,(i-5)*.099,.071,.067,.082,['E98842','FCB442','F09A47'][(i+j)%3],7)
    star(0,.818,.643,.157)



@asset('cutter')
def grain_table():
    for sign in [-1,1]:
        x=.808*sign
        box(x,.105,0,.088,.213,.395,TILE)
        box(x,.169,.096,.092,.109,.267,'E46F2D',.009,(.496,0,0))
        box(x,.202,-.027,.053,.246,.056,STEEL,.014,(.04,0,0))
        rod(x,.233,.0,.091,.067,GOLD,steps=10,rot=(0,0,pi*.5))
        tube([(.348*sign,.331,-.583),(.574*sign,.127,-.293),(.689*sign,.082,0.)],.044,STEEL)
    rod(0,.071,-.099,.069,1.536,'486D64',steps=12,rot=(0,0,pi*.5))
    box(.0,.057,.009,1.561,.064,.267,'BC442C')
    for i in range(19):
        box((i-9)*.083,.021,.139,.044,.024,.136,CREAM,.006,(.083,0,0))
    for side in [-1,1]:
        box(side*.617,.136,-.129,.34,.051,.105,GOLD)

@asset('cutter')
def reel():
    rod(0,0,0,.027,1.63,DARK,steps=9,rot=(0,0,pi*.5))
    for i in range(5):
        a=tau*i/5
        y,z=.136*cos(a),.136*sin(a)
        box(.0,y,z,1.431,.044,.037,GOLD,.005,(a,0,0))
        for j in range(15):
            tube([((j-7)*.093,y,z),((j-7)*.093,y*1.243,z*1.243)],.009,METAL,5)
        for x in [-.729,0,.729]:
            tube([(x,0,0),(x,y,z)],.017,WOOD,5)
    for x in [-.729,.729]:
        hoop(x,0,0,.14,.017,WOOD,plane='yz',seg=10)



@asset('first_light')
def morning_star():
    # A brass lapel pin with the town gem and two folded leaves.
    star(0,.495,0,.262,'F2A640')
    star(0,.501,.036,.209,'FFDE78')
    ball(0,.504,.075,.089,.096,.055,'4DCBAC',10)
    ball(-.026,.54,.122,.023,.026,.012,LAMP,6)
    for i in [-1,1]:
        tube([(i*.086,.191,0),(i*.244,.247,0),(i*.314,.389,0)],.016,GOLD)
        for n in range(3):
            ball(i*(.23+n*.062),.225+n*.061,0,.053,.099,.04,
                 ['3F8058','689D68','AED66F'][n],8,tilt=(.0,.0,-i*.91))
    rod(0,.091,0,.006,.153,'FFF1A2',.089,6)
    rod(0,.186,0,.089,.041,GOLD,.036,6)

@asset('first_light')
def duty_book():
    # Bound notebook open over a wooden clipboard, ribbon, paper tabs, pencil.
    box(0,.057,0,1.291,.113,.918,'935032',.032)
    box(-.005,.111,-.005,1.222,.078,.875,GREEN,.019)
    for sign in [-1,1]:
        box(sign*.299,.178,-.012,.571,.128,.785,'DCC898',.021,(0,0,-sign*.092))
        box(sign*.305,.241,-.011,.571,.024,.793,CREAM,.008,(0,0,-sign*.092))
        for i in range(6):
            z=-.187+i*.081
            box(.307*sign,.265,z,.36+.044*sin(i),.006,.014,'95BEAD',.001,(0,0,-sign*.092))
        box(sign*.309,.268,-.276,.351,.014,.057,TILE if sign<0 else GREEN,.003,(0,0,-sign*.092))
        box(.589*sign,.22,.086,.139,.017,.074,'E48545' if sign>0 else '6C9F8C',.001)
    for i in range(6):hoop(0,.237,-.301+i*.119,.048,.011,GOLD,plane='xy',seg=10)
    box(-.107,.299,.245,.054,.014,.421,'DC5F45',.005)
    rod(.364,.317,.047,.039,.732,'E4AB36',steps=7,rot=(1.513,.255,0))
    rod(.462,.341,.428,.041,.108,'F1C27E',.0,7,rot=(1.513,.255,0))
    star(.259,.311,-.27,.062)



# Hearth, earthenware and plated food. Geometry is assembled at table scale.
def bowl_at(x, y, z, s, glaze='E8EBDA', edge=BLUE, foot=True):
    k.add_lathe([(a*s,b*s) for a,b in [(0,.199),(.049,.228),(.085,.294),(.177,.39),(.31,.444),(.352,.451),(.369,.427),(.26,.38),(.134,.284),(.068,.185)]],(x,y,z),glaze,seg=21)
    if foot:rod(x,y+.037*s,z,.217*s,.079*s,glaze,steps=20)
    hoop(x,y+.343*s,z,.446*s,.018*s,edge,seg=20)
    hoop(x,y+.183*s,z,.389*s,.009*s,edge,seg=20)


def garnish_at(x,y,z,flavor,seed=31):
    rng=Random(seed)
    for i in range(37):
        angle=i*2.3999
        r=.371*sqrt((i+.35)/37)
        color=rng.choice(flavor)
        size=rng.uniform(.024,.061)
        u=x+r*cos(angle)
        w=z+r*sin(angle)
        if i%4:
            box(u,y+.011,w,size*1.61,size,size*1.22,color,.011,(.21,angle,.217))
        else:ball(u,y+.014,w,size,size*.73,size,color,7)
    for i in range(5):k.add_leaf_3d((x,y+.027,z),1.23*i,.471,.17,.069,.009,.06,'82B04A' if i%2 else '539D62',seg_len=3)

@asset('dishes')
def wheat_bowl():
    bowl_at(0,0,0,1,'FFF4CF','2D9A90')
    rod(0,.308,0,.405,.048,'F0CC82',steps=22)
    for i in range(136):
        a=i*2.3999
        r=.377*sqrt(float(i)/136)
        y=.332+.027*(1-r/.377)
        ball(r*cos(a),y,r*sin(a),.021,.012,.041,['EFE0BB','E1C482','FFF0B4'][i%3],6,tilt=(0,a,0))
    for i in range(7):
        a=i*1.592
        r=.149
        hoop(r*cos(a),.374+i*.001,r*sin(a),.034,.011,'6B9854',seg=8)

@asset('dishes')
def green_stew():
    bowl_at(0,0,0,1,'FDE8BC','DE6241')
    rod(0,.305,0,.413,.039,'E4AE54',steps=23)
    garnish_at(0,.319,0,['87BF45','E37D30','FFE275','42833A','89BF3A','F5973D'])

@asset('dishes')
def pea_cake():
    k.add_lathe([(0,.32),(.025,.41),(.079,.518),(.1,.506),(.059,.365),(.054,.014)],(0,0,0),'D1EDEE',seg=21)
    hoop(0,.108,0,.51,.017,BLUE)
    for n in range(3):
        x,z=.041*cos(n*2.37),.019*sin(n*2.37)
        y=.115+n*.115
        rod(x,y,z,.369,.107,'B37139',.384,16)
        rod(x,y+.051,z,.372,.028,'EAB561',.348,17)
        for i in range(20):
            a=i*2.4
            r=.313*sqrt(float(i)/20.)
            ball(x+r*cos(a),y+.065,z+r*sin(a),.041,.01,.025,['75AA54','8B4F26','FBD48B'][i%3],6,tilt=(0,a,0))
    ball(.021,.448,.015,.146,.052,.146,CREAM)
    for i in range(4):k.add_leaf_3d((0,.492,.01),1.67*i,.196,.16,.078,.008,.07,'66AC57',seg_len=4)

@asset('dishes')
def summer_pot():
    bowl_at(0,0,0,1,'749EB2',CREAM)
    rod(0,.296,0,.405,.062,'D65631',steps=23)
    garnish_at(0,.322,0,['FB9542','E05530','FFB748','FFC327','689842'],48)
    for dx in [-.17,.094]:
        rod(dx,.358,-.098,.126,.122,'E79139',steps=11,rot=(1,.0,0))
        for i in range(12):
            a=i*tau/12
            for j in range(3):
                ball(dx+.118*cos(a),.37+.118*sin(a),-.103+.05*j,.041,.039,.033,'FECB3D' if (i+j)%2 else 'FFE171',6)

@asset('dishes')
def winter_hotpot():
    k.add_lathe([(0,.304),(.047,.39),(.287,.48),(.34,.49),(.394,.451),(.383,.41),(.216,.383)],(0,0,0),'85442A',seg=18)
    for sign in [-1,1]:hoop(.538*sign,.311,0,.101,.035,'694837','xy',13)
    hoop(.0,.384,.0,.446,.024,'D18E5D',seg=18)
    rod(.0,.32,.0,.419,.055,'DEAD6B',steps=18)
    for i in range(6):
        a=i*tau/6
        x,z=.256*cos(a),.256*sin(a)
        rod(x,.392,z,.117,.092,'FFF1C8',steps=10)
        hoop(x,.439,z,.083,.005,'ECDCAE',seg=10)
    for i in range(14):k.add_leaf_3d((0,.38,-.042),i*2.4,.727,.287,.122,.018,.066,'69A94D' if i%2 else 'A4BC57',seg_len=5)
    for i in range(4):ball(.066*sin(i*1.582),.524,.068*cos(i*1.582),.047,.025,.037,'E58542',7)

@asset('dishes')
def ship_bento():
    box(0,.118,0,.958,.227,.692,'7D3427',.047)
    box(0,.213,0,.976,.041,.703,'B54932',.028)
    box(0,.23,0,.892,.019,.618,'471E21')
    box(-.015,.267,0,.03,.071,.614,TILE)
    box(.207,.268,-.036,.423,.073,.021,TILE)
    for j in range(3):
        ball(-.246,.272,-.19+j*.19,.174,.107,.097,'F4B049',9)
        for i in [-1,0,1]:box(-.246+i*.069,.369,-.19+j*.19,.021,.018,.079,CREAM,.004,(0,.24,0))
    for j in range(3):
        for i in range(5):
            ball(.071+.077*i,.264+.041*(j%2),-.236+j*.061,.051,.049,.046,'84B34A' if (i+j)%3 else '9CD160',8)
    for i in range(4):
        rod(.1+i*.084,.299,.14,.089,.087,'DD672C',.084,9,(0,0,1.17))
        rod(.096+i*.084,.299,.14,.093,.019,'FBA033',.09,9,(0,0,1.17))
    for j in [0,1]:box(0,.291,.346+.041*j,.894,.031,.029,LIGHT,.006)
    box(-.295,.294,.368,.157,.037,.107,GREEN)

@asset('dishes')
def stockpot():
    k.add_lathe([(.0,.494),(.043,.544),(.231,.564),(.442,.553),(.471,.582),(.509,.584),(.512,.534),(.094,.509)],(0,0,0),'226B71',seg=24)
    for y,r,col in [(.048,.529,METAL),(.439,.553,GOLD),(.51,.561,WHITE)]:hoop(0,y,0,r,.019,col,seg=24)
    for side in [-1,1]:
        tube([(.544*side,.394,-.117),(.711*side,.431,-.106),(.727*side,.427,.106),(.54*side,.384,.111)],.039,METAL)
        rod(.721*side,.429,0,.045,.215,WOOD,steps=9,rot=(pi/2,0,0))
        for z in [-.11,.11]:ball(.553*side,.391,z,.042,.041,.044,GOLD)
    star(0,.261,.567,.12)

@asset('dishes')
def broth():
    rod(0,0,0,.521,.05,'EAAA47',steps=25)
    garnish_at(0,.026,0,['8EB944','D9632E','FFF1BB','EAC63B','FF9138','AFCF5B'],349)
    for i in range(12):
        a=i*tau/12
        ball(.46*cos(a),.022,.46*sin(a),.049,.021,.068,'F5CA7F',7,tilt=(0,-a,0))

@asset('dishes')
def ladle():
    tube([(.0,.03,.0),(.051,.161,.014),(.243,.659,.086)],.021,'A4A789')
    tube([(.243,.659,.086),(.31,.899,.119)],.039,'A75830')
    k.add_lathe([(0,.052),(.016,.099),(.064,.134),(.117,.143),(.082,.109),(.027,.066)],(0,0,0),'DBAC59',seg=14)



def canister(x,y,z,s,tone='A85935'):
    k.add_lathe([(a*s,b*s) for a,b in [(0,.13),(.054,.15),(.284,.15),(.328,.116),(.381,.116)]],(x,y,z),tone,seg=14)
    rod(x,y+.368*s,z,.142*s,.067*s,WOOD,steps=14)
    rod(x,y+.433*s,z,.046*s,.064*s,LIGHT,steps=9)
    box(x,y+.213*s,z+.147*s,.169*s,.147*s,.027*s,CREAM,.011)
    box(x,y+.221*s,z+.166*s,.097*s,.021*s,.012*s,tone,.003)


def hearth_prep(x,z):
    box(x,.972,z,.959,.064,.606,'C58650',.028)
    box(x+.556,.972,z,.31,.064,.174,'C58650',.027)
    for i in range(8):
        a=i*1.3
        u,v=x-.119+.257*cos(a),z-.049+.151*sin(a)
        rod(u,1.025,v,.066,.042,'ED813C',.063,8)
    for i in range(3):k.add_leaf_3d((x+.091,1.014,z+.067),-.43+i*.331,.33,.338,.103,.012,.053,'84BC53' if i%2 else '449757',seg_len=4)


@asset('hearth')
def cooking_house():
    rng=Random(53)
    # Open farm kitchen, split-cane racks and an unglazed serving window.
    for i in range(21):
        box(-3.0+i*.301,-.09,0,.292,.175,4.64,rng.choice(['AB6842','AB7047','B57549','B57342']),.013)
    for x in [-3.116,3.116]:
        for z in [-1.942,2.176]:
            box(x,.276,z,.197,.754,.183,'743F2E')
            box(x,.13,z,.252,.262,.229,STONE)
        for i in range(13):
            box(x,.386,-1.873+i*.33,.102,.818,.319,'B87346')
        box(x,.856,.06,.171,.139,4.334,LIGHT)
    box(0,1.62,-2.04,6.444,3.284,.168,'EED4AC')
    for r in range(5):
        for j in range(18):
            x=(j-8.5)*.35
            box(x,.801+r*.171,-1.943,.338,.157,.047,['4B978E','6EAE96','95C39D','498378'][(j+r*3)%4] if r<4 else 'E2B559',.012)
    for n in range(17):box((n-8)*.371,.407,-1.731,.35,.991,.49,['9E5942','AD663F'][n%2])
    box(0,.913,-1.688,6.397,.112,.641,WOOD)
    for sign in [-1,1]:
        for x in [1.351,3.046]:
            box(x*sign,1.758,-1.884,.172,3.691,.19,'7D4430')
            box(x*sign,2.859,-1.762,.278,.182,.314,WOOD)
        for i in range(3):
            h=1.406+i*.513
            box(sign*2.193,h,-1.733,1.557,.071,.426,WOOD,.012)
            for j in range(4):
                x=sign*(1.656+j*.346)
                if i==0 and j==2:
                    for n in range(4):bowl_at(x,h+.041+.043*n,-1.713,.341,'FFF7E3',BLUE)
                elif i==1 and j in [0,1]:
                    box(x,h+.091,-1.694,.317,.128,.317,GREEN)
                    for m in range(3):ball(x+(m-1)*.071,h+.21,-1.661,.069,.096,.097,'F3C34B' if sign<0 else 'E86934',7)
                else:canister(x,h+.041,-1.677,rng.uniform(.699,.949),rng.choice(['D05A38','59796D','487080','CD7D33','9C5D40']))
        box(sign*2.229,.482,-1.951,1.301,.712,.074,'844932')
        for n in range(3):box(sign*2.229,.241+n*.273,-1.942,1.264,.239,.129,'BF7C49')
    box(0,2.713,-1.925,6.406,.203,.237,WOOD)
    box(0,2.078,-1.909,2.5,1.113,.088,'90BEB3')
    for i in range(4):
        for j in range(2):
            x=-.919+i*.624
            box(x,1.813+.543*j,-1.832,.559,.511,.042,'B2DECF' if j==1 else '9CCAAD',.009)
            box(x-.03,1.825+.536*j,-1.8,.087,.436,.016,'D5E4BF',.009,(0,0,-.618))
    for j in range(5):box((j-2)*.623,2.123,-1.793,.065,1.217,.087,WOOD)
    for h in [1.553,2.081,2.637]:box(0,h,-1.758,2.519,.067,.108,WOOD)
    for sign in [-1,1]:
        for j in range(4):
            x=sign*(.934+.095*j)
            box(x,2.05,-1.631,.121,1.188,.061,'B74834' if j%2 else 'E46743',.025,(0,.098,sign*.085))
        box(sign*1.077,2.084,-1.581,.375,.098,.074,'FAD28B')
        flowerpot(sign*.829,.977,-1.547,1 if sign<0 else 2)
        rod(sign*.773,1.168,-1.472,.158,.065,'ABC986',steps=10)
    for x in [-.338,.067,.428]:canister(x,.984,-1.766,.79,TILE if x<0 else GREEN)
    for sign in [-1,1]:
        # Side trellis and a dangling copper pan or tied bunch of herbs.
        for z in [-1.606,-.867,.0]:
            box(sign*3.058,1.799,z,.101,1.841,.084,DARK)
        box(sign*3.047,2.791,-.721,.137,.101,2.219,WOOD)
        box(sign*2.942,1.665,-.727,.217,.079,1.294,LIGHT)
        k.add_barrel((sign*2.692,.006,-.939),.997)
        crate(sign*2.654,.001,-.217,.659,['86AD54','FA9032','E67431'])
        for j in range(3):
            x,z=sign*(2.79+.013*j),-.768+.38*j
            tube([(sign*3.017,2.78,z),(x,2.708,z),(x,2.443,z)],.017,METAL)
            if sign>0:
                rod(x,2.296,z,.186,.064,['80432C',METAL,'865B39'][j],steps=14,rot=(0,0,pi*.5))
                rod(x-sign*.033,2.298,z,.164,.016,'E59356',steps=13,rot=(0,0,pi*.5))
            else:
                for n in range(5):
                    a=n*2.399
                    tube([(x,2.437,z),(x+.096*cos(a),2.278,z+.083*sin(a))],.017,'5C8A3F')
                    rod(x+.096*cos(a),2.168,z+.083*sin(a),.017,.282,'E75A30',.064,7)
    box(0,3.081,-1.891,6.421,.169,.283,DARK)
    box(0,2.961,-.332,6.324,.118,.166,'874F32')
    for sign in [-1,1]:
        x=sign*1.921
        tube([(x,2.983,-.314),(x,2.539,-.314)],.016,METAL)
        rod(x,2.534,-.314,.163,.145,WOOD,.084,12)
        rod(x,2.417,-.314,.346,.184,'266E68',.132,15)
        hoop(x,2.332,-.314,.336,.021,GOLD,seg=15)
        ball(x,2.296,-.314,.097,.136,.095,LAMP)
    # Maple worktop, drawers and drying aprons.
    for sign in [-1,1]:
        box(sign*1.762,.42,.861,1.904,.849,1.244,'915338')
        for j in range(4):
            x=sign*(1.033+.452*j)
            box(x,.441,1.493,.446,.747,.061,'7CA18E' if sign>0 else 'A75232')
            box(x,.431,1.537,.346,.617,.034,'548375' if sign>0 else 'C86F3F')
            ball(x,.68,1.58,.041,.042,.028,GOLD)
    for j in range(7):
        box(0,.879,.215+j*.202,5.744,.119,.195,['E4B270','DC9E5E','DEA664'][j%3],.009)
    for i in range(11):box(-1.858+.06*i,.653,1.638,.061,.601,.062,WHITE if i%3 else 'E06043',.012)
    box(-1.571,.943,1.397,.661,.036,.428,WHITE,.016)
    # Raised kitchen runner for a shorter counter-height cook.
    for j in range(6):
        box(.337,.147,-1.106+.22*j,3.683,.31,.211,['B47146','CE8F52'][j%2],.011)
    # Low arched wood stove.
    for i in range(5):
        for j in range(5):
            x=(j-2)*.316
            if i in [1,2,3] and j in [1,2,3]:continue
            box(x,.101+i*.177,1.499,.305,.166,.176,['9C5C46','AB674D','99523A'][(i+j)%3])
    box(0,.433,1.401,1.629,.819,.098,'3F302B')
    box(.0,.957,.867,1.581,.059,1.182,'454C4F')
    rod(.0,1.011,.832,.566,.093,METAL,steps=20)
    hoop(.0,1.047,.832,.452,.037,LAMP,seg=21)
    for x in [-.234,.0,.263]:
        rod(x,.327,1.547,.081,.311,DARK,steps=8,rot=(pi/2,-.33*x,0))
        ball(x,.474,1.562,.101,.183,.075,LAMP,8)
        ball(x-.023,.531,1.585,.042,.124,.055,'EF7E37',8)
    for i in range(5):box((i-2)*.177,.453,1.633,.032,.511,.042,METAL)
    # Keep cutting ingredients and the finished plate separate.
    hearth_prep(-1.551,.936)
    for i in range(3):canister(-2.629+.337*i,.958,.37,.841,[TILE,BLUE,MOSS][i])
    bowl_at(-2.361,.958,1.029,.442)
    for i in range(2):bowl_at(2.415,.958+i*.081,1.124,.459)
    for x in [1.116,1.439,1.768,2.01]:
        ball(x,1.114,.379,.155,.157,.142,'F1A147' if x<1.6 else 'D94833',10)
        rod(x,1.263,.381,.029,.067,'6F8B43',steps=6)
    flowerpot(2.547,.949,.435,1)
    rod(1.481,.968,1.044,.516,.052,'A56845',steps=21)
    hoop(1.481,.997,1.044,.458,.014,'DD995C',seg=20)
    for x in [-2.49,2.497]:
        rod(x,.086,1.982,.303,.134,DARK,steps=12)
        rod(x,.322,1.982,.109,.477,WOOD,steps=10)
        rod(x,.586,1.982,.334,.117,'BF7752',steps=13)
    box(0,.006,2.037,3.64,.032,.49,'57756C')
    for i in range(18):box(-1.71+i*.201,.023,2.071,.11,.006,.273,'ABC6AB',.002,(0,.275,0))



@asset('cookware')
def griddle():
    k.add_lathe([(.0,.047),(.01,.46),(.052,.55),(.172,.621),(.193,.614),(.201,.589),(.083,.536),(.057,.46),(.049,.023)],(0,0,0),'364648',seg=25)
    hoop(0,.187,0,.608,.013,GOLD,seg=26)
    tube([(-.563,.121,-.06),(-.674,.214,-.141),(-.894,.275,-.242)],.047,METAL)
    tube([(-.829,.261,-.199),(-1.278,.339,-.385)],.063,LIGHT)
    hoop(-1.322,.349,-.413,.049,.016,METAL,seg=10)
    for i in [-1,1]:
        ball(-.54,.112,-.061+.036*i,.026,.022,.021,GOLD,7)

@asset('cookware')
def pancake():
    for sign in [-1,1]:
        rod(0,sign*.032,0,.386,.038,'CE893B' if sign>0 else 'EDBC69',.379,21)
        for j in range(39):
            a=j*2.3999
            r=.358*sqrt(j/39.)
            ball(r*cos(a),sign*.05,r*sin(a),.042,.009,.027,['96BE4F','BA7132','F5CF81','D89340'][j%4],7,tilt=(0,a,0))
    rod(0,0,0,.391,.064,'E3A04B',.392,21)

@asset('cookware')
def spatula():
    box(-.174,-.059,0,.27,.027,.213,'D29B5A',.017,(0,0,.167))
    tube([(-.097,-.056,0),(.0,.0,.0),(.311,.253,.109)],.026,'8F4F3B')
    tube([(.311,.253,.109),(.598,.431,.181)],.041,WOOD)
    rod(.567,.416,.172,.051,.047,GOLD,steps=8,rot=(0,0,-1.055))

@asset('cookware')
def corn_broth():
    rod(0,0,0,.528,.048,'CA4C2E',steps=24)
    garnish_at(0,.029,0,['FEB438','E98427','FFF1AC','DD4C27','F08437','E9B736'],2901)
    for dx in [-.246,.174]:
        rod(dx,.086,-.046,.119,.153,'DE7A18',steps=13,rot=(1.12,.0,0))
        for i in range(11):
            a=i*tau/11
            for j in range(4):
                ball(dx+.115*cos(a),.092+.107*sin(a),-.143+.058*j,.042,.036,.033,'FFCB4D',6)

@asset('cookware')
def daikon_broth():
    rod(0,0,0,.532,.049,'BA7143',steps=25)
    for i in range(9):
        a=i*tau/9.
        x,z=.354*cos(a),.354*sin(a)
        rod(x,.063,z,.101,.084,'FFF2D1',steps=12)
        hoop(x,.107,z,.069,.004,'EBCFB4',seg=9)
        for j in range(2):k.add_leaf_3d((x*.48,.031,z*.48),a+.115*j,.553,.217,.117,.018,.091,'6FA44C' if j else '4B823A',seg_len=5)
    for i in range(5):
        ball(.114*cos(1.21*i),.103,.114*sin(1.21*i),.076,.05,.072,'DE7A33',7)

@asset('cookware')
def grain_broth():
    rod(0,0,0,.532,.049,'E4C28A',steps=25)
    for i in range(164):
        a=i*2.395
        r=.49*sqrt(i/164.)
        y=.029+.023*sin(a*.47+r)
        ball(r*cos(a),y,r*sin(a),.028,.016,.048,['FFEAB9','CEAA6C','EDCE7C'][i%3],6,tilt=(0,a,0))
    for i in range(11):
        a=i*2.39
        hoop(.29*sin(a),.057,.30*cos(a),.031,.009,'84B162',seg=7)



@asset('badge')
def harvest_seal():
    # A vitreous enamel pin. The bezel is built separately from the tile
    # to allow a soft outline without covering the front of the medal.
    # Rounded-square cross sections with a shoulder and a gently domed face.
    import bmesh
    enamel=bmesh.new()
    prev=[]
    for h,r,z in [(.88,.298,-.319),(.963,.37,-.298),(.997,.409,-.23),
                  (1.,.412,-.182),(.99,.402,-.128),(.958,.37,-.091),
                  (.918,.332,-.059),(.849,.288,-.023),(.741,.225,-.009),
                  (.623,.191,-.004),(.46,.149,-.002)]:
        row=[]
        for i in range(4):
            x=(h-r) * (1 if i in [0,3] else -1)
            y=(h-r) * (1 if i in [0,1] else -1)
            for j in range(25):
                a=(i+j/24)*pi*.5
                row.append(enamel.verts.new(k.g2b(x+r*cos(a),y+r*sin(a),z)))
        if prev:
            for i in range(len(row)):
                enamel.faces.new((prev[i-1],prev[i],row[i],row[i-1]))
        else:enamel.faces.new(row[::-1])
        prev=row
    enamel.faces.new(prev)
    k._new_obj('Enamel',enamel,(0,0,0),(0,0,0),'115451')
    def outline(h,r,z,thickness,tint):
        points=[]
        for i in range(4):
            x=(h-r) * (1 if i in [0,3] else -1)
            y=(h-r) * (1 if i in [0,1] else -1)
            for j in range(17):
                a=(i+j/16)*pi*.5
                points.append((x+r*cos(a),y+r*sin(a),z))
        tube(points+points[:1],thickness,tint,12)
    outline(.928,.364,-.062,.037,'0C4843')
    outline(.911,.349,-.036,.035,'E2A248')
    outline(.894,.332,-.016,.016,'FFDC79')
    # Wreath following the arc from the crossing stems to the top grains.
    for s in [-1,1]:
        def pt(a,side,z):
            return (s*cos(a)*(.665+side),.012+sin(a)*(.665+side),z)
        tube([pt(-1.90+j*(2.48/30),.0,.024) for j in range(31)],.027,'F0AF45',12)
        for j in range(5):
            a=-1.128+j*.307
            for side in [-1,1]:
                x,y,z=pt(a+.071*side,.074*side,.053)
                t=-s*(-a+.71*side)
                ball(x+.014,y-.013,z-.041,.075,.152 if side==1 else .127,.035,'0A423B',14,tilt=(0,0,t))
                ball(x,y,z,.068,.147 if side==1 else .122,.064,
                     ['F5A138','FFE17D','F2BB51','FFC45B'][(2*j+(1 if side==1 else 0))%4],20,tilt=(0,0,t))
        a=.471
        ball(*pt(a,0,.038),.081,.167,.073,'FFE18A',22,tilt=(0,0,a*s))
        for j in range(2):
            ball(s*(.249-.113*j),-.572+.084*j,.061,.099,.236,.079,
                 '94D858' if j else '41B890',21,tilt=(0,0,-s*(.995-.51*j)))
        for x,y,r in [(.46,.592,.091),(.275,.413,.029)]:
            k.add_star_3d((s*x,y,.069),r,.34*r,.092,4,'FFF1BB')
    k.add_star_3d((.025,.104,.008),.558,.302,.052,5,'093F3C')
    k.add_star_3d((0,.136,.042),.536,.299,.372,5,'D67820')
    k.add_star_3d((0,.151,.104),.511,.271,.387,5,'FFE394')
    k.add_star_3d((0,.145,.156),.449,.232,.456,5,'FFBE31')
    k.add_star_3d((0,.14,.283),.211,.104,.246,5,'FFE78B')
    k.add_star_3d((0,.155,.369),.145,.088,.226,5,'B3F6D4')
    k.add_star_3d((0,.159,.412),.129,.067,.294,5,'25CCB5')
    # The same pin appears in town at the harvest awards.
    rod(0,-.638,.135,.091,.06,'FCD465',.084,20,(pi/2,.0,.0))
    ball(.0,-.644,.177,.063,.064,.042,'EB5B38',14)



@asset('photo')
def summer_hill():
    rng=Random(91579)
    box(.0,-.307,-.22,36.,.58,35.,'91B854',.038)
    for i in range(34):
        x=-13.6+.85*i
        z=-8.2-rng.uniform(.0,3.4)
        ball(x,-.38,z,3.84,rng.uniform(1.3,3.1),3.2,rng.choice(['668F47','749F52','8EAB47']),16,.045)
    for j in range(73):
        x,z=rng.uniform(-9.5,9.5),rng.uniform(-6.5,5.1)
        if abs(x)<2.45 and abs(z)<1.44:continue
        ball(x,-.04,z,.7,.037,.41,rng.choice(['81AE51','9AB852','81AB45']),10,.024)
    for j in range(136):
        x,z=rng.uniform(-8.5,8.5),rng.uniform(-6.31,5.8)
        if x*x+.8*z*z<2.74:continue
        for i in range(4):
            a=rng.random()*tau
            h=rng.uniform(.035,.186)
            k.add_leaf_3d((x,-.017,z),a,rng.uniform(.45,1.05),h,.055,.012,.019,rng.choice(['B4CC5F','74A24B','508844','65983B']))
        if rng.random()>.64:
            y=rng.uniform(.05,.22)
            tube([(x,-.019,z),(x,y,z+.02)],.01,'748D3C',6)
            tint=rng.choice(['FFF7B1','ED8761','FFD075','FAFBEC'])
            for i in range(5):
                a=i*tau/5.
                ball(x+.035*cos(a),y,z+.02+.035*sin(a),.032,.024,.036,tint,6)
            ball(x,y+.014,z+.022,.027,.024,.03,'F59D27',7)
    for x,z in [(-2.34,1.97),(-1.67,1.29),(1.96,1.15),(1.75,2.37),(-2.805,-.68),(2.14,-.77),(-3.01,-1.72),(3.04,-1.18)]:
        k.add_flower_clump((x,.0,z),radius=.32,tone=rng.randint(0,2),seed=rng.randrange(100))
    for j in range(13):
        x=-4.46+j*.734
        z=-.78+.296*cos(x*1.19)
        ball(x,-.053,z,.392,.073,.316,rng.choice(['BFA476','CFB486','DABD88']),11,.026)

@asset('photo')
def photo_stand():
    # Painted timber sign with linen tape and two brass photo corners.
    for side in [-1,1]:
        box(.492*side,.534,-.04,.086,1.068,.091,'79513B',.01)
        rod(.494*side,1.115,-.037,.079,.063,'F69839')
        rod(.494*side,1.165,-.037,.067,.123,'E14634',0.,8)
        box(.494*side,.013,.0,.274,.07,.686,'865535',.016)
    box(0,.752,0,1.466,.721,.094,'A65C30',.045)
    box(0,.752,.059,1.397,.661,.051,'E3AF5F',.016)
    box(0,.749,.091,1.314,.578,.042,'165752',.019)
    for s in [-1,1]:
        for j in [-1,1]:
            rod(s*.626,.747+j*.255,.118,.022,.024,'FFF0AE',steps=7,rot=(pi/2,0,0))
    ball(-.029,.458,.15,.221,.029,.055,'FDF5D6',9)
    box(.387,.451,.172,.207,.058,.09,'E28D5A',.005)
    rod(0,1.124,.034,.066,.147,'E1A244',steps=9)



def orchard_floor(w,d,n=7):
    for i in range(n):
        box(-w/2+(i+.5)*w/n,.044,0,w/n-.007,.082,d,["C6854D","DA9958","D19151"][i%3],.009)
    for s in [-1,1]:
        box(0,.068,(d/2-.044)*s,w+.012,.107,.086,'8B5331',.009)

@asset('workshop')
def guest_board():
    orchard_floor(1.43,.82)
    for x in [-.546,.546]:
        box(x,.861,-.111,.099,1.617,.105,WOOD)
        box(x,.204,-.11,.174,.228,.205,STEEL)
        box(x,1.421,-.051,.133,.071,.551,DARK)
        rod(x,1.607,-.115,.064,.136,CREAM,.017,8)
    box(0,.987,-.096,1.266,.934,.128,'8E503A')
    box(0,.985,-.025,1.141,.79,.048,GREEN)
    box(0,.566,.047,1.24,.081,.17,LIGHT)
    notes=[(-.351,1.126,.282,.306,CREAM,.122),(-.044,1.041,.298,.494,'FEE49A',-.104),
           (.313,.857,.296,.369,WHITE,.12),(-.342,.783,.283,.218,'F99A70',-.074),(.32,1.209,.286,.195,'A3C986',.09)]
    for x,y,w,h,c,a in notes:
        box(x,y,.02,w,h,.026,c,.006,(0,0,a))
        for i in range(2):
            box(x,y+.02-i*.057,.037,w*(.69-i*.14),.014,.011,'B47653',.001,(0,0,a))
        ball(x,y+h*.409,.044,.024,.023,.024,TILE,8)
    for s in [-1,1]:
        box(0,1.588,-.045+s*.196,1.452,.091,.482,'26726F',.014,(s*.411,0,0))
        for i in range(10):
            box(-.671+i*.149,1.635,-.045+s*.196,.014,.021,.484,'5D9892',.003,(s*.411,0,0))
    box(0,1.716,-.047,1.474,.116,.111,'1F4C48')
    star(0,1.394,.428,.124,CREAM)
    k.add_lantern_fixture((.534,1.25,.262),scale=.768,hanging=True)
    flowerpot(-.491,.09,.173,0)
    rod(.31,.621,.041,.031,.195,'FFF6CB',steps=8,rot=(0,0,pi/2))

def tea_mug(x,y,z,color):
    rod(x,y+.065,z,.06,.132,color,.081,13)
    rod(x,y+.131,z,.069,.006,'915629',steps=12)
    hoop(x+.075,y+.074,z,.042,.011,color,plane='xy',seg=12)
    rod(x,y+.012,z,.1,.018,CREAM,steps=14)

@asset('workshop')
def tea_corner():
    orchard_floor(1.92,1.43,10)
    for s in [-1,1]:
        box(s*.777,1.126,-.524,.098,2.07,.096,'805133')
        box(s*.777,1.95,.0,.104,.109,1.338,WOOD)
        box(s*.777,1.721,-.284,.069,.074,.691,WOOD,.011,(-.65,0,0))
        rod(s*.697,.312,.096,.092,.411,LIGHT,.061,9)
        rod(s*.697,.528,.096,.206,.074,GREEN,steps=14)
        rod(s*.697,.558,.096,.193,.05,'80B898',steps=14)
    for j in range(7):
        box(.0,2.055,-.567+j*.182,1.823,.058,.101,LIGHT)
    for i in range(16):
        x=-.804+1.608*i/15
        z=-.155+.31*sin(i*.91)
        ball(x,2.089,z,.177,.101,.281,['6BAC69','57995D','ABC170'][i%3],8,.04)
        if i%3==1:ball(x,2.111,z+.221,.073,.063,.079,'E98D8B',7)
    k.add_lantern_fixture((.755,1.688,.449),scale=.855,hanging=True)
    rod(0,.371,.04,.173,.561,'8B593B',.107,10)
    rod(0,.673,.04,.415,.057,WOOD,steps=20)
    rod(0,.704,.04,.403,.023,'F5D389',steps=20)
    tea_mug(-.22,.721,.012,WHITE)
    tea_mug(.21,.721,.006,'338476')
    rod(.01,.734,.25,.132,.021,'75ACA4',steps=14)
    for i in [-1,0,1]:ball(i*.068,.773,.254,.055,.038,.058,'BE6F3C',9)
    flowerpot(-.68,.091,.482,1)

@asset('workshop')
def rain_barrel():
    orchard_floor(.927,.93,5)
    box(.0,.916,-.352,.113,1.659,.131,'905433')
    for s in [-1,1]:
        box(.0,1.672,-.013+s*.189,.949,.075,.513,GREEN,.014,(-s*.458,0,0))
        for i in range(5):
            box(-.35+i*.173,1.714,-.013+s*.189,.014,.019,.518,'43A19B',.002,(-s*.458,0,0))
    tube([(-.463,1.558,-.057),(.379,1.53,-.057),(.379,1.18,-.057),(.243,1.019,-.057)],.064,'41687C')
    k.add_barrel((-.046,.107,.019),scale=1.12,open_top=True)
    hoop(-.046,.933,.019,.29,.025,'D69752',seg=18)
    rod(-.046,.92,.019,.281,.017,'48BCC5',steps=19)
    for r in [.079,.144,.213]:hoop(-.021,.933,-.016,r,.008,'A5F5D7',seg=16)
    tube([(-.049,.419,.312),(-.049,.419,.426),(-.049,.348,.426)],.045,METAL)
    rod(-.05,.472,.39,.028,.111,GOLD)
    box(-.05,.529,.39,.16,.034,.043,'CC4A30')
    star(-.057,.704,.381,.086,CREAM)

@asset('workshop')
def quay_crane():
    orchard_floor(1.439,1.415,8)
    cargo_hook(-.452,-.118,1.82,.727)
    for dx in [-.45,.361]:
        rod(dx,1.809,-.002,.138,.091,STEEL,.144,14,(pi/2,0,0))
        rod(dx,1.809,.063,.107,.058,LIGHT,steps=14,rot=(pi/2,0,0))
        rod(dx,1.809,.106,.042,.07,GOLD,steps=9,rot=(pi/2,0,0))
    rod(-.452,1.982,-.12,.104,.224,TILE,.021,9)
    tube([(-.451,.642,.017),(-.451,1.936,.017),(.381,1.937,.017),(.424,1.158,.017)],.018,'DED087')
    for i in range(5):rod(-.45,.558,.1+i*.035,.129,.031,CREAM,steps=12,rot=(pi/2,0,0))
    rod(-.45,.558,.3,.183,.042,STEEL,steps=10,rot=(pi/2,0,0))
    box(-.39,.631,.347,.035,.222,.038,GOLD,.007,(0,0,-.71))
    rod(-.319,.716,.394,.044,.113,WOOD,steps=8,rot=(pi/2,0,0))
    crate(.258,.102,-.305,.507)
    crate(.144,.102,.294,.417,['E59945','F9BA4B'])
    k.add_lantern_fixture((-.334,1.387,.098),.89,True)


@asset('civic')
def grain_scale():
    orchard_floor(1.421,.958)
    box(-.032,.143,0,1.186,.103,.645,GREEN)
    rod(.0,.723,-.128,.068,1.184,'B47A43',.042,9)
    rod(.0,1.281,-.12,.118,.093,STEEL,steps=12,rot=(pi/2,0,0))
    box(.0,1.223,-.069,1.056,.054,.055,GOLD)
    rod(.0,1.287,-.03,.072,.086,'FDE4AA',steps=12,rot=(pi/2,0,0))
    box(.0,1.132,.035,.013,.342,.027,TILE,.002,(0,0,.132))
    star(.0,1.449,-.126,.102)
    for s in [-1,1]:
        x=s*.435
        rod(x,.513,-.058,.118,.096,'F6C36A',.235,16)
        rod(x,.551,-.058,.235,.021,GOLD,steps=16)
        for j in range(3):
            a=j*tau/3
            tube([(x,1.231,-.061),(x+.203*cos(a),.551,-.058+.203*sin(a))],.01,DARK)
        if s==1:
            for i in range(4):rod(x+.067*cos(i*pi/2),.609,-.047+.079*sin(i*pi/2),.045,.099,METAL,steps=10)
            rod(x,.641,-.067,.061,.143,GOLD,steps=9)
        else:
            for i in range(34):
                a=i*2.39
                r=.17*sqrt(i/34.)
                ball(x+r*cos(a),.605+.104*cos(r*8),-.062+r*sin(a),.045,.037,.029,'FFD67B',6)
    box(.0,.275,.25,.714,.197,.069,WOOD,.013)
    for i in range(13):
        box(-.293+i*.049,.274,.294,.012,.133 if i%4==2 else .067,.011,WHITE,.001)

@asset('civic')
def bread_safe():
    orchard_floor(1.429,.931,8)
    box(.0,.765,-.098,1.231,1.19,.644,GREEN,.017)
    box(.0,1.368,-.082,1.367,.122,.788,WOOD)
    for s in [-1,1]:
        for z in [-.356,.174]:box(s*.53,.177,z,.104,.242,.103,DARK)
        box(s*.566,.763,.227,.078,1.127,.078,LIGHT)
    box(.0,1.247,.257,1.112,.079,.075,LIGHT)
    box(.0,.687,.287,1.146,.056,.155,LIGHT)
    for x in [-.285,.285]:
        box(x,.439,.239,.512,.415,.066,'C98543')
        for i in range(5):box(x,.293+.071*i,.277,.475,.044,.075,'F2BD73',.005,(.182,0,0))
        rod(x,.469,.34,.035,.064,GOLD,steps=8,rot=(pi/2,0,0))
    box(.0,.957,.229,1.031,.466,.069,'613E2D')
    box(.0,.965,.327,1.142,.032,.212,LIGHT)
    for i in range(3):
        x=-.338+i*.34
        ball(x,.844,.321,.148,.118,.119,'E6A443',11)
        for j in range(3):box(x-.062+.06*j,.905,.396,.016,.111,.019,'FFE1A2',.003,(-.529,0,-.323))
        box(x,1.028,.301,.272,.109,.201,['FEC363',CREAM,'FAAB5C'][i],.034)
        box(x,1.069,.315,.046,.112,.209,TILE,.007)
    k.add_flower_clump((.411,1.432,-.178),.147,1,555)
    box(.0,1.449,-.043,.671,.057,.391,CREAM,.014)
    for j in [-1,1]:
        ball(j*.121,1.569,-.06,.106,.133,.144,'C95C32',12)
        k.add_leaf_3d((j*.121,1.69,-.063),j*1.41,.33,.092,.049,.016,.019,GREEN)

@asset('civic')
def firefly_lamp():
    rod(0,.078,0,.345,.151,STONE,.301,10)
    rod(0,.197,0,.263,.128,STEEL,.197,9)
    rod(0,.856,0,.105,1.242,GREEN,.064,9)
    for y in [.283,.337,1.334,1.411]:
        rod(0,y,0,.133,.037,GOLD,steps=9)
    for s in [-1,1]:
        for i in range(3):
            x=s*(.109+i*.046)
            y=.566+i*.231
            tube([(0,y-.123,0),(x,y+.037,.082)],.017,GOLD)
            ball(x,y,.038,.046,.145,.052,['80B97E','77B18B','8ABD5E'][i],9,tilt=(0,0,-s*.867))
    rod(.0,1.525,.0,.081,.156,'1F5356',.222,12)
    rod(.0,1.604,.0,.247,.06,'F9B649',steps=10)
    ball(0,1.844,0,.211,.277,.211,LAMP,16)
    for i in range(6):
        a=i*tau/6
        tube([(r*cos(a),y,r*sin(a)) for r,y in [(.188,1.636),(.246,1.808),(.216,1.995),(.133,2.094)]],.019,METAL)
    rod(.0,2.064,0,.299,.168,'186E6E',.069,10)
    ball(0,2.19,0,.069,.081,.067,GOLD,10)
    star(.0,2.292,0,.137,'FFEABA')

@asset('civic')
def study_desk():
    orchard_floor(1.889,1.408,11)
    for s in [-1,1]:
        for z in [-.514,-.054]:box(.605*s,.477,z,.074,.746,.092,'835430')
        box(.603*s,.307,-.307,.092,.058,.536,LIGHT)
        for x in [-.506,.506]:box(x,.247,.387+.076*s,.061,.32,.061,GREEN)
    box(.0,.467,.377,1.366,.113,.308,GREEN)
    for i in range(5):box(0,.86,-.542+i*.139,1.551,.093,.136,[WOOD,LIGHT][i%2])
    box(.0,1.055,-.598,1.464,.352,.08,'7E4E33')
    for i in range(7):
        x=-.572+i*.071
        h=.259+.081*cos(i*4.217)
        box(x,.91+h*.5,-.449,.063,h,.202,[TILE,GREEN,CREAM,BLUE,'CD7546'][i%5],.004)
        box(x,.965,-.341,.047,.027,.009,'F5C672',.003)
    for s in [-1,1]:
        box(s*.126,.946,-.164,.243,.045,.305,CREAM,.007,(0,0,-s*.119))
        for i in range(4):box(s*.126,.976,-.218+i*.042,.164,.007,.007,'80A69D',.001,(0,0,-s*.119))
    for i in range(5):
        box(-.49,.932+.053*i,-.096,.278,.047,.222,[BLUE,LIGHT,CREAM,TILE,WHITE][i],.003,(0,.11*cos(i),0))
    rod(.404,.995,-.039,.081,.175,'E7AA55',.091,9)
    for j in range(5):
        rod(.405+.044*cos(j*1.27),1.159,-.031+.042*sin(j*1.27),.012,.276,[TILE,METAL,WHITE][j%3],steps=6,rot=(.1,0,.06*j-.15))
    k.add_lantern_fixture((.546,1.068,-.363),1.145)
    flowerpot(-.79,.09,.237,1)



def archive_case(x,z,seed=0):
    rng=Random(1426+seed)
    box(x,1.421,z,1.947,2.836,.52,'6F3928',.012)
    for i in [-1,1]:
        box(x+i*.886,1.462,z+.257,.121,2.847,.102,'C78945')
        box(x+i*.418,.423,z+.284,.779,.696,.094,'8E5336')
        box(x+i*.418,.422,z+.342,.687,.578,.038,'B97A48')
        rod(x+i*.107,.526,z+.381,.035,.066,GOLD,steps=9,rot=(pi/2,0,0))
    for j in range(4):
        y=.825+j*.505
        box(x,y,z+.08,1.827,.068,.697,'B7793D',.011)
        for i in range(10):
            a=x-.701+i*.156
            if i>=6 and j==seed%4:
                rod(a,y+.205,z+.237,.086,.375,'C6DADC',.061,9)
                rod(a,y+.387,z+.237,.049,.047,GOLD,.041,8)
                continue
            b=rng.uniform(.247,.446)
            c=rng.choice(['7B4D35','D18253','DBA66C','2E716A','4A878E','F0D5A1','BA574B'])
            box(a,y+.038+b*.5,z+.19,.137,b,.347,c,.009)
            for h in [.091,.79*b]:box(a,y+h,z+.364,.113,.019,.012,'F4BB60',.003)
    box(x,2.87,z+.051,2.009,.138,.733,'A66635',.017)
    box(x,2.991,z+.046,2.091,.098,.777,'C88B49')

@asset('maritime')
def chart_hall():
    rng=Random(2112)
    box(0,-.222,-.26,15.94,.391,11.74,'402C28',.092)
    for j in range(28):
        z=-5.931+j*.418
        box(.0,-.049,z,15.88,.099,.409,rng.choice(['995A37','B47744','A36943','BA7D53','BB794D']),.007)
        for i in range(3):
            box(-7+(i+.58)*4.626+.824*(j%3-1),.003,z,.026,.008,.401,'603C2C',.001)
    # A brass-rule rug leaves a strip of parquet around the map.
    box(.0,.016,.095,12.86,.033,8.638,'255458',.011)
    for side in [-1,1]:
        for h,c in [(0.,'DA9046'),(.138,'FFDF83'),(.217,'AB6140')]:
            box(0,.042,side*(4.181-h)+.095,12.59,.014,.047,c,.002)
            box(side*(6.263-h),.042,.094,.051,.014,8.383,c,.002)
        for step in range(25):box(-5.842+.487*step,.042,4.415*side+.102,.085,.033,.236,CREAM,.005)
        for x in [-5.717,5.717]:k.add_star_3d((x,.052,.097+side*3.611),.298,.118,.049,4,'FFE2A1',rot_g=(-pi*.5,0,0))
    box(0,2.039,-6.01,15.94,4.082,.173,'A95D39',.021)
    box(0,2.362,-5.887,15.68,3.364,.116,'F8E7B8',.015)
    for j in range(60):box(-7.738+j*.262,.456,-5.798,.256,.929,.079,'286A61',.009)
    box(0,.953,-5.727,15.85,.098,.109,LIGHT)
    box(0,3.914,-5.769,16.21,.258,.383,DARK,.029)
    for x in [-7.831,-4.888,-1.943,1.943,4.888,7.831]:
        box(x,1.951,-5.67,.218,4.062,.221,'804730',.017)
        box(x,3.668,-5.589,.287,.241,.315,LIGHT)
    for side in [-1,1]:
        for j in range(2):archive_case((3.417+j*2.923)*side,-5.478,j+int(side>0))
        k.add_lantern_fixture((4.9*side,2.78,-5.313),1.853)
        box(7.88*side,1.01,-.177,.126,2.04,11.407,GREEN)
        box(7.88*side,2.063,-.177,.194,.093,11.448,'DFA75F')
        for j in range(4):
            z=-4.74+j*2.737
            box(7.773*side,1.11,z,.156,2.315,.146,WOOD)
            k.add_lantern_fixture((7.64*side,1.73,z+.09),1.517)
        for step in range(7):
            a=-4.833+step*.165
            box(7.299*side,.227,a,.662,.459,.129,'8E4E2E')
        k.add_barrel((6.788*side,.03,-4.762),1.18)
        for i in [-1,0,1]:
            k.add_leaf_3d((6.813*side,.807,-4.79),i*1.95,.496,.994,.347,.122,.08,'5A9349')
    for x in [-1.191,0.,1.191]:
        k.add_recessed_window((x,2.248,-5.722),1.035,2.232,"+Z",frame_hex='D6924B',cols=2,rows=3)
    for y in [1.019,3.476]:
        box(.0,y,-5.49,3.846,.158,.391,WOOD)
    for i in range(7):
        x=-1.466+.482*i
        box(x,3.325,-5.271,.311,.442-.063*(i%2),.026,'326773' if i%2 else 'C96042',.004,(0,0,.039*cos(i)))
        star(x,3.341,-5.247,.093,WHITE)
    hoop(.0,2.311,-5.181,.67,.071,DARK,'xy',seg=24)
    for i in range(8):
        angle=i*tau/8
        x,y=cos(angle),sin(angle)
        tube([(0,2.311,-5.181),(.827*x,2.311+.827*y,-5.181)],.04,WOOD)
        ball(x*.874,2.311+.874*y,-5.181,.062,.062,.069,GOLD,9)
    rod(.0,2.311,-5.142,.196,.165,GOLD,steps=16,rot=(pi*.5,0,0))
    rod(.0,2.311,-5.026,.121,.119,BLUE,steps=14,rot=(pi*.5,0,0))


@asset('maritime')
def chart_table():
    for x in [-4.581,4.581]:
        for z in [-2.485,2.485]:
            k.add_lathe([(0,.271),(.143,.271),(.231,.216),(.248,.136),(.441,.111),(.596,.201),(.841,.14)],
                        (x,.02,z),'9B512F',seg=10)
            for y in [.218,.577]:rod(x,y,z,.211,.061,GOLD,steps=11)
    for side in [-1,1]:
        box(4.598*side,.484,.0,.133,.178,5.021,'854934')
        box(.0,.493,2.506*side,9.33,.171,.128,'854934')
    box(.0,.783,.0,10.019,.184,5.988,'79422F',.049)
    box(.0,.936,.0,10.165,.158,6.112,'2D6A5E',.043)
    box(.0,1.048,.0,10.123,.076,6.053,'2B747D',.036)
    for s in [-1,1]:
        box(.0,1.073,2.978*s,10.371,.218,.56,'CD8842')
        box(.0,1.182,2.978*s,10.36,.032,.529,'90512D')
        box(5.071*s,1.073,.0,.37,.221,5.786,'CB8A45')
        box(5.071*s,1.182,.0,.344,.032,5.768,'955630')
        for j in [-1,1]:
            box(.0,1.207,(2.987+.212*j)*s,10.333,.015,.021,'F3C165',.003)
            box((5.067+.119*j)*s,1.207,.0,.023,.015,5.592,'F3C165',.003)
            rod(s*5.023,1.196,j*2.969,.251,.077,GOLD,steps=12)
            rod(s*5.023,1.242,j*2.969,.208,.05,'29615B',steps=12)
            k.add_star_3d((s*5.023,1.274,j*2.969),.18,.08,.067,5,'FFE39D',rot_g=(-pi/2,0,0))
        for i in range(75):
            l=.175 if i%5==2 else .08
            box(-4.604+i*.124,1.204,(2.746+l*.5)*s,.017,.014,l,'FFD989',.003)
    for side in [-1,1]:
        for i in range(5):
            box(side*(.877+.887*i),.61,2.833,.782,.263,.117,'A2613A')
            box(side*(.877+.887*i),.628,2.896,.156,.06,.087,GOLD)


@asset('lighthouse')
def island_light():
    """Brass gallery, dairy-glass lens, three portholes and a keeper's door."""
    # All stones and cabinets fit on a 2 x 2 metre site, including railings.
    for y,r,h,c in [(.086,.945,.167,'697476'),(.19,.867,.061,'91938D'),(.257,.821,.094,'BDAD94')]:
        rod(0,y,0,r,h,c,steps=12)
    for i in range(12):
        a=tau*i/12
        box(.733*sin(a),.292,.733*cos(a),.314,.124,.178,'CCC0A9' if i%2 else 'D5CBB4',.021,rot=(0,a,0))
    k.add_lathe([(.289,.71),(.38,.687),(.458,.638),(.945,.603),(1.043,.591),(1.062,.577)],
               (0,0,0),'FFF0CE',seg=24)
    rod(0,1.327,0,.578,.542,'337779',.513,steps=24)
    rod(0,1.984,0,.516,.792,'FFF0CE',.414,steps=24)
    rod(0,2.535,0,.421,.388,'337779',.394,steps=24)
    for r,y in [(.668,.421),(.595,1.063),(.533,1.59),(.439,2.363),(.419,2.692)]:
        rod(0,y,0,r,.042,GOLD,steps=24)
    # Weatherproof copper arch.
    box(0,.681,.617,.418,.749,.161,'14504D',.042)
    for i in range(5):
        box((i-2)*.063,.655,.704,.061,.641,.033,'A25432' if i%2 else WOOD,.006)
    box(0,.459,.73,.333,.034,.038,'67321F',.004)
    box(0,.896,.73,.333,.034,.038,'67321F',.004)
    ball(.108,.665,.777,.053,.047,.044,GOLD)
    for i in range(4):
        a=tau*i/4
        y=2.02 if i%2==0 else 1.328
        off=.495 if i%2==0 else .575
        for r,m,advance in [(.148,'185052',0),(.127,GOLD,.026),(.095,LAMP,.045)]:
            rod((off+advance)*sin(a),y,(off+advance)*cos(a),r,.053,m,steps=14,rot=(pi*.5,a,0))
    star(0,1.337,.604,.178)
    for y,r,h,c,tip in [(2.764,.432,.248,'704635',.664),(2.91,.768,.103,GREEN,.768),
                         (2.983,.793,.04,GOLD,.793),(3.065,.476,.125,'24484B',.476)]:
        rod(0,y,0,r,h,c,tip,steps=24)
    for i in range(16):
        a=tau*i/16
        x,z=.733*sin(a),.733*cos(a)
        rod(x,3.174,z,.022,.351,METAL,steps=7)
        ball(x,3.356,z,.034,.043,.035,GOLD,6)
        if i%2==0:
            rod(.427*sin(a),3.389,.427*cos(a),.031,.633,'316364',steps=7)
    for y in [3.171,3.322]:
        tube([(.735*sin(tau*i/16),y,.735*cos(tau*i/16)) for i in range(17)],.023,GOLD,6)
    for i in range(8):
        rod(0,3.136+i*.068,0,.309+.035*sin(i*pi/7),.082,LAMP,steps=16)
    for y,r,h,c,top in [(3.706,.489,.112,'284D4A',.513),(3.789,.595,.069,GOLD,.595),(3.994,.644,.372,'C45034',.173),
                        (4.206,.158,.097,'A9412A',.116),(4.319,.05,.193,METAL,.034)]:
        rod(0,y,0,r,h,c,top,steps=16)
    for j in range(8):
        a=tau*j/8
        tube([(.622*sin(a),3.812,.622*cos(a)),(.161*sin(a),4.184,.161*cos(a))],.013,'DC7752',5)
    star(0,4.527,0,.171)
    for side in [-1,1]:
        for j in range(5):
            a=side*(.584+.328*j)
            ball(.812*sin(a),.441,.81*cos(a),.155,.19,.138,'769E56' if j%2 else '588258',8,.14)
            for b in range(3):
                ball(.853*sin(a)+.082*cos(b*2),.579,.864*cos(a)+.059*sin(b*2),.038,.034,.039,CREAM if b%2 else 'FFAD47',6)


# Orchard specimens are modelled at actual scale. A planting fits on a
# 2.5 m square. The fruit shares its silhouette with the altar specimens.
ORCHARD = {
    'cherry': ('B67A47','E93A49','FF6D64','FFBDCA','FFE8E1',['447C41','6DAB49','8BBE4E','B7D959']),
    'peach': ('985234','FF846C','FFD49A','F486A0','FFD0CF',['36784D','5C9E52','76A753','BDD858']),
    'apple': ('814534','C52E39','E94A3E','FFFEFB','FFE1E2',['457B37','8EAF3A','B4C847','CFD258']),
    'mandarin': ('885331','F57713','FFAD29','F6D686','FFF7D1',['1C6042','277954','459D56','7DBB49'])
}


def orchard_leaf(root, angle, pitch, length, color, thin=.398):
    k.add_leaf_3d(root,angle,pitch,length,length*thin,max(.003,length*.035),.23,color,seg_len=3)


def orchard_fruit(kind, stem, scale, direction=.0, unripe=False, full=False):
    x,y,z=stem
    sx,sz=cos(direction),sin(direction)
    wood,red,orange,_,_,foliage=ORCHARD[kind]
    if unripe:
        red,orange='97AD3D','C6D551'
        scale*=.682
    f=.124*scale
    steps=12 if full else 7
    if kind=='cherry':
        for i in [-1,1]:
            dx=i*f*.652*sx
            dz=i*f*.652*sz
            offset=(1.56+i*.12)*f
            tube([stem,(x+dx*.58,y-offset*.42,z+dz*.58),(x+dx,y-offset,z+dz)],f*.057,'6B7332',5)
            ball(x+dx,y-offset-.355*f,z+dz,.625*f,.602*f,.622*f,red if i>0 else orange,steps)
            if full:
                ball(x+dx+.203*f,y-offset-.183*f,z+dz+.535*f,.117*f,.097*f,.07*f,'FFCA96',7)
    else:
        tube([(x-.058*f*sx,y+.07*f,z-.058*f*sz),(x+.067*f*sx,y-.259*f,z+.067*f*sz),
              (x,y-.497*f,z)],f*.073,wood,6)
        mid=y-1.038*f
        if kind=='peach':
            for sign_ in [-1,1]:
                ball(x+sign_*.302*f*sx,mid,z+sign_*.302*f*sz,.677*f,.871*f,.903*f,
                     orange if sign_>0 else red,steps,tilt=(0,-direction,-.218*sign_))
            ball(x,mid-.661*f,z,.467*f,.354*f,.457*f,red,steps)
        elif kind=='mandarin':
            ball(x,mid,z,.949*f,.801*f,.956*f,orange,steps)
            rod(x,mid+.779*f,z,.213*f,.069*f,foliage[1],steps=6)
            if full:
                for n in range(6):
                    a=tau*n/6
                    ball(x+.177*f*cos(a),mid+.739*f,z+.177*f*sin(a),.173*f,.067*f,.115*f,foliage[2],6,tilt=(0,-a,0))
        else:
            k.add_lathe([(-.84*f,.188*f),(-.793*f,.569*f),(-.371*f,.809*f),(.105*f,.986*f),(.593*f,.891*f),(.859*f,.559*f),(.688*f,.15*f)],
                        (x,mid,z),orange if direction>3.5 else red,seg=steps,jitter=.036)
    orchard_leaf((x,y-.051*f,z),direction+.75,.13,1.12*f,foliage[2],.538)
    if full:orchard_leaf((x,y,z),direction+3.5,.323,1.71*f,foliage[1],.53)


def orchard_bloom(kind, center, scale, angle):
    x,y,z=center
    _,_,_,dark,light,_=ORCHARD[kind]
    for i in range(5):
        a=tau*i/5
        w=.043*scale
        ball(x+cos(a)*w*cos(angle), y+sin(a)*w, z+cos(a)*w*sin(angle),
             .948*w,.907*w,.526*w,light if i%3 else dark,6,tilt=(0,-angle,0))
    ball(x+.018*sin(angle),y,z-.018*cos(angle),.03*scale,.029*scale,.028*scale,'FCB348',6)


def orchard_tray(kind):
    if kind=='cherry':
        for i in range(3):
            a=tau*i/3
            orchard_fruit(kind,(.086*sin(a),.529+i*.036,.103*cos(a)),1.421,a-.45,full=True)
    else:
        orchard_fruit(kind,(0,.553,0),2.279,.04,full=True)


def orchard_soil(offset,seed,shade):
    rng=Random(104+seed)
    k.add_lathe([(.009,.744),(.053,.681),(.092,.574),(.123,.231)],(0,0,0),'98633E',seg=16,jitter=.082)
    for i in range(15):
        a=tau*i/15
        d=rng.uniform(.522,.694)
        ball(cos(a)*d,.071,sin(a)*d,.065,.049,.047,rng.choice(['E6A664','A1683D','CA804D']),6,.25)
        if i%3:continue
        d+=.161
        for j in range(4):
            orchard_leaf((cos(a)*d,.018,sin(a)*d),a+.5*j,.237+j*.089,.217,rng.choice(['719C3C','4C7E45','8EAB47']))
    # A tied identification tag at knee height.
    box(-.522,.233,.633,.046,.457,.052,'7A4830',.005)
    box(-.522,.393,.646,.335,.192,.044,'D59A56',.012)
    box(-.522,.389,.671,.288,.139,.018,CREAM,.004)
    ball(-.522,.394,.688,.048,.055,.019,shade,7)
    orchard_leaf((-.522,.433,.702),.281,.217,.081,'5C8B4C',.54)
    for i in [-1,1]:
        ball(-.522+i*.126,.399,.686,.009,.011,.013,GOLD,6)


@asset('orchard_detail')
def orchard_drip():
    hoop(0,.126,0,.522,.024,'266A72',seg=16)
    for i in range(6):
        a=tau*i/6
        rod(.518*cos(a),.149,.518*sin(a),.044,.077,'51B4AC',steps=7)
    tube([(.521,.126,0),(.771,.096,.004),(.88,.094,.247),(.88,.281,.247)],.041,'36586B',8)
    rod(.88,.295,.247,.087,.172,GOLD)
    rod(.88,.392,.247,.072,.061,'2E5463')
    hoop(.88,.439,.247,.128,.019,'32B9BD',seg=9)
    for j in range(2):box(.88,.44,.247,.241,.031,.024,'32777D',.003,rot=(0,j*pi/2,0))
    rod(.88,.446,.247,.037,.038,GOLD,steps=6)


@asset('orchard_detail')
def orchard_water():
    k.add_lathe([(.056,.631),(.08,.568),(.108,.44),(.134,.277)],(0,0,0),'62402F',seg=19,jitter=.041)
    for a in [0,2,3.6,5.66]:
        ball(.416*sin(a),.115,.416*cos(a),.121,.016,.071,'60867D',7,tilt=(0,a,0))


def fruit_tree(kind, phase):
    seed=list(ORCHARD).index(kind)
    rng=Random(2901+seed*9321)
    wood,red,orange,pink,blush,foliage=ORCHARD[kind]
    orchard_soil(0,seed,orange if seed==3 else red)
    juvenile=phase in ('scion','young')
    dormant=phase=='winter'
    bloom=phase=='flower'
    short=phase=='scion'
    tall=[1.04,.935,1.022,.839][seed]
    scale=(.39 if short else .645) if juvenile else 1.
    # Every visible fork tapers to its own bud. All species have a distinct
    # permanent crown profile and keep the scaffold through defoliation.
    tilt=[-.172,.106,-.117,.062][seed]
    main=[(0,.068,0),(-.052,.281,.026),(.024,.793,.046),(tilt*.715,1.236,-.086),
          (tilt,1.732,.019),(-tilt*.28,2.181,-.08)]
    def world(pt):
        return pt[0]*scale,.082+pt[1]*scale*tall,pt[2]*scale
    tube([world(pt) for pt in main],[n*scale for n in [.214,.173,.124,.108,.071,.018]],wood,9)
    for n in range(5):
        a=tau*n/5
        tube([world(main[1]),world((.248*sin(a),.112,.245*cos(a))),world((.466*sin(a),.046,.467*cos(a)))],
             [.096*scale,.061*scale,.022*scale],wood,6)
    if juvenile:
        for side in [-1,1]:
            rod(side*.247,.422,.016,.038,.849,'AC6A38',steps=7)
            rod(side*.247,.851,.016,.043,.031,CREAM,steps=7)
        tube([(-.241,.668,.02),(-.052,.651,.032),(.023,.647,.09),(.249,.673,.015)],.019,'59775E',5)
    forks=[]
    count=[10,9,10,11][seed]
    for j in range(count):
        a=j*2.39996+seed*.871
        i=2 if j<4 else 3 if j<8 else 4
        x,y,z=main[i]
        depth=[.657,.664,.578,.661][seed]*rng.uniform(.91,1.068)
        if j>=8:depth*=.725
        ytip=[1.427,1.376,1.353,1.429][seed]+j*.106+.092*sin(a)
        p0=(x,y,z)
        p1=(x*.391+.361*cos(a-.221),y+.22,z*.651+.376*sin(a-.221))
        p2=(depth*cos(a),ytip-.284,depth*sin(a))
        p3=((depth+.119)*cos(a+.127),ytip,(depth+.119)*sin(a+.127))
        tube([world(p) for p in [p0,p1,p2,p3]],[v*scale for v in [.085,.061,.039,.012]],wood,7)
        for side in [-1,1]:
            b=a+.483*side
            end=(depth*cos(b),ytip+.047*side,depth*sin(b))
            tube([world(p1),world(end)],[.044*scale,.012*scale],wood,5)
            if dormant:ball(*world(end),.034,.041,.036,'CB7656',6)
        forks.append((a,p3,j))
        if dormant:
            for u in [.18,.473,.782]:
                p=tuple(p1[n]*(1.-u)+p2[n]*u for n in range(3))
                ball(*world((p[0],p[1]+.045,p[2])),.086,.041,.088,'E6F3EF',7,.176)
    if dormant:
        for j in range(7):
            a=tau*j/7
            ball(.385*cos(a),.092,.386*sin(a),.261,.042,.174,'E2F0ED',8,.184)
        return
    forks.append((0.,main[-1],count))
    if short:forks=forks[1::3]+[forks[-1]]
    for a,p,j in forks:
        x,y,z=p
        # Interior foliage masses vary in size, and individual cupped leaves
        # along the rim cast their own shadows at closer camera distances.
        for n in range(3):
            delta=(n-1)*.169
            radius=rng.uniform(.233,.339)*scale
            top=.012 if n==0 else .193 if n==1 else -.056
            point=(x*.839+delta*sin(a),y+top,z*.839-delta*cos(a))
            color=rng.choice(foliage[1:3]) if n==1 else rng.choice(foliage[:2])
            if bloom:color=rng.choice([pink,blush]) if n!=2 else foliage[1]
            k.add_sphere((radius,.828*radius if seed!=2 else radius,radius),world(point),color,seg=8,rings=5,
                         noise=.137,seed=j*3+n,smooth=False,shade_top=1.154,shade_bot=.714)
            b=a+1.17*(n-1)
            for i in range(3):
                off=.247
                p0=(point[0]+off*cos(b),point[1]+.131*(i-1),point[2]+off*sin(b))
                # Keep irregular leaf tips within the allocated site.
                if max(abs(p0[0]),abs(p0[2]))>1.024:continue
                orchard_leaf(world(p0),-b+i*.34,.239*(i-1),rng.uniform(.103,.183)*scale,
                             foliage[1+(i+j)%3],.348 if seed==1 else .579)
        if bloom:
            for sign_ in [-1,1]:
                p0=(x+.185*cos(a+.707*sign_),y+.16*sign_,z+.185*sin(a+.707*sign_))
                orchard_bloom(kind,world(p0),1.106,a-pi*.5)
        if phase in ('green','ripe') and j<count:
            for sign_ in [-1,1]:
                q=(x*.978+.143*cos(a+sign_),y-.016+sign_*.12,z*.978+.143*sin(a+sign_))
                tube([world((x*.739,y+.04,z*.741)),world(q)],.015,wood,5)
                orchard_fruit(kind,world(q),rng.uniform(.869,1.068),a+.476*sign_,phase=='green')


for orchard_kind in ORCHARD:
    asset('orchard_detail','sample_'+orchard_kind)(lambda choice=orchard_kind:orchard_tray(choice))
    for life_step in ['scion','young','leaf','winter','flower','green','ripe']:
        if orchard_kind=='mandarin' and life_step=='winter':continue
        tree_label=orchard_kind+'_tree'+('' if life_step=='ripe' else '_'+life_step)
        asset('orchard',tree_label)(lambda choice=orchard_kind,life=life_step:fruit_tree(choice,life))


JAR_LABELS={
    'cherry_jam':('cherry','A72F44','DD4859','D94149'),
    'peach_jar':('peach','E98144','FFC584','CC5A40'),
    'apple_ring':('apple','C47836','F2CD6D','4E8A4C'),
    'citrus_tea':('mandarin','E88014','FFC939','20776C')
}


def preserve_jar(id, x=0, y=0, z=0, s=1., deluxe=True):
    spec,base,cap,label=JAR_LABELS[id]
    h={'cherry_jam':.471,'peach_jar':.635,'apple_ring':.533,'citrus_tea':.751}[id]
    wide=.172 if spec=='mandarin' else .241
    r=wide*s
    h*=s
    if id=='apple_ring':
        for i in range(5):
            hoop(x,y+s*(.044+i*.062),z,.148*s,.068*s,base if i%2 else cap,seg=11)
        for j in [-1,1]:
            box(x+.209*s*j,y+.201*s,z,.088*s,.406*s,.292*s,'D7A85E',.007)
        box(x,y+.14*s,z,.473*s,.249*s,.522*s,'DDAB66',.019)
        box(x,y+.089*s,z,.491*s,.063*s,.53*s,label,.012)
        box(x,y+.177*s,z+.269*s,.163*s,.146*s,.019*s,WHITE,.006)
        hoop(x,y+.177*s,z+.278*s,.046*s,.019*s,'BC542E','xy',9)
        return
    k.add_lathe([(.006,.842*r),(.071*h,.953*r),(.217*h,r),(.657*h,r),(.782*h,.92*r),(.803*h,.72*r),(.875*h,.692*r)],
                (x,y,z),base,seg=14)
    k.add_lathe([(.781*h,.914*r),(.822*h,.71*r),(.886*h,.695*r),(.894*h,.079*r)],(x,y,z),cap,seg=14)
    for height,radius in [(.099,.97),(.763,.951),(.86,.717)]:
        hoop(x,y+h*height,z,r*radius,.013*s,'F4CF8C',seg=14)
    rod(x,y+.944*h,z,.797*r,.12*h,GOLD,steps=12)
    rod(x,y+.999*h,z,.689*r,.021*s,label,steps=12)
    for i in range(10):
        a=tau*i/10
        ball(x+.733*r*sin(a),y+.888*h,z+.733*r*cos(a),.06*s,.041*s,.062*s,WHITE if i%2 else label,6)
    box(x,y+.432*h,z+.96*r,r*1.42,.305*h,.04*s,CREAM,.008)
    for shift in [-1,1]:
        box(x,y+.432*h+shift*.14*h,z+1.041*r,r*1.295,.013*s,.014*s,label,.003)
    if deluxe:
        orchard_fruit(spec,(x,y+.553*h,z+r*1.14),.452*s,0.)
        ball(x-.631*r,y+.551*h,z+.769*r,.026*s,.127*h,.023*s,'FFE1B5',7)
        ball(x-.646*r,y+.743*h,z+.741*r,.019*s,.024*s,.014*s,'FFECDC',6)
    else:
        ball(x,y+.43*h,z+1.051*r,.219*r,.23*r,.091*r,label,6)


for produce_id in JAR_LABELS:
    asset('fruitware','sample_'+produce_id)(lambda jar=produce_id:preserve_jar(jar))


@asset('fruitware')
def jam_roll():
    k.add_lathe([(0,.344),(.043,.379),(.054,.536),(.116,.561),(.121,.526),(.076,.473),(.069,.007)],(0,0,0),'F4F2D8',seg=24)
    hoop(0,.099,0,.552,.014,'307770',seg=24)
    for j in range(3):
        x=.231*cos(tau*j/3+.59)
        z=.225*sin(tau*j/3+.59)
        rod(x,.159,z,.199,.174,'D88943',steps=15)
        rod(x,.251,z,.183,.026,'FFDF8B',steps=15)
        tube([(x+.0085*i*cos(i*.658),.269,z+.0085*i*sin(i*.658)) for i in range(19)],.021,'B81D3C',6)
    orchard_fruit('cherry',(0,.638,0),1.056,.141,full=True)


@asset('fruitware')
def peach_bowl():
    bowl_at(0,0,0,1,'F7EEE9','E17F52')
    rod(0,.301,0,.406,.074,'FFF1BF',steps=22)
    garnish_at(0,.337,0,['E4A352','FBDE93','FFD0A1','FC9658'])
    for i in range(5):
        a=tau*i/5
        ball(.251*sin(a),.372,.244*cos(a),.173,.066,.091,'FFB170',10,tilt=(.064,a,0))
    for j in [-1,1]:
        orchard_leaf((.032,.411,.013),j*1.44,.192,.197,'5F9855')


@asset('fruitware')
def apple_stew():
    bowl_at(0,0,0,1.04,'B84326','FFF3DE')
    rod(0,.334,0,.413,.068,'AA5F29',steps=24)
    garnish_at(0,.377,0,['DF6935','FBDC89','A46221','F2872C','FFF6C8'])
    for i in range(3):
        a=tau*i/3
        hoop(.173*sin(a),.436+i*.012,.179*cos(a),.119,.033,'FFE08F',seg=11)
    for j in [-1,1]:hoop(j*.472,.236,0,.082,.028,'6A352A','xy',12)


@asset('fruitware')
def citrus_pot():
    bowl_at(0,0,0,1.051,'346D6F','F9D080')
    rod(0,.325,0,.427,.071,'EE9E3A',steps=21)
    garnish_at(0,.359,0,['648A3A','FFCC2F','477749','FBCF80'])
    for angle in [-1.163,1.372]:
        x=.173*sin(angle)
        z=.201*cos(angle)
        rod(x,.417,z,.156,.031,'FFEFDA',steps=14)
        hoop(x,.42,z,.155,.019,'F88D16',seg=15)
        for n in range(7):
            a=tau*n/7
            ball(x+.084*sin(a),.442,z+.084*cos(a),.034,.012,.065,'FFB433',7,tilt=(0,a,0))
    for j in [-1,1]:box(.493*j,.32,0,.151,.066,.165,WOOD,.027)


@asset('bottlery')
def fruit_house():
    # Curved standing-seam roof, open shelving and a copper cooker distinguish
    # the cannery from the gabled mill and the separate brick baking shed.
    cx=-.444
    tint='FFD59B'
    wall_base(cx,-.299,2.913,2.603,2.016,tint,'9E5C32')
    box(0,.042,.02,4.29,.089,3.716,'90794D',.034)
    for i in range(18):
        box(-2.03+.239*i,.076,1.379,.232,.057,.96,'AC7049' if i%2 else 'C68B58',.008)
    for i in [-1,1]:
        for z in [-1.046,.241]:
            k.add_recessed_window((cx+i*1.457,1.11,z),.813,.88,'+X' if i>0 else '-X',
                                   frame_hex=CREAM,shutter_hex='408572' if i<0 else None,seed=13)
        for z in [-1.596,.999]:
            box(cx+i*1.399,1.096,z,.158,1.913,.179,'8F4A36',.018)
    k.add_door_entrance((-.018,.113,1.05),.718,1.377,door_hex='276A59',frame_hex='F5ECC7',add_lamps=False)
    k.add_lantern_fixture((.576,1.324,1.137),scale=.71)
    k.add_recessed_window((-1.112,1.067,1.021),1.036,.881,frame_hex=CREAM,cols=3)
    # Slightly flattened, elliptical barrel vault.
    radius=1.584
    high=1.056
    for i in range(21):
        a=pi*((i+.5)/21-.5)
        x=cx+radius*sin(a)
        y=1.968+high*cos(a)
        pitch=atan2(-high*sin(a),radius*cos(a))
        width=1.052*pi/21*sqrt((radius*cos(a))**2+(high*sin(a))**2)
        box(x,y,-.302,width,.098,2.956,['498D81','589B84','418478','508D79'][i%4],.009,(0,0,pitch))
    for z in [-1.707,1.09]:
        for i in range(12):
            dy=.084*i
            half=sqrt(max(.001,1.-(dy/high)**2))*1.49
            box(cx,1.998+dy,z,half*2,.09,.14,'EBAA67' if i%2 else 'F5BF7C',.004)
    for i in range(7):
        z=-1.798+i*.501
        tube([(cx+radius*1.014*sin(pi*(j/21-.5)),1.989+high*1.018*cos(pi*(j/21-.5)),z) for j in range(22)],
             .061 if i in (0,6) else .029,CREAM if i in (0,6) else '286259',7)
    # Oval fruit badge and the shop's striped canopy.
    for z,r,color in [(1.207,.425,GREEN),(1.263,.383,GOLD),(1.316,.326,CREAM)]:
        rod(cx,2.472,z,r,.061,color,steps=22,rot=(pi/2,0,0))
    orchard_fruit('cherry',(cx,2.722,1.367),1.385,.025,full=True)
    for i in range(12):
        x=-1.948+i*.251
        color='E96142' if i%2 else CREAM
        box(x,1.829,1.373,.248,.071,.944,color,.009,(.28,0,0))
        box(x,1.603,1.823,.25,.146,.062,color,.006)
        ball(x,1.532,1.824,.124,.097,.039,color,9)
    for x in [-1.851,.944]:
        rod(x,.857,1.731,.046,1.519,WOOD,steps=9)
        rod(x,.171,1.731,.08,.177,'563D2E',steps=8)
    box(-1.1,.398,1.411,1.119,.59,.553,'824732')
    box(-1.1,.699,1.429,1.193,.091,.61,WOOD)
    for i in range(8):
        box(-1.577+i*.137,.414,1.702,.126,.477,.059,'447967' if i%2 else '6B9865',.006)
    for i,id in enumerate(JAR_LABELS):
        preserve_jar(id,-1.523+i*.269,.757,1.408,.419,False)
    for i in range(3):
        box(.724,.165+i*.266,1.361,.34,.077,.432,LIGHT,.01)
        preserve_jar('cherry_jam' if i%2 else 'peach_jar',.709,.221+i*.266,1.411,.347,False)
    # Copper vacuum pan with a paddle drive, and the drying screen below it.
    for i in [-1,1]:
        for j in [-1,1]:
            box(1.548+i*.295,.417,-.322+.614*j,.106,.71,.113,'664D34')
    for n in range(4):
        box(1.53,.22+n*.138,-.312,.83,.062,1.279,LIGHT if n%2 else WOOD,.008)
        for i in range(4):
            ball(1.24+i*.19,.273+n*.138,.226,.073,.037,.067,'FFD474',6)
    k.add_lathe([(.559,.265),(.713,.368),(.844,.472),(1.578,.472),(1.797,.396),(1.853,.181)],(1.549,0,-.344),'CB7641',seg=16)
    for y,r in [(.87,.466),(1.442,.47),(1.586,.47),(1.777,.402)]:hoop(1.549,y,-.344,r,.028,GOLD)
    for i in range(11):
        a=tau*i/11
        ball(1.549+.473*sin(a),1.49,-.344+.473*cos(a),.032,.032,.032,GOLD,7)
    tube([(1.551,1.231,.076),(1.551,1.231,.383),(1.324,1.234,.535),(1.324,1.083,.535)],.061,GOLD,9)
    rod(1.324,1.093,.535,.098,.117,'866449')
    box(1.397,.699,.456,.532,.066,.566,'80533A',.015)
    for x in [1.184,1.61]:
        tube([(x,.237,.196),(x,.579,.664),(x,.672,.664)],.039,STEEL,6)
    for i in range(4):box(1.234+i*.063,.733,.534,.013,.007,.301,GOLD,.002)
    rod(1.549,1.871,-.344,.213,.108,STEEL,steps=16)
    tube([(1.576,1.917,-.344),(1.77,2.049,-.658),(1.657,2.231,-1.265),(1.301,2.232,-1.336),
          (1.182,2.097,-1.314),(.976,1.728,-1.303)],.054,GOLD,8)
    stack(.625,-1.103,1.13,2.422,.138,'AB5435')
    stack(.328,-1.302,.87,2.388,.117,'947664')
    for i, color in enumerate([['E5A532','FFA723'],['CF4346','EA4855']]):
        crate(1.523,.101,1.517-i*.477,.46,color)
    flowerpot(-1.856,.102,1.133,3)


@asset('bottlery')
def fruit_pulley():
    # A low profile flywheel and offset pin, pivot at the centre of the axle.
    hoop(0,0,0,.251,.027,GREEN,'xz',18)
    for i in range(3):
        box(0,0,0,.502,.036,.049,'296857',.007,(0,i*pi/3,0))
    rod(0,0,0,.069,.12,GOLD)
    rod(.184,.095,0,.032,.182,WOOD,steps=8)
    ball(.184,.19,0,.042,.03,.042,GOLD,8)


@asset('trade')
def market_hall():
    # Wide open twin gallery with a central public clock and tiled cupola.
    box(0,.122,-.074,5.317,.258,3.146,'817861',.054)
    for i in range(17):
        box(-2.477+i*.309,.232,-.101,.299,.066,2.94,WOOD if i%3 else LIGHT,.007)
    for x in [-2.386,-.783,.783,2.386]:
        for z in [-1.277,1.032]:
            box(x,1.317,z,.163,2.31,.172,'7A402E',.013)
            box(x,.412,z,.258,.394,.275,'B5A78E',.022)
            for y in [2.071,2.233,.652]:
                box(x,y,z,.219,.074,.226,GOLD,.011)
    for z in [-1.263,1.031]:
        box(0,2.367,z,5.158,.171,.205,'8A4637')
        for x in [-1.595,0.,1.595]:
            for j in [-1,1]:
                box(x+j*.558,2.044,z,.097,.664,.11,'C96E40',.017,(0,0,j*.73))
    roof(0,2.43,-.114,4.972,2.802,.739,'347D7C',wall='FFDA9E',seed=483)
    for side in [-1,1]:
        x=side*1.563
        for n in range(6):
            xx=x+(n-2.5)*.239
            tint='DE6142' if n%2 else 'FFEAAD'
            box(xx,2.245,1.206,.241,.074,.747,tint,.008,(.307,0,0))
            box(xx,2.044,1.552,.234,.21,.059,tint,.009)
            ball(xx,1.953,1.559,.118,.107,.033,tint,8)
        box(x,.519,.948,1.316,.603,.618,GREEN,.023)
        box(x,.833,.943,1.431,.078,.714,LIGHT,.018)
        for i in range(7):
            box(x+.176*(i-3),.53,1.271,.163,.45,.053,'4D998C' if i%2 else '468877',.005)
        if side<0:
            for i in [-1,0,1]:
                crate(x+i*.436,.863,.931,.405,['FFAB23','DC3D38'] if i!=0 else ['86B43B','D6C34D'])
        else:
            for i in range(5):preserve_jar(list(JAR_LABELS)[i%4],x+(i-2)*.269,.878,.931,.448,False)
        board_x=side*1.413
        box(board_x,1.27,-1.278,1.831,1.92,.117,'E7C285')
        k.add_recessed_window((board_x,1.464,-1.375),1.181,.847,'-Z',frame_hex=LIGHT,cols=3)
        for y in [.584,1.193,1.806]:
            box(board_x,y,-1.067,1.615,.055,.466,'8C5233')
            for i in range(4):
                rod(board_x+.36*(i-1.5),y+.179,-1.042,.129,.32,['EFBB53','E68D57','C45536','659A68'][i],steps=8)
        k.add_lantern_fixture((side*.732,1.897,1.157),.844)
        flowerpot(side*2.318,.073,1.414,int(side==1))
    for j in range(2):box(0,.083+j*.069,1.473+j*-.113,1.397,.118,.448,'CCAC86')
    box(0,3.058,.225,1.029,1.14,1.284,'FFE7BA',.035)
    for s in [-1,1]:
        for z in [-.391,.826]:
            box(s*.454,3.203,z,.095,.853,.106,'854632')
    roof(0,3.633,.198,1.064,1.43,.552,'BC4930',wall='FFDA88',seed=425)
    for z,r,color in [(.911,.524,GREEN),(.967,.462,GOLD),(.998,.402,CREAM)]:
        rod(0,3.196,z,r,.097,color,steps=20,rot=(pi/2,0,0))
    for i in range(12):
        a=tau*i/12
        box(.337*cos(a),3.196+.337*sin(a),1.063,.067,.029,.024,DARK,.006,(0,0,a))
    rod(0,4.269,.217,.041,.309,GOLD,steps=8)
    star(0,4.544,.224,.211)


# All carts use the same 4 by 2 display tray, so each occupied position maps
# to exactly one physical item. Tops differ in structure as well as colour.
def cart_body(tint,trim,kind):
    for sign_ in [-1,1]:
        for direction in [-1,1]:
            x,z=sign_*1.087,direction*.463
            box(x,.421,z,.102,.793,.103,'764427',.014)
            box(x,.116,z,.163,.187,.171,'452D27',.019)
        box(0,.492,.421*sign_,2.216,.601,.112,'AED3A4',.018)
        for i in range(11):
            box((i-5)*.194,.488,.492*sign_,.181,.529,.053,tint if i%3 else trim,.008)
        box(0,.263,.541*sign_,2.272,.063,.118,'824B2C')
        box(sign_*1.105,.5,.0,.099,.521,1.013,WOOD)
    box(0,.783,0,2.491,.098,1.287,DARK)
    box(0,.841,0,2.418,.044,1.249,LIGHT)
    for j in range(2):
        z=-.239+j*.514
        box(0,.881,z,2.093,.041,.488,'F2CF97',.006)
        for i in range(5):box((i-2)*.501,.921,z,.029,.088,.5,'BE7840',.004)
        for sign_ in [-1,1]:box(0,.913,z+.241*sign_,2.021,.092,.031,'B87837',.004)
    box(0,.51,.558,.911,.362,.084,'8D4829')
    box(0,.51,.615,.85,.305,.048,CREAM)
    for i in [-1,1]:ball(i*.371,.51,.654,.021,.022,.024,GOLD,7)
    if kind in [0,2]:
        for side in [-1,1]:
            x=side*1.183
            hoop(x,.332,.0,.294,.047,'52362E','yz',16)
            hoop(x,.332,.0,.273,.036,'BB7539','yz',16)
            rod(x,.332,0,.077,.117,GOLD,steps=9,rot=(0,0,pi/2))
            for n in range(5):
                box(x,.332,0,.042,.042,.544,WOOD,.006,(pi*n/5,0,0))


def parasol_panel(n, color):
    import bmesh
    fabric=bmesh.new()
    sections=[]
    def point(u,v,d):
        a=tau*(n+v)/12
        r=.041+u*1.29
        y=3.002-.524*(u**1.513)-.077*sin(pi*v)*u
        return (-.456+r*cos(a),y-d,-.662+r*sin(a))
    # Closed cloth sectors with a small sag between adjacent brass ribs.
    for d in [.0,.036]:
        grid=[]
        for i in range(7):
            grid.append([fabric.verts.new(k.g2b(*point(i/6,j/4,d))) for j in range(5)])
        for i in range(6):
            for j in range(4):
                fabric.faces.new((grid[i][j],grid[i+1][j],grid[i+1][j+1],grid[i][j+1]))
        sections.append(grid)
    front,back=sections
    for i in [0,6]:
        for j in range(4):fabric.faces.new((front[i][j],front[i][j+1],back[i][j+1],back[i][j]))
    for j in [0,4]:
        for i in range(6):fabric.faces.new((front[i][j],front[i+1][j],back[i+1][j],back[i][j]))
    k._new_obj('Canvas',fabric,(0,0,0),(0,0,0),color)
    tube([point(i/6,0.,-.007) for i in range(7)],.01,'FFF0BB',5)
    tube([point(1.,i/6,.029) for i in range(7)],.014,CREAM,5)
    ball(*point(1.,.0,.044),.044,.071,.044,'FBE999',7)


def market_cart(kind):
    colors=[('DB6243','9E3A32'),('208781','2A5E58'),('D0932F','A9642F'),('53699A','304F75')]
    tint,trim=colors[kind]
    cart_body(tint,trim,kind)
    if kind in [0,3]:
        for side in [-1,1]:
            x=side*1.164
            box(x,1.669,-.526,.104,3.337,.108,'955932')
            box(x,2.837,-.236,.086,.102,1.97,'75442C')
            k.add_lantern_fixture((x,2.391,.519),scale=.703,hanging=True)
        for i in range(9):
            x=.315*(i-4)
            c=tint if i%2==0 else 'FFF1BD'
            for j in range(6):
                a=(j+.5)*pi/12
                y=2.77+.561*cos(a)
                z=-.583+1.315*sin(a)
                box(x,y,z,.309,.066,.281*sqrt((1.315*cos(a))**2+(.561*sin(a))**2),c,.009,(atan2(.561*sin(a),1.315*cos(a)),0,0))
            box(x,2.752,.723,.309,.238,.074,c,.017)
            ball(x,2.631,.721,.154,.126,.053,c,8)
            box(x,3.296,-.941,.303,.08,.751,c,.012,(-.041,0,0))
        if kind==3:
            for s in [-1,1]:box(s*1.084,2.739,-.821,.072,.662,.088,GOLD,.011)
            box(0,2.693,-.799,2.326,.058,.111,GOLD)
            for j in range(5):
                x=(j-2)*.411
                box(x,2.403,-.789,.384,.518,.042,'8BB9CA',.022)
                star(x,2.374,-.738,.092,WHITE)
        else:
            for side in [-1,1]:flowerpot(side*1.349,.0,.712,int(side==1))
    if kind==1:
        rod(-.917,1.421,-.656,.043,2.833,'784C33')
        for n in range(12):parasol_panel(n,tint if n%2 else 'FFF1BF')
        rod(-.455,3.008,-.657,.116,.171,GOLD,.058,8)
        tube([(-.92,2.38,-.656),(-.454,2.835,-.658)],.035,WOOD)
        k.add_barrel((1.331,.0,.493),.614)
        preserve_jar('peach_jar',1.326,.481,.488,.509,False)
    if kind==2:
        x,z=1.131,-.481
        box(x,1.204,z,.109,2.401,.123,WOOD)
        box(x-.289,2.266,z,.979,.085,.1,DARK)
        star(x,2.493,z,.121)
        for a in [.77,1.129]:tube([(a,2.287,z),(a,2.037,z)],.019,GOLD)
        box(.891,1.881,z,.739,.409,.141,trim)
        box(.891,1.881,z+.075,.651,.343,.044,CREAM)
        for j in range(3):
            tube([(.811+j*.086,1.749,z+.132),(.839+j*.081,1.989,z+.121)],.009,'8C7046')
            for index in range(4):
                ball(.822+j*.078+.021*(-1)**index,1.88+index*.04,z+.137,.029,.043,.019,'DA9935',7)
        for i in range(3):
            x=-1.249+.085*i
            crate(x,.332*i,-.745,.463,['FDC849','CF4942'] if i==2 else None)
        k.add_flower_clump((1.24,.0,.709),.232,2,913)


for counter in range(4):
    asset('carts','counter_'+str(counter))(lambda i=counter:market_cart(i))


@asset("crop_goods")
def parcel_wheat():
    for i in range(11):
        a=2.39997*i
        r=.032+.041*i/10
        dx,dz=cos(a)*r,sin(a)*r
        y=.242+(i%4)*.023
        points=[(dx,.004,dz),(.54*dx,.114,.54*dz),(dx*1.65,.253,dz*1.65),(dx*2,y+.097,dz*2)]
        tube(points,.008,'DE962E' if i%2 else 'F1B947',5)
        for j in range(5):
            ball(dx*2+.013*(-1)**j,y+.027*j,dz*2,.023,.041,.023,'F3BC36' if j%2 else 'FFE46E',6,tilt=(0,a,(-1)**j*.628))
    for y in [.122,.145]:hoop(0,y,0,.048,.013,'AC532E',seg=10)
    for sign_ in [-1,1]:tube([(0,.124,.043),(.073*sign_,.09,.096),(.066*sign_,.053,.104)],.012,TILE,5)


def market_basket():
    k.add_lathe([(.006,.151),(.014,.176),(.127,.222),(.136,.202),(.044,.149)],(0,0,0),'BC7837',seg=14)
    for j in range(4):hoop(0,.026+.034*j,0,.181+.013*j,.016,'E8AD58',seg=14)
    for i in range(8):
        a=tau*i/8
        tube([(.184*sin(a),.021,.184*cos(a)),(.221*sin(a),.136,.221*cos(a))],.009,'985228',5)


@asset("crop_goods")
def parcel_bean():
    market_basket()
    for i in range(6):
        a=tau*i/6
        x,z=.111*cos(a),.111*sin(a)
        pts=[]
        for j in range(7):
            q=(j-3)*.048
            pts.append((x+q*sin(a),.158+.068*sin(j*pi/6)+i*.009,z+q*cos(a)))
        tube(pts,[.016,.046,.048,.051,.047,.038,.009],'639C31' if i%2 else '8DC93C',7)
        tube([(v[0],v[1]+.012,v[2]+.021) for v in pts],.008,'B9DA58',5)
    for i in range(4):
        ball(.074*(i-1.5),.264+.036*sin(i*.981),.116,.039,.041,.038,'BEDF5A',7)


@asset("crop_goods")
def parcel_tomato():
    market_basket()
    for i in range(6):
        a=tau*i/5
        x,z=(.121*cos(a),.118*sin(a)) if i<5 else (0.,0.)
        y=.171 if i<5 else .262
        ball(x,y,z,.105,.097,.102,'E84227' if i%2 else 'E85327',9)
        for j in range(5):orchard_leaf((x,y+.092,z),tau*j/5,.044,.064,'447343',.51)
        rod(x,y+.101,z,.013,.058,'538645',steps=7)


@asset("crop_goods")
def parcel_corn():
    for j in range(3):
        dx=(j-1)*.127
        z=.052 if j!=1 else -.076
        rod(dx,.194,z,.064,.376,'ECB432',.046,9)
        for i in range(7):
            for q in range(8):
                a=tau*q/8
                ball(dx+.054*cos(a),.084+.043*i,z+.054*sin(a),.024,.024,.024,'FED043' if (i+q)%3 else 'F5BD30',6)
        for i in range(3):orchard_leaf((dx,.0,z),i*2.09,1.218,.29,'7DAB45' if i else '62963D',.381)


def market_roots(white=False):
    for j in range(5):
        a=j*2.4
        x,z=.094*cos(a),.095*sin(a)
        tint='FFF3D1' if white else ('F8881C' if j%2 else 'EB6722')
        y=.291+.014*(j%3)
        k.add_lathe([(.001,.006),(.044,.024),(.124,.046),(.264,.063),(y,.041)],(x,0,z),tint,seg=8)
        for i in range(3):orchard_leaf((x,y,z),a+i*1.812,.859,.152+.04*i,'5F9735' if i%2 else '93BC43',.472)
    for y in [.139,.165]:hoop(0,y,0,.142,.016,'EABC67',seg=14)


asset('crop_goods','parcel_carrot')(lambda:market_roots(False))
asset('crop_goods','parcel_radish')(lambda:market_roots(True))


@asset('crop_goods')
def parcel_pumpkin():
    for i in range(10):
        a=tau*i/10
        ball(.126*sin(a),.171,.125*cos(a),.106,.158,.109,'E68C16' if i%3==1 else 'F8A516',9)
    tube([(0,.191,0),(0,.315,0),(.048,.375,-.03)],[.056,.047,.031],'677932')
    orchard_leaf((0,.327,0),1.88,.129,.184,'6E9C42',.733)


@asset('crop_goods')
def parcel_spinach():
    market_basket()
    for i in range(16):
        a=tau*i/16
        orchard_leaf((.059*cos(a),.105,.059*sin(a)),-a,.536+.071*(i%4),.168+(i%3)*.048,
                     ['438442','80B73B','5DAA44','458443'][i%4],.586)


# Palm-sized details for the north field verges. Closed creased blades and
# petals stay dimensional at grazing camera angles, with no alpha overdraw.
def wild_leaf(x, y, z, length, height, width, a, paint, taper=.45):
    import bmesh
    leaf=bmesh.new()
    def v(u,h,w):
        return leaf.verts.new(k.g2b(u*length,h*height,w*width))
    root=v(0,0,0)
    l,r=v(taper,.75,-.5),v(taper,.75,.5)
    top,bottom=v(taper,.89,0),v(taper,.67,0)
    tip=v(1,1,0)
    for first,second in [(root,l),(l,tip),(tip,r),(r,root)]:
        leaf.faces.new((first,second,top))
        leaf.faces.new((second,first,bottom))
    k._new_obj('WildLeaf',leaf,(x,y,z),(0,a,0),paint,smooth=False)


def grass_tussock(x,z,seed,size=1):
    rng=Random(seed)
    for i in range(7):
        wild_leaf(x,-.038,z,size*rng.uniform(.074,.181),size*rng.uniform(.119,.26),size*.048,
                  i*2.4,['7BB944','528F45','B5C541','6AAB3A','4F9854'][i%5],.31)


@asset('downs')
def meadow_sedge():
    grass_tussock(-.054,.06,161)
    grass_tussock(.107,-.086,28,.773)
    grass_tussock(.141,.116,53,.583)


@asset('downs')
def wayside():
    for i,(x,z,s) in enumerate([(-.14,.061,.085),(.045,.087,.071),(-.053,-.085,.048),(.174,-.031,.114)]):
        k.add_cyl(s,s*.76,s*.507,(x,-.013+.051*s,z),['D4B173','BA965F','F2DEAF','DDC58A'][i],seg=6,
                  bevel_caps=0,scale_xz=(1,.69),rot_g=(.033,.946*i,.37*s),smooth=False)


@asset('downs')
def meadow_clover():
    for i in range(4):
        a=i*2.73
        x,z=.126*cos(a),.12*sin(a)
        h=.046+.023*cos(i)
        for j in range(3):
            wild_leaf(x,0,z,.113+.019*sin(i),h+.028,.091,j*tau/3+1.74*i,
                      ['559951','90BF49','83BD45','67A04A'][i],.75)


def wild_floral(col,heart,seed):
    grass_tussock(0,.027,seed,.88)
    grass_tussock(-.136,-.101,seed+14,.731)
    for i in range(3):
        a=i*2.53
        h=.158+.036*i
        x,z=.106*cos(a),.089*sin(a)
        k.add_cyl(.012,.009,h+.024,(x,(h-.024)*.5,z),'629747',seg=4,bevel_caps=0,smooth=False)
        for j in range(5):
            wild_leaf(x,h,z,.064-.007*(i%2),.036,.052,a+j*tau/5,col,.692)
        k.add_cyl(.038,.027,.034,(x,h+.018,z),heart,seg=6,bevel_caps=0,smooth=False)


asset('downs','meadow_daisy')(lambda:wild_floral('FFF8D9','E8A115',52))
asset('downs','meadow_gold')(lambda:wild_floral('FFDB44','D7771B',157))
asset('downs','meadow_lilac')(lambda:wild_floral('AF97FA','FFDC6E',339))


@asset('downs')
def foxtail():
    grass_tussock(.012,.0,228,1.57)
    grass_tussock(-.132,-.091,98,1.19)
    for i in range(5):
        x,z=.10*sin(2.41*i),.101*cos(2.41*i)
        h=.343+.046*i
        tube([(x,-.045,z),(x+.03,h*.74,z),(x+.081,h,z)],.01,'7CAA43',4)
        tube([(x+.081,h,z),(x+.125,h+.052,z-.012),(x+.172,h+.097,z-.009)],
             [.021,.035,.01],'F2C055' if i%2 else 'DEB44B',5)


@asset('downs')
def river_iris():
    for i in range(13):
        wild_leaf(.101*sin(i),-.044,.094*cos(i),.218+.045*sin(i),.419+.15*cos(i*.756),
                  .077,i*2.4,['419259','7CBB56','489956'][i%3],.38)
    for i in range(3):
        x,z,h=.137*cos(i*2.4),.14*sin(i*2.4),.479+.073*i
        tube([(x,0,z),(x,h,z)],.014,'478B44',5)
        for j in range(3):
            a=i+tau*j/3
            wild_leaf(x,h,z,.115,.053,.076,a,'686FC9' if j%2 else '9089EF',.72)
            wild_leaf(x,h,z,.066,.151,.066,a+.45,'BCB3FF',.59)
        rod(x,h+.047,z,.027,.086,'F3BE27',steps=6)


# North campus. Each district has its own silhouette and moving part. Separate
# GLBs export with their local origins on the axles. Coordinates in metres.
def ring_xy(x,y,z,r,width,depth,paint,steps=20):
    for i in range(steps):
        a=tau*i/steps
        box(x+r*cos(a),y+r*sin(a),z,width,r*.999*2*sin(pi/steps)+.018,depth,
            paint,.007,(0,0,a))


def deckboards(x,y,z,w,d,count=10,tones=('C9864A','BD7644','C98B58')):
    box(x,y-.075,z,w-.04,.11,d-.04,'863F29')
    for i in range(count):
        box(x-w/2+w*(i+.5)/count,y,z,w/count-.005,.071,d,tones[i%len(tones)],.008)


def quoins(x,z,width,depth,rise,brick='B56842'):
    for i in range(rise):
        for dx in [-1,1]:
            for dz in [-1,1]:
                box(x+dx*(width*.5-.032),.15+.238*i,z+dz*(depth*.5-.035),
                    .251 if i%2 else .168,.223,.168 if i%2 else .251,brick,.018)


def porthole(x,y,z,r,shade=GLASS,frame=WHITE):
    rod(x,y,z,r*1.15,.093,frame,steps=18,rot=(pi/2,0,0))
    rod(x,y,z+.059,r,.051,shade,steps=18,rot=(pi/2,0,0))
    hoop(x,y,z+.084,r,.017,frame,'xy')
    for a in [0,pi/2]:box(x,y,z+.088,.036,r*1.966,.021,frame,.003,(0,0,a))


def garden_board(x,y,z,base,ink,w=.826,h=.4):
    box(x,y,z,w,h,.099,base,.039)
    for j in [-1,1]:
        box(x,y+j*h*.374,z+.051,w*.891,.022,.019,ink,.004)
        rod(x+w*.412*j,y,z+.06,.024,.023,GOLD,steps=7,rot=(pi/2,0,0))


def spindle(x,y,z,h,pivot='845134'):
    rod(x,y+h/2,z,.082,h,pivot,.069,8)
    for dy in [.074,h-.098]:
        rod(x,y+dy,z,.101,.072,LIGHT,steps=8)


@asset('rivers')
def river_wheel():
    # Eponymous flume: cut stone races, a head gate and the return trough.
    for z in [-.46,.03]:
        box(-1.397,.094,z,2.455,.245,.61,'9AA295',.029)
        box(-1.397,.244,z,2.392,.074,.609,'419693',.008)
    for x in [-2.556,-.263]:
        for n in range(5):
            box(x,.184,-1.494+.706*n,.222,.386,.688,['A7977F','BCB09C','D6C0A2'][n%3],.028)
    box(-1.397,.072,.0,2.165,.201,3.601,'767E75',.018)
    box(-1.397,.197,.0,2.161,.084,3.597,'2BB0AC',.008)
    for n in range(16):
        x=-2.18+(n%6)*.291
        z=-1.697+(n*.624)%3.371
        box(x,.256,z,.092+.091*(n%3),.018,.038,'9ADECE',.004,(0,-.12+.16*sin(n),0))
    for x in [-2.31,-.445]:
        for z in [-1.48,.314]:
            box(x,.891,z,.147,1.76,.167,DARK)
            box(x,1.424,z,.191,.078,.221,GOLD)
        box(x,1.768,-.502,.176,.12,2.14,WOOD)
    for z in [-1.552,-.48,.294]:
        box(-1.377,1.617,z,2.109,.164,.159,WOOD)
    for z in [-1.45,.24]:
        top=2.472-z*.168
        box(-2.307,(top+1.55)*.5,z,.165,top-1.55,.151,DARK)
        box(-2.307,2.472-z*.168,z,.627,.103,.158,WOOD)
    for x in [-2.524,-2.092]:
        box(x,2.626,-.392,.079,.216,2.542,DARK,.009,(.168,0,0))
    box(-2.307,2.601,-.392,.413,.099,2.539,'55C2BE',.01,(.168,0,0))
    tube([(-1.739,.151,-1.223),(-1.739,2.761,-1.223),(-1.778,2.977,-1.223),
          (-1.884,3.079,-1.223),(-2.164,3.079,-1.223),(-2.29,2.983,-1.223),(-2.29,2.851,-1.223)],.099,'AE623D',10)
    for y in [.366,1.29,2.028,2.77]:rod(-1.739,y,-1.223,.132,.059,GOLD)
    rod(-2.29,2.874,-1.223,.121,.065,GOLD)
    for i in range(4):
        tube([(-2.456+i*.094,2.44,.781),(-2.438+i*.095,2.417,.898),
              (-2.387+i*.104,2.333,.987),(-2.341+i*.081,1.924,1.069)],
             [.052,.054,.047,.042],['9BECE3','36BBBA','B8F3DC','5BD2CF'][i],6)
    for i in range(6):
        z=-1.432+.369*i
        box(-2.298+.115*sin(i*3.18+.89),2.589-.169*z,z,.018,.016,.219,'D2F9E5',.003,(.168,0,0))
    for i in range(11):
        angle=i*2.37
        ball(-1.525+.43*cos(angle),.244+.112*abs(sin(i*4.21)),1.079+.284*sin(angle),
             .047,.067,.049,'C4F5E3',6,.033)
    # Timber and stucco mill, full upper loft with a clipped dormer light.
    wall_base(1.141,-.238,2.654,2.737,2.294,'F3DDAF',DARK,.322)
    roof(1.139,2.329,-.238,2.603,2.79,.942,'37637D','F6D5A9','954C32',98)
    stack(1.944,-1.037,3.344,r=.167,body='B35235',cap='EFD6AA')
    quoins(1.141,-.238,2.654,2.737,3,'B36647')
    k.add_door_entrance((.627,.145,1.157),.745,1.488,door_hex='355C70',frame_hex='9E542D')
    k.add_recessed_window((1.879,1.157,1.174),.675,.748,flowerbox=True,frame_hex='925832',seed=733)
    for i in range(2):
        k.add_recessed_window((2.491,1.366,.427-1.325*i),.808,.942,'+X',frame_hex='824A2A')
        k.add_recessed_window((.483+1.274*i,1.321,-1.621),.667,.91,'-Z',frame_hex=DARK)
    for i in range(5):
        x=-.111+i*.626
        box(x,2.066,1.162,.078,.552,.112,'724630')
    for dy in [1.805,2.286]:box(1.136,dy,1.189,2.78,.117,.138,'985932')
    porthole(1.137,2.655,1.141,.204,frame=DARK)
    box(.622,.091,1.628,1.313,.149,.581,'BDB7A3',.03)
    box(.625,1.787,1.438,1.522,.094,.69,'437B7F',.014,(.281,0,0))
    for x in [.03,1.226]:
        spindle(x,.123,1.647,1.594)
        tube([(x,1.292,1.615),(x,1.675,1.332)],.046,DARK,6)
    k.add_barrel((1.74,.016,1.578),.852,open_top=True)
    k.add_barrel((2.234,.008,1.493),.662)
    # Bearing struts are behind and in front of the wheel, never in its race.
    for z in [.477,1.554]:
        for i in [-1,1]:
            box(-1.365+.291*i,.73,z,.174,1.492,.133,DARK,.014,(0,0,.476*i))
        box(-1.365,1.349,z,.441,.319,.218,WOOD)
        rod(-1.365,1.349,z,.12,.279,METAL,steps=12,rot=(pi/2,0,0))
    rod(-1.365,1.349,1.028,.072,1.51,GOLD,steps=12,rot=(pi/2,0,0))


@asset('rivers')
def wheel_blades():
    for z in [-.281,.281]:
        ring_xy(0,0,z,.983,.123,.105,'85492D',20)
        ring_xy(0,0,z,.799,.068,.077,'CCA26D',20)
        rod(0,0,z,.212,.16,LIGHT,steps=12,rot=(pi/2,0,0))
        rod(0,0,z,.148,.202,METAL,steps=12,rot=(pi/2,0,0))
        for i in range(10):
            a=i*tau/10
            box(.519*cos(a),.519*sin(a),z,.894,.087,.095,WOOD,.009,(0,0,a))
            rod(.986*cos(a),.986*sin(a),z,.035,.139,GOLD,steps=6,rot=(pi/2,0,0))
    for i in range(20):
        a=(i+.5)*tau/20
        box(1.057*cos(a),1.057*sin(a),0,.192,.067,.741,'C0824C' if i%2 else 'DA9C59',.009,(0,0,a+.125))


def thin_book(x,y,z,w,color,s=.2):
    box(x,y,z,w*1.025,.059,s*1.04,color,.006)
    box(x,y+.003,z+.011,w,.034,s,CREAM,.003)
    box(x,y,z-s*.521,w,.063,.038,color,.006)


def study_shelf(x,y,z,width=2.54):
    rng=Random(4322)
    box(x,y+.827,z-.097,width,1.624,.158,'603B2D')
    for i in [-1,0,1]:
        box(x+(width*.5-.053)*i,y+.826,z,.086,1.687,.356,'9A6043')
    for j in range(5):
        box(x,y+.039+j*.397,z,width+.074,.081,.388,'996244')
        if j==4:break
        for sign in [-1,1]:
            for i in range(7):
                bw=(width*.5-.145)/7
                bx=x+sign*(.074+(i+.5)*bw)
                shade=rng.choice(['B24D39','D19845','734B42','B46740','638573','456870','51717E','739D86','D39561'])
                h=rng.uniform(.184,.297)
                base=y+j*.397+.084
                box(bx,base+h*.5,z+.046,bw-.018,h,.217,shade,.008)
                for dy in [.19,.81]:box(bx,base+h*dy,z+.156,bw-.034,.017,.015,'E9D3A7',.002)


def open_novel(x,y,z,s):
    for sign in [-1,1]:
        a=sign*.236
        box(x+sign*s*.226,y,z,s*.475,s*.065,s*.609,'9B4435',.009,(0,0,a))
        box(x+sign*s*.219,y+.056*s,z,s*.443,s*.126,s*.568,CREAM,.011,(0,0,a))
        for i in range(4):
            box(x+sign*s*.219,y+.123*s,z+(i-1.5)*s*.089,s*.298,s*.009,s*.016,'57968B',.001,(0,0,a))


def copper_cap(x,y,z,w,colors,segs=12):
    for i,(lo,hi,rad,tip) in enumerate([(0,.258,1.,.69),(.207,.515,.813,.411),(.472,.786,.533,.196)]):
        k.add_lathe([(lo,rad*w*.97),(lo+.046,rad*w),((lo+hi)*.5,rad*w*.59+tip*w*.41),(hi,tip*w)],
                    (x,y,z),colors[i],seg=segs,smooth=False)
        k.add_lathe([(lo-.043,w*rad*.952),(lo-.021,w*rad*.981),(lo+.006,w*rad*.979)],
                    (x,y,z),colors[-1],seg=segs,smooth=False)
    for i in range(segs):
        a=(i+.5)*tau/segs
        for lo,hi,rad,tip in [(.048,.189,.989,.818),(.253,.454,.798,.522),(.519,.779,.531,.201)]:
            tube([(x+rad*w*cos(a),y+lo,z+rad*w*sin(a)),(x+tip*w*cos(a),y+hi,z+tip*w*sin(a))],
                 .018,'498477' if i%2 else '729384',5)


@asset('birches')
def birch_retreat():
    # Public reading rotunda with open front and a lower lookout deck.
    cx,cz=.617,-.118
    foot='B4AB92'
    rod(cx,.101,cz,1.648,.241,foot,steps=12)
    rod(cx,.241,cz,1.739,.084,'975731',steps=12)
    rod(cx,.304,cz,1.671,.091,'D39860',steps=12)
    deckboards(-1.262,.259,.017,2.116,2.964,9)
    box(.173,.108,1.628,1.565,.193,.552,'B4A18D',.031)
    box(.173,.219,1.512,1.498,.083,.434,LIGHT)
    for i in range(8):
        a=(i+.5)*tau/8
        x,z=cx+1.508*cos(a),cz+1.508*sin(a)
        spindle(x,.281,z,1.981,'F1E5C2')
        rod(x,.451,z,.147,.271,GREEN,.122,8)
        rod(x,2.176,z,.161,.139,GREEN,.184,8)
        if i in [1,2,6,7]:k.add_lantern_fixture((cx+1.329*cos(a),1.946,cz+1.33*sin(a)),1.047,True)
    for side in [-1,1]:
        x=cx+1.295*side
        for z in [-.237,-.001,.235]:
            box(x,.563,z,.098,.417,.167,'DCAD75',.013)
        box(x,.803,.013,.175,.069,.928,'794B34',.012)
    box(cx,1.267,-1.274,2.143,1.952,.234,'D9C08F',.022)
    k.add_recessed_window((cx,1.432,-1.396),1.377,.846,'-Z',frame_hex='955E39',shutter_hex=GREEN)
    study_shelf(cx,.341,-.813,2.374)
    for i in range(2):
        x=cx-1.049+i*2.056
        tube([(x,2.294,-.357),(x,1.685,-.357)],.019,METAL,6)
        k.add_lantern_fixture((x,1.49,-.357),.926,True)
    # Bronze reading stand with a real open volume and two cushions.
    rod(1.114,.405,.563,.322,.071,GREEN)
    rod(1.114,.614,.563,.121,.45,'784B33',.069)
    rod(1.114,.881,.563,.535,.127,'AB6D40',steps=16)
    rod(1.114,.947,.563,.508,.037,'D59761',steps=16)
    open_novel(1.126,1.015,.664,.53)
    tea_mug(.847,.966,.372,'8CCAA7')
    for i in range(2):
        x,z=[(.308,.616),(1.78,.136)][i]
        rod(x,.428,z,.269,.177,DARK,steps=10)
        ball(x,.574,z,.333,.117,.323,'D57751' if i else '65A688',8)
        ball(x,.695,z,.051,.017,.052,LIGHT,6)
    for i,col in enumerate([TILE,BLUE,MOSS]):thin_book(.284,.373+.063*i,-.09,.314,col,.23)
    rod(cx,2.281,cz,1.713,.134,'905137',steps=12)
    copper_cap(cx,2.356,cz,1.861,['256761','37816E','397A67','E1AE55'])
    rod(cx,3.173,cz,.394,.11,'8C4D35',steps=10)
    rod(cx,3.386,cz,.306,.381,GLASS,steps=10)
    for i in range(5):
        a=tau*i/5
        spindle(cx+.306*cos(a),3.19,cz+.306*sin(a),.437,GREEN)
    k.add_lathe([(0,.47),(.071,.469),(.244,.144),(.359,.038)],(cx,3.583,cz),GREEN,seg=10,smooth=False)
    ball(cx,3.978,cz,.093,.141,.093,GOLD)
    # White bark leans over a hanging seat. All leaves fit within the deed.
    tube([(-2.117,0,-.405),(-2.02,1.062,-.343),(-2.059,1.914,-.428),
        (-1.836,2.768,-.432),(-1.767,3.452,-.343)],[.179,.159,.122,.094,.048],'FBF1D6',9)
    for i in range(8):
        y=.477+.28*i
        x,z=[(-2.08,-.25),(-2.035,-.24),(-2.04,-.235),(-2.046,-.249),
             (-2.062,-.296),(-2.051,-.331),(-2.0,-.341),(-1.918,-.373)][i]
        ball(x,y,z,.118-.007*i,.037,.049,'655B50',6,.12)
    for i in range(6):
        a=2.45*i
        x,y,z=-1.766+.336*cos(a),2.826+.16*i,-.376+.718*sin(a)
        tube([(-2.055,1.571,-.41),(-1.901,2.437,-.439),(x,y,z)],[.064,.074,.033],'EADBC3',5)
        ball(x,y,z,.451 if x>-1.919 else .313,.438,.546,
             ['588E43','7EAB48','83B540','A5BF42','A4C54F','BCD95E'][i],8,.083)
    for x in [-2.266,-.92]:
        spindle(x,.255,.792,1.947)
        tube([(x,1.867,.794),(x+.179,2.197,-.422)],.062,WOOD,6)
    box(-1.589,2.233,.789,1.773,.149,.15,'924E35')
    for x in [-2.001,-1.18]:hoop(x,2.212,.789,.139,.019,GOLD,'yz',10)
    flowerpot(-1.543,.286,-1.083,1)
    flowerpot(1.832,.0,1.37,0)
    for x in [-1.84,-1.423,-1.09]:
        box(x,.163,1.684,.32,.29,.338,foot,.018)


@asset('birches')
def reading_swing():
    for x in [-.412,.412]:
        for sign in [-1,1]:
            tube([(x,0,0),(x,-1.396,sign*.207)],.022,'B99059',6)
            ball(x,-1.286,sign*.187,.047,.069,.047,GOLD,6)
    for i in range(4):
        box(0,-1.381,(i-1.5)*.142,1.006,.071,.135,'B87443' if i%2 else 'D89856',.012)
    box(0,-1.287,.012,.829,.139,.435,'DF7953',.057)
    for i in range(4):
        box((i-1.5)*.214,-1.214,.017,.043,.017,.381,'F9DFB6',.006)


def seed_pans(x,y,z,w,d,rows,cols,seed):
    rng=Random(seed)
    box(x,y-.073,z,w,.118,d,'AA6741',.019)
    box(x,y-.019,z,w-.053,.064,d-.052,'65382A',.011)
    for i in range(rows):
        for j in range(cols):
            at_x=x-w*.5+(j+.5)*w/cols
            at_z=z-d*.5+(i+.5)*d/rows
            size=rng.uniform(.091,.172)
            for n in range(5):
                wild_leaf(at_x,y,at_z,size*.747,size*(1.167-.179*(n%3)),size*.48,
                          n*2.42+rng.random()*.3,['5D9F4A','A8C857','83B845','469454','ABC941'][n],.539)


@asset('terraces')
def sun_nursery():
    # A glazed sun dome in a terracotta colonnade. Brass ribs are proud of
    # the glazing, including the diagonal panes over the entrance.
    z0=-.437
    rod(0,.131,z0,1.473,.312,'A5643C',steps=16)
    rod(0,.366,z0,1.427,.178,'EEB859',steps=16)
    rod(0,1.092,z0,1.368,1.354,GLASS,steps=16)
    rod(0,1.068,z0,1.401,.066,'EBD29D',steps=16)
    rod(0,1.804,z0,1.482,.157,'C48038',steps=16)
    for i in range(16):
        a=(i+.5)*tau/16
        x=1.377*sin(a)
        z=z0+1.377*cos(a)
        box(x,1.084,z,.081,1.504,.097,'FFE7BB',.012,(0,a,0))
        rod(x,.46,z,.101,.142,WHITE,steps=8)
        rod(x,1.79,z,.119,.132,WHITE,steps=8)
    profile=[(1.876,1.436),(2.251,1.374),(2.577,1.213),(2.855,.914),(3.027,.617),(3.122,.236)]
    k.add_lathe(profile,(0,0,z0),GLASS,seg=16,smooth=False)
    for i,(h,r) in enumerate(profile):
        if i in [0,2,4]:hoop(0,h,z0,r*.992,.039,'FFF1C3' if i else 'CA8736',seg=32)
    for i in range(16):
        a=(i+.5)*tau/16
        tube([(r*sin(a),h,z0+r*cos(a)) for h,r in profile],.042,'FFF1CB' if i%2 else 'E6A052',6)
    rod(0,3.136,z0,.316,.162,'B77832',.214,10)
    rod(0,3.26,z0,.112,.241,GOLD,steps=8)
    k.add_door_entrance((0,.123,1.113),.951,1.596,door_hex='25766C',frame_hex='F0BF6A')
    box(0,.117,1.479,1.399,.166,.658,'C28653',.034)
    box(0,.049,1.781,1.497,.092,.333,'C4AC84',.018)
    box(0,1.949,1.114,1.519,.099,.788,'DB843D',.023,(.293,0,0))
    for i in range(7):
        box((i-3)*.222,1.816,1.479,.226,.167,.092,CREAM if i%2==0 else 'F0B442',.029)
    for side in [-1,1]:
        spindle(.711*side,.13,1.421,1.74,'369578')
        rod(.711*side,.169,1.421,.163,.341,'C45B39',.127,9)
        # Raised hotbeds, seed pots and stakes.
        box(1.956*side,.218,-.182,1.149,.482,2.812,'B3653D',.037)
        box(1.956*side,.523,-.182,1.197,.094,2.87,'F4B245',.012)
        for i in range(2):
            seed_pans(1.956*side,.682,-.876+1.366*i,1.104,1.263,4,4,61+i*218+side)
        for x in [1.434,2.414]:
            box(x*side,1.158,-1.412,.069,1.617,.104,'986338',.014)
            box(x*side,.928,.074,.071,.833,.106,'986338',.014)
            tube([(x*side,1.925,-1.451),(x*side,1.29,.167)],.051,'D89658',6)
        for n in range(5):
            box((1.43+n*.244)*side,1.645,-.71,.253,.05,1.756,
                'FFE6AD' if n%2 else 'FAAA31',.011,(.372,0,0))
        for i in range(3):
            x=1.46+i*.428
            rod(x*side,.209,1.542,.151,.411,'BB5938',.203,9)
            rod(x*side,.402,1.542,.212,.06,'E7804E',steps=9)
            seed_pans(x*side,.439,1.542,.289,.291,1,1,214+side*i)
    for side in [-1,1]:
        box(side*.391,1.051,.968,.546,1.696,.324,'D6813D',.01)
    for i in range(3):
        box(-.255+i*.248,.16,-1.801,.141,.391,.157,'D98D3F')


@asset('terraces')
def sun_flower():
    rod(0,.138,0,.044,.381,'995F31',steps=8)
    for i in range(12):
        a=tau*i/12
        ball(.288*sin(a),.335+.285*cos(a),0,.075,.136,.046,'FEAA1E' if i%2 else 'FFD341',7,.024,(0,0,-a))
    rod(0,.342,-.064,.195,.111,'805137',steps=14,rot=(pi/2,0,0))
    rod(0,.342,.049,.225,.117,'A65E25',steps=14,rot=(pi/2,0,0))
    for i in range(9):
        a=tau*i/9
        ball(.151*cos(a),.342+.151*sin(a),.114,.027,.027,.021,GOLD,6)
    star(0,.342,.112,.117,'FFDC72')


def skylight_roof(x,y,z,width,depth,high):
    # Asymmetric saw tooth with a vertical glazed light monitor.
    import bmesh
    bm=bmesh.new()
    for side in [-1,1]:
        for yy,zz in [(0,0),(high,0),(0,depth)]:
            bm.verts.new(k.g2b(side*width*.5,yy,zz))
    bm.verts.ensure_lookup_table()
    for face in [(0,1,2),(3,4,5),(0,1,4,3),(1,4,5,2),(2,5,3,0)]:
        bm.faces.new(tuple(bm.verts[i] for i in face))
    k._new_obj('RoofLight',bm,(x,y,z),(0,0,0),'486875',smooth=False)
    angle=atan2(high,depth)
    slope=sqrt(high*high+depth*depth)
    for i in range(20):
        dx=x+width*((i+.5)/20-.5)
        box(dx,y+high*.5+.044,z+depth*.5,width/20-.003,.108,slope+.078,
            '436579' if i%3 else '436074',.009,(angle,0,0))
        box(dx-width/40,y+high*.5+.115,z+depth*.5,width*.004,.046,slope+.072,'7093A2',.006,(angle,0,0))
    for kx in [-1,1]:
        box(x+kx*width*.5,y+high*.5+.049,z+depth*.5,.062,.132,slope+.147,'E0C38A',.008,(angle,0,0))
    box(x,y+high+.069,z,width+.141,.137,.188,'F4BC65')
    box(x,y+high*.5,z-.03,width-.112,high-.088,.093,GLASS)
    for i in range(10):
        box(x+width*(i/9-.5),y+high*.5,z-.097,.066,high,.056,'EAB76B')


@asset('plain')
def engine_yard():
    navy='345269'
    red='A63D2D'
    steel='618391'
    stone='A19785'
    warning='EEA530'
    box(0,.054,0,5.671,.17,4.204,stone,.064)
    # Fitted maintenance lane and an inspection trench.
    box(.461,.145,.143,2.834,.078,3.875,'737989',.024)
    box(.46,.184,.051,1.187,.044,2.913,'293C50')
    for j in range(14):
        box(.46,.221,-1.254+j*.204,1.173,.041,.134,'526470',.009)
    for x in [-.442,1.357]:
        box(x,.21,.12,.283,.077,3.346,'D99E51')
        for j in range(16):
            box(x,.258,-1.393+j*.201,.287,.023,.066,'474D51',.004,(0,-.33,0))
    box(0,1.345,-1.835,5.467,2.437,.179,navy)
    for i in range(6):
        k.add_recessed_window((-2.123+i*.836,1.729,-1.943),.669,1.075,'-Z',frame_hex='D69957',cols=1)
    for s in [-1,1]:
        box(s*2.688,1.36,-.177,.204,2.573,3.455,red)
        for j in range(10):
            box(s*2.805,1.34,-1.712+.343*j,.093,2.329,.081,'CA5943')
        for kx in [-.916,.677]:
            k.add_recessed_window((s*2.864,1.741,kx),1.158,.847,'+X' if s>0 else '-X',frame_hex='F0BC69',cols=3)
    for z in [-1.829,-.117,1.57]:
        box(0,2.459,z,5.652,.251,.192,'842F27')
        for x in [-2.657,-1.19,2.087,2.673]:
            box(x,1.371,z,.149,2.543,.188,'CE603C')
            box(x,.448,z,.273,.694,.303,navy)
            box(x,.814,z,.242,.097,.222,'F5B34C')
    skylight_roof(0,2.566,-1.938,5.711,1.861,.758)
    skylight_roof(0,2.566,.009,5.711,1.886,.822)
    # Exterior air plant. A driven rotor sits inside its brass safety ring.
    box(-1.943,1.274,.06,1.341,2.355,3.003,navy)
    rod(-1.936,1.715,1.605,.56,.168,'2E4051',steps=22,rot=(pi/2,0,0))
    hoop(-1.936,1.715,1.738,.552,.054,warning,'xy',24)
    for i in range(4):
        box(-1.923,.401+i*.154,1.628,1.014,.09,.151,steel,.015,(.32,0,0))
    for x in [-2.419,-1.524]:
        box(x,.637,1.576,.039,.677,.041,warning)
    # Service gantry over the open bay, twin suspended chain hoist.
    for x in [-.743,1.633]:
        box(x,2.287,-.137,.146,.196,3.241,'B88040')
        for z in [-1.312,1.303]:
            box(x,2.117,z,.115,.256,.08,METAL)
    box(.44,2.098,.294,2.685,.249,.277,warning,.022)
    box(.148,1.967,.3,.457,.373,.376,red,.022)
    box(.149,1.814,.304,.559,.123,.417,STEEL,.019)
    for x in [-.014,.314]:
        tube([(x,1.813,.312),(x,1.269,.312)],.016,METAL,6)
    tube([(-.024,1.285,.312),(.057,1.153,.315),(.202,1.142,.315),(.314,1.289,.315)],.036,warning)
    # Forge pair against the rear wall, quenching vats and tool drawers.
    for i in range(2):
        x=-.433+i*1.31
        rod(x,.625,-1.191,.393,.871,'7A4D3D',.357,10)
        rod(x,1.191,-1.191,.432,.301,'A66349',.147,10)
        rod(x,1.897,-1.191,.142,1.194,STEEL,.116,8)
        for y in [.306,.928,1.371]:rod(x,y,-1.191,.401 if y<1 else .198,.085,navy,steps=10)
        box(x,.598,-.843,.405,.356,.085,METAL,.026)
        box(x,.611,-.797,.312,.204,.024,LAMP,.017)
        for j in range(3):box(x-.119+.111*j,.614,-.778,.034,.206,.052,STEEL)
    for side in [-1,1]:
        x=1.27+side*.418
        stack(x,-1.144,1.376,y=2.575,r=.164,body='3D5461',cap='D58247')
    box(2.427,.703,1.612,.598,1.051,.279,'D66A3D',.037)
    for i in range(5):
        box(2.427,.336+.19*i,1.778,.529,.151,.095,'AF3828')
        box(2.427,.373+.19*i,1.833,.265,.034,.043,WHITE)
    for dx in [-.14,.14]:rod(2.427+dx,1.331,1.594,.088,.278,STEEL,steps=7)
    # A docking wheel on its stand is parked outside the work lane.
    hoop(-1.109,.468,1.814,.271,.107,'2A333D','xy',19)
    rod(-1.109,.468,1.832,.205,.197,'DC7840',steps=14,rot=(pi/2,0,0))
    rod(-1.109,.468,1.961,.082,.134,STEEL,steps=10,rot=(pi/2,0,0))
    for i in range(11):
        a=i*tau/11
        box(-1.109+.357*cos(a),.468+.357*sin(a),1.814,.08,.084,.253,'35404A',.011,(0,0,a))
    box(.432,2.45,1.695,3.419,.254,.181,'CD8745',.026)
    for i in range(10):box(-.937+.302*i,2.447,1.796,.104,.229,.039,'734532',.004,(0,0,-.486))
    for x in [-1.079,2.016]:
        k.add_lantern_fixture((x,2.201,1.693),.967,True)


@asset('plain')
def turbine():
    for i in range(6):
        a=i*tau/6
        box(.288*cos(a),.288*sin(a),0,.394,.173,.047,'AFC7C4' if i%2 else 'BBCCC4',.031,(0,0,a+.271))
    rod(0,0,.021,.138,.154,STEEL,steps=14,rot=(pi/2,0,0))
    rod(0,0,.123,.084,.108,GOLD,steps=9,rot=(pi/2,0,0))


def reed_patch(x,y,z,scale,seed):
    rng=Random(seed)
    for j in range(12):
        a=2.4*j
        dx=x+scale*.149*cos(a)
        dz=z+scale*.142*sin(a)
        wild_leaf(dx,y,dz,scale*rng.uniform(.113,.281),scale*rng.uniform(.391,.768),
                  .077*scale,a,'4F915E' if j%2 else '88AC41',.363)
        if j%4==1:
            h=scale*rng.uniform(.631,.892)
            rod(dx,y+h*.5,dz,.014,h,'79934A',steps=5)
            rod(dx,y+h,dz,.039,.261*scale,'804128',.032,6)


def pond(x,z,r,base,d,tones):
    ball(x,base-.168,z,r,.153,d,'7E8772',18,.054)
    k.add_lathe([(0,1.),(.104,1.),(.112,.962)],(x,base-.073,z),tones,seg=26,scale_xz=(r,d))
    for j in range(22):
        a=j*tau/22
        size=.214+.039*sin(j*41.1)
        ball(x+r*.958*cos(a),base-.041+.044*sin(3.47*j),z+d*.964*sin(a),
             size,size*.744,size*1.213,['A79983','8DA584','D5BE92','8D9C91','C9B998'][j%5],6,.14,(0,-a,0))
    for j in range(15):
        a=j*2.41
        rad=.119+(.37*j)%.572
        box(x+r*rad*cos(a),base+.044,z+d*rad*sin(a),.094+.082*(j%3),.013,.041,'97DAC2',.003,(0,.36*cos(a),0))


def drooping_willow(x,z):
    tube([(x,.023,z),(x+.312,1.139,z+.101),(x+.053,2.215,z+.053),(x+.077,3.171,z)],
         [.221,.155,.126,.068],'845432',8)
    for i in range(7):
        a=tau*i/7
        dx,dz=x+.506*cos(a), z+.534*sin(a)
        h=2.499+.166*cos(i*112.)
        tube([(x+.221,1.705,z+.081),(dx,h-.266,dz),(dx-.102*cos(a),h,dz)],
             [.081,.047,.027],'785231',6)
        ball(dx,h,dz,.462,.471,.443,['63994A','82B653','78B456','7BAC3C'][i%4],7,.084)
        for j in range(4):
            angle=a-.903+.55*j
            px,pz=dx+.283*cos(angle),dz+.346*sin(angle)
            trail=[(px,h,pz)]
            for step in range(1,6):
                spin=.137*sin(step*.703+j*.162)
                trail.append((px+spin*cos(angle),h-(.196+.063*cos(i+j))*step,pz+spin*sin(angle)))
            tube(trail,[.092,.078,.065,.062,.046,.012],['71AA3E','88B840','669F49','A0C354'][j],5)
    ball(x,2.962,z,.709,.593,.541,'A8C94B',9,.072)


@asset('rushes')
def reed_basin():
    pond(-1.113,.087,1.321,.29,1.401,'32A9A0')
    pond(1.741,.859,.695,.212,.831,'59BEAA')
    deckboards(.526,.306,.551,1.18,2.618,7)
    deckboards(1.268,.377,-.808,2.161,1.661,10)
    for x in [.329,2.172]:
        for z in [-1.469,-.187]:
            spindle(x,.338,z,1.928,'98502B')
            rod(x,.457,z,.144,.252,'77694E',steps=8)
            rod(x,2.19,z,.164,.142,DARK,.178,8)
    for x in [.328,2.172]:
        for z in [-1.327,-.44]:
            k.add_lantern_fixture((x,1.867,z),.922,True)
    for i in range(7):
        box(.398+i*.296,.632,-1.542,.107,.683,.121,'B64F33')
    box(1.278,.982,-1.54,2.11,.081,.133,'6E3D2B')
    box(1.246,2.234,-.808,2.214,.192,1.611,'9C5334')
    for i in range(3):
        x=.749+i*.381
        box(x,.604,-.987,.347,.343,.331,'BCA783',.027)
        k.add_cyl(.165,.214,.203,(x,.875,-.988),['9C4431','CA773A','527665'][i],seg=9)
        rod(x,.977,-.988,.185,.023,'57342D',steps=9)
        for j in range(6):
            a=j*2.41
            ball(x+.122*cos(a),.994,-.98+.122*sin(a),.053,.068,.048,
                 ['AC6746','678591','D3B283'][i],6,.106)
    for n in range(2):
        scale=1. if n==0 else .676
        k.add_lathe([(.0,1.873*scale),(.109,1.826*scale),(.209,1.188*scale),
                     (.433,.697*scale),(.594,.19*scale)],(1.264,2.284+.334*n,-.808),
                    '3B736F' if n==0 else '497D6B',seg=4,scale_xz=(1.025,.784),smooth=False)
        k.add_lathe([(0,1.896*scale),(.087,1.89*scale)],(1.264,2.237+.345*n,-.808),
                    'AD5237',seg=4,scale_xz=(1.025,.784),smooth=False)
        for ax in [-1,1]:
            for az in [-1,1]:
                tube([(1.264+ax*r*scale,2.284+.334*n+h,-.808+az*r*.769*scale) for r,h in
                      [(1.429,.213),(1.301,.119),(.849,.204),(.442,.493),(.136,.601)]],
                     .041,'C88D3F',7)
    rod(1.264,3.292,-.808,.111,.411,DARK,.045,8)
    ball(1.264,3.433,-.808,.123,.151,.122,GOLD)
    # Stepped landing, a bamboo pivot, and a trickle from the spring.
    box(.532,.137,1.794,1.161,.226,.311,'B7A992',.021)
    for x in [.079,1.005]:
        for z in [.413,1.057,1.564]:
            spindle(x,.32,z,.643)
        box(x,.815,1.018,.101,.066,1.354,'9F4832')
    drooping_willow(-1.38,-.707)
    for i,(x,z) in enumerate([(-2.126,.536),(-2.246,-.497),(-1.257,1.429),(.077,-.971),(1.962,1.374)]):
        reed_patch(x,.164,z,.81+.082*(i%3),401+i)
    for x,z in [(-.516,1.011),(-1.543,1.017),(-.843,.158),(1.962,.885)]:
        rod(x,.359 if x<0 else .273,z,.179,.024,'6BA749',steps=10)
        for i in range(5):
            a=i*tau/5
            wild_leaf(x,.374 if x<0 else .279,z,.109,.083,.065,a,'FFD6DC' if i%2 else 'EE959D',.648)
    for z in [.256,.848]:
        box(-1.238,.672,z,.106,.841,.144,'805633')
        rod(-1.238,.949,z,.089,.213,GOLD,steps=8,rot=(pi/2,0,0))
    rod(-1.238,.949,.556,.033,.933,'684626',steps=8,rot=(pi/2,0,0))
    tube([(-1.982,.101,.058),(-1.982,1.45,.058),(-1.812,1.618,.058),(-1.772,1.618,.504)],.074,'A1A951',8)
    for h in [.453,.829,1.218]:rod(-1.982,h,.058,.087,.043,'788A36',steps=8)
    tube([(-1.772,1.617,.491),(-1.772,1.511,.564)],.029,'88DAD4',7)


@asset('rushes')
def tipping_bamboo():
    rod(-.002,0,0,.112,1.414,'AEAF4F',steps=9,rot=(0,0,pi*.5))
    for x in [-.58,-.086,.417,.673]:
        rod(x,0,0,.126,.041,'76853C',steps=9,rot=(0,0,pi*.5))
    rod(-.536,.089,.006,.092,.04,'D2B773',steps=8)
    rod(-.536,.113,.006,.077,.014,'365740',steps=8)
    for x in [-.714,.714]:
        rod(x,0,0,.094,.013,'635020',steps=9,rot=(0,0,pi*.5))


@asset('cape')
def signal_house():
    # Tide station on a crib of dressed blocks. A ship's bridge, red signal
    # mast, pennant halyard and weather cups distinguish it from the lighthouses.
    ocean='255474'
    stripe='D54733'
    box(0,.092,0,4.063,.228,3.415,'777F83',.035)
    for j in range(2):
        for sign in [-1,1]:
            for i in range(7):
                box((i-3)*.531,.18+j*.171,sign*1.588,.519,.161,.217,['B0AAA0','9A9491','CCC2A8'][(i+j)%3],.013)
    deckboards(-.014,.477,-.096,4.072,3.259,17,('8B6147','BC8152','A77557'))
    box(.422,1.224,-.406,2.579,1.476,2.198,'F5DEBD',.019)
    for i in range(10):
        box(.422,.609+i*.146,-.404,2.601,.029,2.236,'E8C9A2',.004)
    box(.422,.606,-.406,2.737,.231,2.358,ocean)
    for x in [-.875,1.721]:
        for z in [-1.509,.692]:box(x,1.38,z,.117,1.77,.139,ocean)
    k.add_door_entrance((.082,.493,.758),.816,1.353,door_hex=stripe,frame_hex=ocean)
    porthole(1.207,1.349,.746,.263,frame=ocean)
    k.add_recessed_window((1.739,1.348,-.38),1.287,.768,'+X',frame_hex=ocean,cols=3)
    k.add_recessed_window((.448,1.304,-1.519),1.368,.773,'-Z',frame_hex=ocean,cols=3)
    for j in range(3):box(.082,.097+j*.16,1.837-.21*j,1.566,.18,.266,'C8B79F',.021)
    for x in [-.789,.949]:
        tube([(x,.561,1.942),(x,.936,1.291)],.04,ocean)
        for i in range(2):box(x,.294+.211*i,1.879-.45*i,.078,.601,.089,ocean)
    # Cantilevered bridge windows and roof gallery.
    box(.421,2.014,-.373,3.026,.201,2.779,ocean,.06)
    box(.421,2.207,-.373,2.834,.369,2.502,stripe,.028)
    box(.421,2.831,-.373,2.787,.927,2.456,GLASS,.041)
    for x in [-.963,-.497,-.03,.436,.895,1.339,1.793]:
        for z in [-1.602,.852]:
            box(x,2.83,z,.064,.996,.071,'FFF0CF')
    for x in [-.972,1.812]:
        for z in [-1.512,-.93,-.361,.247,.791]:
            box(x,2.83,z,.077,.996,.064,'FFF0CF')
    box(.421,3.321,-.373,3.125,.157,2.888,ocean,.057)
    box(.421,3.413,-.373,3.038,.055,2.796,CREAM)
    for z in [-1.571,.831]:
        tube([(-.908,3.828,z),(1.785,3.828,z)],.028,METAL)
        for j in range(6):
            rod(-.91+j*.538,3.601,z,.022,.422,METAL,steps=5)
    for x in [-.907,1.785]:
        tube([(x,3.828,-1.571),(x,3.828,.831)],.028,METAL)
        for j in range(1,4):rod(x,3.601,-1.571+j*.6,.022,.433,METAL,steps=5)
    for sign in [-1,1]:
        for dz in [-1,1]:
            x=.493+sign*.593
            tube([(x,3.431,-.237+dz*.503),(.493+sign*.163,4.71,-.237+dz*.123)],.066,stripe,7)
        tube([(-.113,3.454,-.237+sign*.503),(.761,4.318,-.237+sign*.211)],.042,stripe,6)
        tube([(.999,3.454,-.237+sign*.503),(.177,4.318,-.237+sign*.211)],.042,stripe,6)
    box(.493,4.286,-.237,.863,.077,.716,WHITE)
    box(.493,4.668,-.237,.646,.142,.519,ocean)
    rod(.493,4.872,-.237,.074,.417,METAL,steps=10)
    for x in [-.658,1.509]:
        k.add_lantern_fixture((x,3.67,.518),1.242)
        rod(x,3.547,.518,.179,.229,stripe,steps=9)
    for z in [-1.142,-.518]:
        box(-1.337,1.431,z,.082,2.28,.083,ocean,.009,(0,0,-.137))
    for j in range(9):box(-1.45+.032*j,.624+.223*j,-.831,.084,.069,.699,WHITE)
    rod(-1.767,2.569,.387,.072,4.256,'814927',.044,9)
    ball(-1.767,4.727,.387,.091,.114,.091,GOLD)
    tube([(-1.767,4.552,.387),(-.899,4.541,.103),(.493,4.69,-.237)],.018,METAL,6)
    for i,col in enumerate([stripe,'FDCE37',ocean,WHITE,stripe,'ECB136']):
        x=-1.637+i*.318
        y=4.352+.027*max(0,i-1)
        z=.341-.084*i
        box(x,y,z,.283,.369,.03,col,.007,(0,.279,0))
        if i%2:box(x,y,z+.017,.089,.357,.021,ocean,.003,(0,.279,0))
        else:box(x,y,z+.017,.28,.092,.021,WHITE,.003,(0,.279,0))
    for i in range(2):
        box(-1.474,.744,.527+i*.411,.498,.439,.421,'BC663B')
        box(-1.474,.974,.527+i*.411,.516,.054,.435,LIGHT)
    hoop(1.434,.916,1.32,.329,.079,stripe,'xy',20)
    for i in range(4):
        a=pi/4+i*pi/2
        box(1.434+.332*cos(a),.916+.332*sin(a),1.32,.179,.116,.169,WHITE,.028,(0,0,a))


@asset('cape')
def wind_cups():
    rod(0,0,0,.129,.241,GOLD,steps=10)
    for i in range(3):
        a=tau*i/3
        tube([(0,0,0),(.64*cos(a),0,-.64*sin(a))],.031,METAL,7)
        k.add_lathe([(-.182,.031),(-.146,.108),(-.084,.153),(0,.181),(.04,.184),(.054,.169),(-.037,.138),(-.116,.067)],
                   (.687*cos(a),.0,-.687*sin(a)),['FCDA64','FAF1DE','D94431'][i],
                   seg=12,rot_g=(pi*.5,a,0))
    rod(0,.223,0,.059,.379,'255474',.029,8)
    ball(0,.425,0,.107,.132,.106,LAMP,9)



@asset('cape')
def six_paths():
    rod(0,.094,0,.491,.235,'919181',.438,10)
    rod(0,.257,0,.318,.162,'C2B197',.261,10)
    rod(0,1.199,0,.079,1.831,'824526',steps=9)
    for h in [.529,1.882]:rod(0,h,0,.103,.062,GOLD,steps=10)
    colors=['397BA0','478762','EBAB3F','AE462E','4D998C','295578']
    for i in range(6):
        side=1 if i%2==1 else -1
        tilt=.052*sin(i*1.874)
        x=side*.218
        h=.68+.21*i
        box(x,h,.086,.752,.177,.089,colors[i],.017,(0,0,tilt))
        box(side*.582,h+tilt*side*.362,.086,.133,.133,.083,colors[i],.009,(0,0,.785+tilt))
        for j in range(2):box(side*(.293+j*.07),h+tilt*side*.176,.137,.025,.102,.013,WHITE,.003,(0,0,.348*side))
        rod(0,h,.138,.027,.034,GOLD,steps=6,rot=(pi/2,0,0))
    hoop(0,2.16,0,.269,.037,GOLD,'xy',18)
    star(0,2.16,.0,.231,'FFB339')
    ball(0,2.162,.021,.074,.074,.052,LAMP,8)
    for x,z in [(-.279,.245),(.326,.066),(-.457,-.122)]:
        grass_tussock(x,z,28,.837)


@asset('field_notes')
def water_pail():
    k.add_lathe([(-.25,.143),(-.207,.158),(.03,.179),(.036,.156),(-.183,.139)],
                (0,0,0),'4F8191',seg=12)
    for dy,r in [(-.207,.155),(.03,.173)]:hoop(0,dy,0,r,.013,'F0C478',seg=12)
    rod(0,-.004,0,.152,.037,'59B8BF',steps=12)
    for x in [-.185,.185]:
        box(x,.012,0,.078,.04,.121,'B7824F',.011)


@asset('field_notes')
def plant_tray():
    seed_pans(0,.04,0,.491,.313,2,3,6)
    for z in [-.164,.164]:box(0,.015,z,.519,.113,.033,'D19157',.006)


@asset('field_notes')
def gravel_sieve():
    rod(0,-.043,0,.207,.046,'514231',.223,12)
    hoop(0,.004,0,.223,.029,'BC8342')
    for i in range(11):
        a=i*2.41
        r=.051+.047*(i%3)
        ball(r*cos(a),.003,r*sin(a),.046,.054,.048,['BA653A','667988','A6C8C3'][i%3],6,.097)


# After-school club. Room, furniture corners, pupils and the playable tabletop
# are independent so every arrangement can be framed from either side.
@asset('clubroom')
def hearth_floor():
    rnd=Random(884)
    box(0,-.295,.0,11.852,.41,8.29,'623B2A',.094)
    box(0,-.174,.0,11.94,.094,8.402,'D79548',.024)
    for n in range(24):
        z=-3.952+.342*n
        limits=[-5.823,-3.448,0.,3.448,5.823] if n%2 else [-5.823,-1.932,1.932,5.823]
        for a,b in zip(limits,limits[1:]):
            box((a+b)*.5,-.051,z,b-a-.01,.114,.336,
                rnd.choice(['AA6842','BD8150','B17543','B6744A','AA703E','BE844D']),.006)
    for side in [-1,1]:
        box(side*5.882,-.043,.0,.156,.117,8.208,'96532E',.018)
    box(0,-.043,4.104,11.916,.139,.203,'915638',.018)
    # Inlaid locally dyed woven carpet, with a quiet centre for the game.
    for i,(y,w,d,c) in enumerate([(.027,6.572,5.267,'285559'),(.041,6.446,5.14,'DDAB59'),
            (.051,6.336,5.033,'386B63'),(.061,6.029,4.72,'D6B16E'),(.078,5.936,4.639,'508879')]):
        box(0,y,.271,w,.022,d,c,.009)
    for s in [-1,1]:
        for i in range(24):
            x=(i-11.5)*.255
            z=.27+s*2.446
            box(x,.077,z,.093,.021,.097,'F7E2AB',.004,(0,pi/4,0))
            box(x,.03,.27+s*2.695,.154,.037,.158,'D7AD6B',.008)
        for i in range(16):
            box(s*3.087,.082,.267+(i-7.5)*.28,.092,.021,.094,'B6B27E',.004,(0,pi/4,0))
    for x in [-4.291,4.291]:
        for z in [-2.659,1.663]:
            box(x,.025,z,2.424,.036,1.719,'945530',.021)
            box(x,.048,z,2.319,.031,1.629,'C69453',.017)
            for s in [-1,1]:
                box(x,.069,z+s*.708,2.174,.009,.044,'EAD29E',.003)


def textile_window(camp):
    post='76442B'
    # Wide central opening showing the same time of day as the street.
    box(0,.468,-3.731,5.521,.871,.161,'AB6839')
    box(0,.926,-3.653,5.873,.109,.365,'E2A05C')
    box(0,3.512,-3.739,5.841,.237,.258,post)
    if not camp:
        for i in range(7):
            x=(i-3)*.903
            box(x,2.218,-3.801,.071,2.55,.091,'7B5032')
        box(0,2.629,-3.793,5.476,.076,.099,'805435')
    else:
        for j in range(3):
            rod(0,3.274+.139*j,-3.466,.091,5.608,'DBAB72' if j<2 else 'D09C62',steps=10,rot=(0,0,pi/2))
        for x in [-1.65,1.65]:hoop(x,3.392,-3.466,.261,.029,'985027','yz')
    for s in [-1,1]:
        x=s*2.797
        box(x,1.923,-3.661,.162,3.951,.254,post)
        box(x,.244,-3.642,.299,.519,.348,'945133')
        for i in range(6):
            c=['C9693E','D47947','E3965B'] if camp else ['366E72','3D8584','56A294']
            end=2.558-.129*i
            tube([(s*end,3.295,-3.502),(s*(end+.044),2.991,-3.433),
                  (s*(2.629-.085*i),2.116,-3.353),(s*(2.664-.044*i),1.769,-3.282),
                  (s*(2.593-.071*i),1.105,-3.278),(s*(2.643-.112*i),.792+.066*cos(i),-3.226)],
                 [.124,.127,.095,.071,.091,.124],c[i%3],8)
        tube([(x,1.828,-3.295),(s*2.591,1.781,-3.142),(s*2.317,1.769,-3.117)],.044,'F4BB5A')
        k.add_lantern_fixture((s*2.817,2.536,-3.186),1.37)
        tube([(s*2.81,2.407,-3.192),(s*2.809,2.437,-3.58)],.041,METAL)
        flowerpot(s*1.573,.981,-3.61,1 if s>0 else 0)
        for j in range(4):thin_book(s*.773,1.016+.06*j,-3.577,.426,[BLUE,LIGHT,TILE,CREAM][j])
    # A swag of individual frosted bulbs suspended from two physical brackets.
    points=[]
    for i in range(17):
        u=i/16
        x=(u-.5)*5.683
        y=3.294-.294*sin(pi*u)+.074*cos(4*pi*u)
        points.append((x,y,-3.287))
        rod(x,y-.029,-3.287,.037,.086,'684636',steps=7)
        ball(x,y-.144,-3.287,.061,.093,.061,LAMP if i%3 else 'FFCA65',7)
    tube(points,.014,DARK,5)


def pine_sides(camp):
    pine='78452C'
    cloth='F0DCB3' if camp else 'FBE6BD'
    for s in [-1,1]:
        x=s*4.269
        box(x,1.862,-3.772,2.94,3.723,.174,cloth)
        box(x,.565,-3.624,2.964,1.094,.126,'B3794D')
        for y in [1.061,3.53]:box(x,y,-3.562,3.011,.117,.158,pine)
        for z in [-3.66,-.47,2.831]:
            box(s*5.684,1.413,z,.179,2.826,.178,pine)
            rod(s*5.684,2.852,z,.169,.081,LIGHT,steps=7)
        for i in range(2):
            z=-2.127+i*3.199
            box(s*5.759,.982,z,.176,1.971,3.192,cloth)
            for y in [.197,1.124,1.991]:
                box(s*5.619,y,z,.133,.132,3.273,'A46742')
            for j in range(8):
                box(s*5.625,.567,z+(j-3.5)*.378,.148,1.012,.369,'AD734C' if j%2 else 'BB814C',.007)
        # The rear gable is out of the camera cone at table height.
        if camp:
            for i in range(2):
                z=-2.06+i*3.159
                box(s*5.272,2.729,z,1.69,.093,3.186,'EDC482' if i==1 else 'C08346',.016,
                    (0,0,-s*1.01))
            box(s*5.518,1.794,-3.557,.174,3.793,.154,pine,.012,(0,0,s*.142))
        else:
            for i in range(8):
                box(x+(i-3.5)*.338,2.261,-3.67,.316,2.271,.089,
                    'E4B17D' if i%2 else 'EAB87F',.013)
            box(s*5.694,1.873,-3.74,.203,3.822,.276,pine)
        # High keepsake rail and two flower pots leave the lower corner free.
        box(x,2.537,-3.441,2.647,.098,.343,'82452D')
        for side in [-1,1]:
            box(x+.979*side,2.426,-3.516,.093,.246,.232,'9A5637')
        flowerpot(x+.921*s,2.586,-3.428,1 if s>0 else 0)
        for j in range(5):
            box(x+(j-3)*.143,2.744,-3.426,.128,.316+.077*sin(j),.184,
                [TILE,CREAM,BLUE,'D8AA45','547163'][j],.009)
        garden_board(x-.814*s,2.844,-3.48,'8E5831','E1B95E',.624,.497)
        star(x-.814*s,2.849,-3.417,.135)
    for side in [-1,1]:
        # Glowing floor lamps flank the reader's and musician's nooks.
        x,z=side*5.219,-.684
        rod(x,.089,z,.278,.136,'7D452B',.234)
        rod(x,1.18,z,.048,2.24,'614031',steps=10)
        rod(x,1.81,z,.083,.193,GOLD,.047)
        rod(x,2.056,z,.371,.497,LAMP,.212,14)
        for y,r in [(1.824,.382),(2.288,.237)]:
            rod(x,y,z,r,.048,'A36237',steps=14)
        ball(x,2.367,z,.075,.086,.075,GOLD)


@asset('clubroom')
def club_canvas():
    textile_window(True)
    pine_sides(True)


@asset('clubroom')
def club_oak():
    textile_window(False)
    pine_sides(False)


@asset('clubroom')
def club_table():
    for x in [-1.631,1.631]:
        for z in [-.929,.929]:
            box(x,.377,z,.154,.749,.154,'643627',.016)
            for y in [.142,.694]:box(x,y,z,.191,.072,.191,'DA9956',.009)
        box(x,.268,0,.134,.117,1.899,'924E2D')
    box(0,.609,0,3.451,.197,2.111,'71402B',.046)
    box(0,.788,0,3.946,.196,2.724,'834D32',.067)
    for i in range(12):
        box(0,.883,(i-5.5)*.222,3.873,.062,.217,['CA8752','CF8B4E','BD7944','D29251'][i%4],.007)
    for side in [-1,1]:
        box(side*1.881,.907,0,.049,.022,2.483,'F4BB68',.004)
        box(0,.907,side*1.254,3.802,.022,.052,'F4B65D',.004)
        for z in [-.964,.964]:
            rod(side*1.81,.926,z,.043,.02,GOLD,steps=7)
    box(0,.92,0,3.423,.034,2.324,'3B6B62',.011)
    box(0,.947,0,3.349,.023,2.227,'497A70',.01)


@asset('clubroom')
def club_stool():
    for x in [-.254,.254]:
        for z in [-.231,.231]:
            box(x,.203,z,.087,.421,.089,'724029',.01,(.076 if z<0 else -.076,0,.071 if x>0 else -.071))
    box(0,.405,0,.752,.141,.712,'A9633B',.039)
    box(0,.493,0,.714,.119,.702,'598A75',.051)
    hoop(0,.42,0,.319,.023,'E3A456',seg=14)


@asset('clubroom')
def club_cabinet():
    box(0,.812,0,1.752,1.644,.386,'844832')
    for x in [-.843,.843]:
        box(x,.833,.093,.092,1.718,.567,'DCA060',.011)
    for n in range(4):
        box(0,.163+n*.453,.111,1.742,.067,.541,'B97B41')
        if n>=3:break
        for i in range(4):
            x=(i-1.5)*.379
            y=.214+.453*n
            box(x,y,.124,.294,.052,.301,'D3944D')
            a=.133+.023*cos(n+i)
            for j in range(3):
                rod(x+.063*cos(2.32*j),y+.121,.127+.059*sin(2.32*j),a*.438,.221+.078*sin(i+2*n),
                    ['4BA0AA','C96536','788393','C395B8'][(i+n)%4],a*.277,6,(0,0,.21*(j-1)))
            box(x,y+.07,.303,.178,.073,.026,'F6E8C8')
    box(0,1.683,.043,1.924,.094,.684,'955D37')
    open_novel(.213,1.776,.077,.602)


@asset('tabletop')
def club_book():
    # Rotate round the midline through the spine: the back is an ivory plinth.
    box(0,0,0,.589,.093,.812,'F5DBA4',.019)
    for s in [-1,1]:
        box(0,.063*s,.0,.642,.049,.854,'9A4435' if s>0 else '975338',.027)
        box(.0,-.093,.0,.581,.014,.768,'FFEABC',.011)
        for z in [-.377,.377]:box(s*.242,.099,z,.101,.027,.084,'F9CE77',.009)
    box(-.291,0,0,.106,.173,.844,'C3763F',.034)
    for z in [-.28,.28]:
        box(-.288,.004,z,.127,.199,.044,'EFB353',.012)
    for x in [-.199,.227]:box(x,.099,0,.012,.012,.679,'EACC7B',.004)
    for z in [-.334,.334]:box(.014,.099,z,.424,.012,.012,'EACC7B',.004)
    hoop(.016,.098,0,.171,.012,'F6C176',seg=18)
    k.add_star_3d((.016,.118,.0),.151,.078,.032,5,'EFBB47',rot_g=(-pi*.5,0,0))


def flower_tokens(color):
    blooms=['FFD331','E87373','9084EA']
    stems=['77A939','3A9366','669147']
    body=['D49A2E','CA5B45','5D76BA'][color]
    k.add_lathe([(0,.162),(.019,.162),(.194,.202),(.203,.224),(.249,.224),(.263,.198)],(0,0,0),body,seg=14)
    rod(0,.26,.0,.187,.028,'744129',steps=12)
    hoop(0,.191,0,.211,.012,'F9DC96')
    for j in range(6):
        angle=j*tau/6+.491
        wild_leaf(.033*cos(angle),.263,.037*sin(angle),.203,.143+.054*cos(j*2.4),
                  .122,-angle,stems[color],.637)
    rod(.0,.398,.0,.038,.235,stems[color],steps=7)
    if color==0:
        for j in range(10):
            a=tau*j/10
            ball(.168*cos(a),.527,.168*sin(a),.114,.063,.069,blooms[color] if j%3 else 'FFAE1B',8,.0,(0,-a,0))
        ball(0,.583,0,.142,.079,.142,'B06223',10)
        for j in range(7):
            a=tau*j/7
            ball(.089*cos(a),.635,.089*sin(a),.021,.021,.021,'E5A235',6)
    elif color==1:
        for j in range(5):
            a=tau*j/5
            ball(.118*cos(a),.514,.118*sin(a),.094,.152,.119,blooms[color] if j%2 else 'EB5254',9,0,(0,-a,-.19))
        ball(0,.564,0,.088,.068,.088,'FFF2B4',9)
    else:
        for j in range(3):
            a=tau*j/3
            x,z=.132*cos(a),.132*sin(a)
            tube([(0,.299,0),(x,.484,z)],.022,'57983B',6)
            for i in range(5):
                b=i*tau/5
                ball(x+.064*sin(b),.517+.027*j,z+.064*cos(b),.076,.071,.069,
                     'A193FF' if i%2 else '7873DA',7)
            ball(x,.612+.027*j,z,.051,.041,.049,'FDF0D6',7)


for _plant_index in range(3):
    asset('tabletop','club_bud'+str(_plant_index))(lambda i=_plant_index:flower_tokens(i))


@asset('tabletop')
def club_basket():
    k.add_lathe([(0,.233),(.05,.274),(.263,.302),(.277,.285)],(0,0,0),'AB6A3D',seg=12)
    for i in range(4):hoop(0,.063+i*.064,0,.267+i*.011,.026,'ECAD5E',seg=14)
    tube([(.309*cos(pi*i/12),.242+.463*sin(pi*i/12),0) for i in range(13)],.032,'A75A2A')
    for j in range(7):
        a=j*2.4
        for i in range(5):
            b=i*tau/5
            ball(.16*cos(a)+.053*cos(b),.324+.149*sin(j),.164*sin(a)+.061*sin(b),
                 .067,.064,.068,['FFF1CC','FFDC39','DA5845'][j%3],6)
        wild_leaf(0,.234,0,.326,.303,.118,a,'629B4B',.46)


@asset('tabletop')
def club_canal():
    box(0,.047,0,.629,.102,.629,'985929',.022)
    box(0,.114,0,.621,.053,.621,'88B04F',.017)
    rod(.0,.144,.0,.133,.035,'7B603D',steps=12)
    for sx in [-1,1]:
        for sz in [-1,1]:
            for n in range(3):
                a=n*2.32
                wild_leaf(sx*.213,.127,sz*.219,.064,.067+.031*(n%2),.05,a,'4E873D',.38)


@asset('tabletop')
def club_ditch():
    box(0,.143,-.202,.172,.038,.123,'9A6937',.004)
    box(0,.143,-.167,.17,.04,.321,'A4723C',.007)
    for i in [-1,1]:box(i*.098,.174,-.21,.034,.075,.219,'EDC58F',.009)


@asset('tabletop')
def club_well():
    for i in range(9):
        a=tau*i/9
        box(.171*cos(a),.226,.171*sin(a),.078,.141,.119,'D2AC74' if i%2 else 'FFDD9D',.008,(0,-a,0))
    rod(0,.288,0,.127,.024,'7BE4EB',steps=12)
    k.add_star_3d((0,.319,0),.108,.055,.024,5,'FFF1BB',rot_g=(pi/2,0,0))


def sound_pot(paint,marks):
    k.add_lathe([(0,.294),(.053,.316),(.091,.314),(.228,.273),(.349,.334),(.426,.341)],(0,0,0),paint,seg=14)
    for y,r in [(.073,.319),(.371,.341)]:hoop(0,y,0,r,.023,'DAA443',seg=16)
    for n in range(10):
        a=tau*n/10
        tube([(.318*sin(a),.089,.318*cos(a)),(.327*sin(a+.25),.36,.327*cos(a+.25))],.012,CREAM,5)
    rod(0,.426,.0,.355,.064,'FBD8A0',steps=18)
    rod(0,.482,.0,.309,.046,paint,steps=18)
    for i in range(marks):
        z=.109*sin(tau*i/marks) if marks>1 else 0
        x=.109*cos(tau*i/marks) if marks>1 else 0
        rod(x,.51,z,.05,.012,'FFF1C9',steps=9)
    rod(0,.228,.321,.046,.054,'F9D37D',steps=9,rot=(pi*.5,0,0))


@asset('tabletop')
def club_drum():
    sound_pot('C8553D',2)
    for i in [-1,1]:
        tube([(.083*i,.549,-.038),(.323*i,.893,-.115)],.032,LIGHT)
        ball(.323*i,.912,-.115,.072,.082,.071,'FFE9B4',8)


for _bell_index,_color in enumerate(['D96148','D7A52D','439987','5B78B3']):
    asset('tabletop','club_tone'+str(_bell_index))(lambda n=_bell_index,c=_color:sound_pot(c,n+1))


@asset('clubroom')
def club_console():
    # Playing surface is 0.68 m above the corner mat.
    for x in [-.667,.667]:
        for z in [-.296,.296]:
            box(x,.297,z,.091,.613,.088,'784434')
        box(x,.184,0,.078,.084,.688,WOOD)
    box(0,.179,0,1.418,.075,.705,'A8653A')
    box(0,.517,0,1.427,.174,.698,'98522E')
    for x in [-.362,.362]:
        box(x,.511,.354,.657,.144,.028,LIGHT)
        ball(x,.504,.396,.041,.032,.044,GOLD,6)
    box(0,.628,0,1.614,.104,.857,'B97342',.022)
    for i in range(3):
        thin_book(.337,.247+.061*i,.113,.44,[TILE,GREEN,CREAM][i],.324)
    for i in range(2):
        box(-.531+i*.19,.318,.069,.152,.215,.399,'537281' if i else 'B94F38',.016)


def main():
    request=sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else ["all"]
    for group, models in GROUPS.items():
        for name, fn in models.items():
            if not any(x in request for x in ["all",group,name]):continue
            k.clear_scene()
            fn()
            k.finalize_and_export(name,str(OUT/(name+".glb")))


if __name__=="__main__":
    main()
