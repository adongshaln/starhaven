extends RefCounted

## The survey coordinate frame is Godot XZ, +Z toward the dock. Terrain,
## resource nodes, the chart miniature and NPC routes share these functions.
const REVISION:=1
const CAMP:=Vector2(-4.55,2.33)
const WORK:=Vector2(-4.4,1.19)
const HARVEST:=Vector2(-2.675,2.678)
const DEED:=Vector2(-6.33,2.547)
const MOOR:=Vector2(-4.5,6.697)
const STEPS:=[Vector2(-4.5,4.82),Vector2(-4.5,4.15),Vector2(-4.59,3.31),Vector2(-4.239,2.619)]
const OUTLINE:=Rect2(-15.,-12.,30.,24.)
var name_id:=""
var shape:=0
var tidal:=false
var angle:=0.
var width:=1.
var length:=1.
var phase:=0.
var seed_value:=0
var radius:=1.
var amp:=1.

func init(data:Dictionary):
	name_id=str(data.id)
	shape=int(data.shape)
	tidal=data.get("seasonal",false)
	angle=float(data.orientation)
	width=float(data.width)
	length=float(data.aspect)
	seed_value=int(data.seed)
	phase=posmod(seed_value,1379)*TAU/1379.
	radius=.966+posmod(seed_value,149)*.00073
	amp=.765+posmod(seed_value,112)*.00477
	return self

static func _q(x:float,z:float,dx:float,dz:float,w:float,h:float) -> float:
	var a:=(x-dx)/w
	var b:=(z-dz)/h
	return (1.-sqrt(a*a+b*b))*minf(w,h)

static func _rounded(x:float,z:float,w:float,d:float,r:float) -> float:
	var a:=absf(x)-w+r
	var b:=absf(z)-d+r
	return r-minf(maxf(a,b),0.)-sqrt(maxf(a,0.)*maxf(a,0.)+maxf(b,0.)*maxf(b,0.))

func distance_at(x:float,z:float) -> float:
	var u:=x/width
	var v:=z/length
	var a:=u*cos(angle)+v*sin(angle)
	var b:=v*cos(angle)-u*sin(angle)
	var border:float
	match shape:
		0:
			var outer:=_q(a,b,.43,-.82,8.726*radius,7.766)
			var inner:=_q(a,b,3.864,-.22,6.947,5.453*radius)
			border=minf(outer,-inner)
		1:
			var west:=_q(a,b,-4.85,-.79,4.285*radius,6.618)
			var east:=_q(a,b,4.92,-1.627,4.324,6.212*radius)
			border=maxf(west,east)
		2:
			var circle:=_q(a,b,.043,-.39,9.43,7.597*radius)
			var lake:=_q(a,b,.643,-.631,4.53*radius,3.881)
			var opening:=_q(a,b,6.34,2.04,4.357,1.02)
			border=minf(circle,-maxf(lake,opening))
		3:
			var ridge:=_q(a,b,-4.743,.36,4.606,4.701*radius)
			var middle:=_q(a,b,1.963,-1.658,2.476,5.144)
			var tail:=_q(a,b,7.699,-3.48,2.452,3.64*radius)
			var fin:=_q(a,b,5.316,3.301,1.721,1.559)
			border=maxf(maxf(ridge,middle),maxf(tail,fin))
		4:
			var ledge:=_q(a,b,0,-.322,9.238,7.816*radius)
			var channel:=_q(a,b,1.285,4.355,2.238,8.374)
			ledge=minf(ledge,-channel)
			for i in 3:
				var c:=a+.52*sin(1.24*b+phase)
				ledge=minf(ledge,-_q(c,b,7.649,-3.62+3.203*i,4.564,.762))
			border=ledge
		_:
			border=_q(a,b,.423,-.522,8.583*radius,7.546)
			border=minf(border,-_q(a,b,.63,5.46,2.38,4.66))
			border=minf(border,-_q(a,b,1.787,.334,1.658,1.334))
	var drift:=.27*sin(1.416*a+.47*b+phase)+.289*cos(1.324*b-phase)+.138*sin(a*2.62+b*2.123+phase)
	border+=drift*amp
	if tidal:border-=.691+.212*sin(x*.37+phase)
	# A guaranteed all-weather berth, a landward clearing and a clean channel.
	var base:=_rounded(x-CAMP.x,z-CAMP.y,3.65,3.463,1.454)
	border=maxf(border,base)
	if z>5.148:
		var fairway:=absf(x-MOOR.x-.41)
		var basin:=maxf(fairway-2.946,5.498-z)
		border=minf(border,basin)
	return border

func altitude(x:float,z:float,dist:=1.e6) -> float:
	if dist>1.e5:dist=distance_at(x,z)
	if dist<0.:return -.02-.944*smoothstep(0.,.84,-dist)
	var flat:=smoothstep(.0,2.39,-_rounded(x-CAMP.x,z-CAMP.y,3.21,2.891,1.07))
	if flat<.003:return .0
	var heights:=smoothstep(.462,2.41,dist)
	if heights==0:return 0.
	var noise:=.205+.113*cos(x*1.481-z*.456)+.096*sin(x*.434+z*.856+phase)
	var h:=.05
	match shape:
		0:h=.43+.643*noise+.436*smoothstep(.0,6.,-z)
		1:h=(1.639 if x>0 else .481)+noise
		2:h=.17+noise*.86
		3:h=.423+noise*2.41+.354*smoothstep(1.,8.,x)
		4:h=1.+noise*2.64+.23*cos(1.78*x-z*.57)
		5:
			var d:=Vector2(x,z).distance_to(Vector2(1.29,-.216))
			h=.32+(1.-smoothstep(.15,3.54,absf(d-4.87)))*(1.846+noise*1.588)
	return h*flat*heights*(.187 if tidal else 1.)

func point(at:Vector2) -> Vector3:
	return Vector3(at.x,altitude(at.x,at.y),at.y)

func safe_route() -> bool:
	for n in 17:
		var t:=float(n)/16.
		var z:=lerpf(1.132,5.015,t)
		for x in [-4.123,-4.501,-4.909]:
			if distance_at(x,z)<.093 or absf(altitude(x,z))>.06:return false
	for n in 5:
		if distance_at(MOOR.x-1.58+n*.8,MOOR.y)>.0:return false
	return true

func signature() -> String:
	return "%s/%d/%d/%d/%d"%[name_id,shape,seed_value,roundi(width*10000),roundi(length*10000)]
