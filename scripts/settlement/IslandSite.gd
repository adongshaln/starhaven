extends "res://scripts/settlement/SiteBoard.gd"

## Local half-metre grid at the *same* scale as the valley. Aerial map
## coordinates shrink the settlement, the jetty and the land together.
const Shore=preload("res://scripts/settlement/Shore.gd")
const SCALE:=5.5
const AREA:=Rect2i(-39,-34,78,74)
const LANDING:=Vector2i(0,24)
const STEPS:=Rect2i(-3,23,7,17)
const RUIN:=Rect2i(-2,-16,8,6)
const GROVE:=Rect2i(17,0,8,7)
const AQUIFER:=Rect2i(16,-14,8,8)
const CENTRAL:=Rect2i(-15,-10,30,29)
const QUAY:=Vector2i(-19,29)
const WATERWELL:=Vector2i(17,-13)
var shore:=Shore.new()
var _h:Dictionary={}
var _samples:Dictionary={}
var _walk:=PackedByteArray()
var _line:=0
var open_quay:=false

func _init() -> void:
	super(false)

func survey(isle:Dictionary) -> void:
	shore.init(isle)
	open_quay=isle.outpost
	_walk.clear()
	_h.clear()
	_samples.clear()
	pieces.clear()
	stored.clear()
	# The P04 crew marked out one clear waterfront lot. The same entrance
	# and shipping channel stay reserved until the project is finished.
	pieces.outpost=make("outpost",COAST,QUAY)
	reindex()

static func slot(i:int) -> Vector2i:
	return Vector2i(-13+7*(i%4),-9+7*floori(i/4.))

static func ocean(p:Vector2) -> Vector2:
	return Shore.CAMP+p/SCALE

static func from_chart(p:Vector2) -> Vector2:
	return (p-Shore.CAMP)*SCALE

func district(_zone:String) -> Rect2i:
	return AREA

func gateway(_zone:String) -> Vector2i:
	return LANDING

func in_bounds(zone:String,p:Vector2i) -> bool:
	return zone==COAST and AREA.has_point(p)

func open_zone(zone:String,p:Vector2i) -> bool:
	return in_bounds(zone,p) and not STEPS.has_point(p) and not RUIN.has_point(p) and not GROVE.has_point(p)

func geology(zone:String,p:Vector2i) -> String:
	if not in_bounds(zone,p):return "界外"
	if _samples.has(p):return _samples[p]
	var value:=_survey(p)
	_samples[p]=value
	return value

func _survey(p:Vector2i) -> String:
	if CENTRAL.has_point(p):return "实土"
	if AQUIFER.has_point(p):return "含水层"
	if RUIN.has_point(p):return "修复点"
	if GROVE.has_point(p):return "采集区"
	if STEPS.has_point(p):return "登岸通道"
	var a:=ocean(Vector2(p)*.5+Vector2(.25,.25))
	var sea:=shore.distance_at(a.x,a.y)
	if sea<0:return "水域"
	if p.x>=-24 and p.x<26 and p.y>=26 and p.y<35:return "岩基"
	if sea<.29:return "松砂"
	if sea<.58:return "软泥" if shore.shape in [2,4] else "松砂"
	if p.x<-16 and p.y>1 and p.y<=22:return "硬土"
	var val:=sin(a.x*2.43+shore.phase)+cos(a.y*3.42+.8*shore.phase)
	if val>1.38:return "岩基"
	if val< -1.25:return "松砂"
	return "硬土" if shore.shape in [1,5] else "实土"

func elevation(_zone:String,p:Vector2i) -> int:
	if _h.has(p):return _h[p]
	if p.y==35 and p.x>=-24 and p.x<=26:return 0
	var a:=ocean(Vector2(p)*.5)
	var h:=roundi(shore.altitude(a.x,a.y)*SCALE*100.)
	_h[p]=h
	return h

func walkable_ground(bytes:PackedByteArray,stride:int) -> void:
	if _line!=stride or _walk.size()!=bytes.size():
		_line=stride
		_walk.resize(bytes.size())
		_walk.fill(1)
		var k:=stride+1
		for z in range(AREA.position.y,AREA.end.y):
			for x in range(AREA.position.x,AREA.end.x):
				var p:=Vector2i(x,z)
				if (STEPS.has_point(p) and p.y<35) or (open_zone(COAST,p) and geology(COAST,p)!="水域" and _step_ok(p)):_walk[k]=0
				k+=1
			k+=2
	for i in bytes.size():bytes[i]=_walk[i]

func _step_ok(p:Vector2i) -> bool:
	if absi(p.x)<26 and p.y>=-25 and p.y<=32:return true
	var n:=elevation(COAST,p)
	return absi(n-elevation(COAST,p+Vector2i.RIGHT))<=18 and absi(n-elevation(COAST,p+Vector2i.DOWN))<=18

func can_place(id:String,data:Dictionary,check_route:=true) -> Dictionary:
	var result:=super(id,data,check_route)
	if not result.ok:
		for p:Vector2i in result.bad:
			if open_zone(COAST,p) or not AREA.has_point(p):continue
			result.message=geology(COAST,p)+"需要保留，选一块空地。"
			break
		return result
	if data.kind!="outpost":return result
	# Verify that four water rows really open into the surveyed fairway.
	var box:=bounds(data)
	for lane in [-1,0]:
		for dist in range(4,11):
			var u:=Vector2(0.,.5*float(dist)+.26).rotated(data.turn*PI*.5)
			var v:=Vector2(lane*.5+.25,0.).rotated(data.turn*PI*.5)
			var pos:=ocean(Vector2(box.get_center())*.5+u+v)
			if shore.distance_at(pos.x,pos.y)>=0.:
				result.message="栈桥外有浅滩挡住航道。把栈桥朝向南面的开阔水面。"
				result.ok=false
				return result
	return result
