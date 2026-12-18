extends RefCounted

## Integer X/Z half-metre coordinates. Identity survives a move. Occupation and
## reachability are derived data rebuilt from the same records after a load.
const Access=preload("res://scripts/settlement/AccessGrid.gd")
const C = preload("res://scripts/settlement/Charter.gd")
const Profiles = preload("res://scripts/settlement/SiteProfiles.gd")
const HOME := "home"
const NORTH := "north"
const COAST := "coast"
## Extra home districts have their own addresses. Their fixed survey
## centres also anchor the associated taps, even after removing every frame.
const BANKS:={
	"hill":["河湾北坡",Vector2i(-15,-11)],
	"wind":["风车坡",Vector2i(7,-6)],
	"lawn":["营地南坪",Vector2i(3,10)],
	"upper":["东岸上游",Vector2i(34,-9)],
	"lower":["东岸下游",Vector2i(34,9)]
}
const HOUSE := Rect2i(-25,-18,69,36)
const PLAIN := Rect2i(-108,-102,216,225)
const CORNERS := [Vector2i(0,0),Vector2i(1,0),Vector2i(0,1),Vector2i(1,1)]
const DIR := [Vector2i.DOWN,Vector2i.LEFT,Vector2i.UP,Vector2i.RIGHT]
const ARRIVAL := Vector2i(1,4)
const DEFAULTS := {
	"kitchen":[4,5,0], "well":[-14,-13,0], "glasshouse":[2,-13,0], "mill":[-23,-15,0],
	"barn":[9,-14,0],"hall":[-8,-17,0], "pier":[13,6,3],"bridge":[15,-2,0],
	"smeltery":[27,-14,0],"mine_station":[36,-14,0],"dorm":[34,-5,0],
	"compost":[28,-4,0],"oven":[28,5,0],"observatory":[37,9,0],"hub":[-17,106,0],
	"shed":[-6,106,0],"fruit_house":[7,105,0],"market_hall":[-34,105,0],
}
const EXTRAS := {"cottage":[9,8,2],"apartments":[8,8,3],"commons_park":[8,7,1],"bookshop":[8,7,2],"cafe":[8,8,2],"bakery":[8,7,2],"flower_shop":[7,7,2],
	"infirmary":[8,8,2],"bathhouse":[10,8,3],
	"tree":[2,2,1],"bench":[3,1,1],"arch":[4,1,1],"rose_lattice":[2,1,1],
	"guest_board":[3,2,1],"tea_corner":[4,3,1],"rain_barrel":[2,2,1],"quay_crane":[3,3,1],
	"grain_scale":[3,2,1],"bread_safe":[3,2,1],"firefly_lamp":[2,2,1],"study_desk":[4,3,1],
	"boat_beacon":[2,1,1],"harvest_cart":[3,2,1],"frost_globe":[2,2,1],"four_winds":[5,4,1],"island_light":[4,4,1],
	"river_wheel":[11,8,3],"birch_retreat":[10,8,2],"sun_nursery":[11,8,2],
	"engine_yard":[12,9,3],"reed_basin":[11,8,2],"signal_house":[9,8,3],"six_paths":[3,3,1],
	"market_hall":[11,7,2],"fruit_house":[9,8,2],"cherry_tree":[5,5,2],"peach_tree":[5,5,2],"apple_tree":[5,5,2],"mandarin_tree":[5,5,2]}
const PASSABLE := ["tile","bridge","arch","canal"]
const FOREGROUND := ["cottage","apartments","commons_park","bookshop","cafe","bakery","flower_shop","infirmary","bathhouse","lamp","lantern","mill","barn","tree","camp","glasshouse","smeltery","hall","shed","oven","dorm","observatory","mine_station","four_winds","frost_globe","island_light","market_hall","fruit_house","cherry_tree","peach_tree","apple_tree","mandarin_tree","six_paths"]+C.STATIONS
var pieces: Dictionary = {}
var stored: Dictionary = {}
var improved: Dictionary = {}
var clearings: Array = []
var revision := 0
var _next_id := 1
var _routes:Dictionary={}
var _cells := {"home":{},"north":{},"coast":{}}
var _floors := {"home":{},"north":{},"coast":{}}

static func profile(kind: String) -> Dictionary:
	if Profiles.PROFILES.has(kind): return Profiles.PROFILES[kind]
	var spec: Array = EXTRAS.get(kind,[1,1,1])
	return {"w":spec[0],"h":spec[1],"grade":spec[2],"rise":16,"step":6,"dx":0,"dz":0,"mutable":true}

static func shape(kind: String, turn := 0) -> Vector2i:
	var spec=profile(kind)
	return Vector2i(spec.h,spec.w) if turn%2 else Vector2i(spec.w,spec.h)

## A cropland draft is an envelope, never a persisted building. All actual
## beds still use the standard six-by-five foundation.
static func footprint(data:Dictionary) -> Vector2i:
	if data.kind=="cropland":
		var raw:=Vector2i(clampi(int(data.get("cols",2)),1,4)*6,clampi(int(data.get("rows",2)),1,4)*5)
		return Vector2i(raw.y,raw.x) if int(data.turn)%2 else raw
	return shape(data.kind,data.turn)

static func bounds(data: Dictionary) -> Rect2i:
	return Rect2i(Vector2i(data.x,data.y),footprint(data))

static func cell(point: Vector3) -> Vector2i:
	return Vector2i(floori(point.x*2),floori(point.z*2))

static func world(point: Vector2i) -> Vector3:
	return Vector3(point.x*.5+.25,0,point.y*.5+.25)

static func position(data: Dictionary) -> Vector3:
	var dims := footprint(data)
	return Vector3(data.x * .5+dims.x*.25,0,data.y*.5+dims.y*.25)

static func offset(data: Dictionary) -> Vector3:
	var info := profile(data.kind)
	return Vector3(info.dx,0,info.dz).rotated(Vector3.UP,-PI*.5*int(data.turn))

static func has_door(kind:String) -> bool:
	return kind in C.PROJECTS or kind in C.BLOCKS or kind in ["fire","camp","lumber","nursery","hay","spring","outpost"]

static func _door_rows(data:Dictionary,width:int,depth:int) -> Array[Vector2i]:
	var result:Array[Vector2i]=[]
	var spec:=profile(data.kind)
	var origin:=Vector2i(data.x,data.y)
	var n:=floori((spec.w-width)*.5)
	for row in depth:
		for j in width:
			var x:=n+j
			var z:=int(spec.h)+row if data.kind not in ["pier","outpost"] else -1-row
			match int(data.turn):
				0:result.append(origin+Vector2i(x,z))
				1:result.append(origin+Vector2i(spec.h-z-1,x))
				2:result.append(origin+Vector2i(spec.w-x-1,spec.h-z-1))
				3:result.append(origin+Vector2i(z,spec.w-x-1))
	return result

static func doors(data: Dictionary) -> Array[Vector2i]:
	var wide:bool=data.kind in C.STATIONS or data.kind in ["kitchen","pier","glasshouse","smeltery","hall","barn","shed","dorm","hub","fruit_house","market_hall"]
	return _door_rows(data,2 if wide else 1,1)

static func apron(data:Dictionary) -> Array[Vector2i]:
	if data.kind=="outpost":return _door_rows(data,4,2)
	if data.kind=="shed":return _door_rows(data,4,4)
	if data.kind in C.STATIONS:return _door_rows(data,3,2)
	if data.kind=="hall":return _door_rows(data,4,2)
	if data.kind=="smeltery":return _door_rows(data,3,2)
	return doors(data)

static func lot_origin(lot: int) -> Vector2i:
	return Vector2i(-108 + posmod(lot,6)*36, 52-floori(lot/6.0)*49)

static func field_id(lot: int, i: int) -> String:
	return "n%d_%d" % [lot,i]

static func field_loc(lot: int, i: int) -> Vector2i:
	return lot_origin(lot)+Vector2i(4+(i%4)*7,5+floori(i/4.0)*7)

static func at_lot(p: Vector2i) -> int:
	var a:=floori((p.x+108)/36.0)
	var b:=floori((p.y+95)/49.0)
	return (3-b)*6+a if a>=0 and a<6 and b>=0 and b<4 else -1

static func lot_type(lot: int) -> int:
	return [0,1,0,1,0,1, 0,1,2,2,3,3, 2,2,3,3,3,3, 4,4,4,5,5,5][clampi(lot,0,23)]

static func lot_name(lot: int) -> String:
	return C.ZONES[lot_type(lot)][0]+" "+String.chr(65+lot%6)+str(1+floori(lot/6.0))

static func home_district(center:Vector2i) -> String:
	if center.x>=24:return "upper" if center.y<0 else "lower"
	if center.x>=-3:return "wind" if center.y<0 else "lawn"
	return "hill" if center.y< -4 else "garden"

static func local_group(group:String) -> bool:
	return group=="garden" or group in BANKS

static func make(kind: String, zone: String, p: Vector2i, turn := 0) -> Dictionary:
	return {"kind":kind,"zone":zone,"x":p.x,"y":p.y,"turn":posmod(turn,4)}

static func station_site(kind:String,lot:int,x:=11) -> Dictionary:
	return make(kind,NORTH,lot_origin(lot)+Vector2i(x,36))

func station_lots(kind:String) -> Array:
	var options:=[]
	var district:=C.STATIONS.find(kind)
	if district<0:return []
	for lot in clearings:
		if lot_type(lot)==district:options.append(lot)
	options.sort()
	return options

func station_candidate(kind:String,lot:int=-1) -> Dictionary:
	if kind not in C.STATIONS:return {}
	var sites:=station_lots(kind) if lot<0 else [lot]
	if sites.is_empty():return recommended(kind)
	# Try the firm service strip first and keep the original crops intact.
	for slot in sites:
		for x in [11,3,23,6,19,0,15]:
			var at:=station_site(kind,slot,x)
			if can_place(kind,at,false).ok:return at
	return station_site(kind,sites.front())

static func recommended(kind: String) -> Dictionary:
	if kind in C.STATIONS:return station_site(kind,[0,1,8,10,18,21][C.STATIONS.find(kind)])
	var at: Array = DEFAULTS.get(kind,[27,3,0])
	return make(kind,NORTH if kind in ["shed","hub","fruit_house","market_hall"] else HOME,Vector2i(at[0],at[1]),at[2])

func _init(populate:=true) -> void:
	if not populate:return
	pieces.altar=make("altar",HOME,Vector2i(-3,-4))
	for key: String in C.PROJECTS:
		var proj: Dictionary=C.PROJECTS[key]
		if not proj.has("old"): continue
		var old: String=proj.old
		var corner: Array=DEFAULTS[key]
		var diff:=shape(key)-shape(old)
		pieces[key]=make(old,HOME,Vector2i(corner[0]+floori(diff.x*.5),corner[1]+floori(diff.y*.5)))
	for i in 9:
		pieces["plot%d"%i]=make("soil" if i<6 else "meadow",HOME,Vector2i(-21+i%3*6,-3+floori(i/3.0)*6))
	pieces.bridge=recommended("bridge")
	for p: Vector2i in [Vector2i(-22,-4),Vector2i(-22,15),Vector2i(-3,15),Vector2i(13,15),
			Vector2i(3,5),Vector2i(4,-5),Vector2i(-5,-5),Vector2i(14,-4)]:
		pieces[uid()]=make("lantern",HOME,p)
	pieces[uid()]=make("sign",HOME,Vector2i(13,-4))
	for x in range(-21,-3):
		if x not in [-15,-9]: pieces[uid()]=make("fence",HOME,Vector2i(x,15))
	for z in range(-3,15): pieces[uid()]=make("fence",HOME,Vector2i(-22,z),1)
	for x in range(5,13): pieces[uid()]=make("fence",HOME,Vector2i(x,13))
	# Each path segment is individually editable, including the plaza approach.
	for x in range(-20,16):
		for z in [-6,-5,-4]:
			if z==-4 and x>=-3 and x<6: continue
			pieces[uid()]=make("tile",HOME,Vector2i(x,z))
	for z in range(-10,18):
		for x in [-1,0,1]:
			if z in [-6,-5,-4] or (z>=-4 and z<=3): continue
			pieces[uid()]=make("tile",HOME,Vector2i(x,z))
	for x in range(6,15):
		for z in range(-1,2): pieces[uid()]=make("tile",HOME,Vector2i(x,z))
	reindex()

func road_link() -> int:
	var before:=pieces.size()
	var path:=[]
	for x in range(25,44):
		for z in [0,1,2]:path.append(Vector2i(x,z))
	for z in range(-8,15):
		for x in [30,31,32,33] if z>2 else [32,33]:path.append(Vector2i(x,z))
	for x in range(31,41):
		for z in [14,15]:path.append(Vector2i(x,z))
	for x in range(27,41):
		for z in [-7,-6]:path.append(Vector2i(x,z))
	var reserved:={}
	for p:Vector2i in path:
		if reserved.has(p) or item_at(HOME,p)!="":continue
		reserved[p]=true
		pieces[uid()]=make("tile",HOME,p)
	reindex()
	return pieces.size()-before

func uid() -> String:
	var code:="prop%d"%_next_id
	while pieces.has(code) or stored.has(code):
		_next_id+=1
		code="prop%d"%_next_id
	_next_id+=1
	return code

func set_piece(id: String, data: Dictionary) -> void:
	stored.erase(id)
	if data.is_empty(): pieces.erase(id)
	else: pieces[id]=data.duplicate(true)
	reindex()

func reindex() -> void:
	_cells={HOME:{},NORTH:{},COAST:{}}
	_floors={HOME:{},NORTH:{},COAST:{}}
	for id: String in pieces:index_piece(id)
	revision+=1

func index_piece(id:String) -> void:
	var data:Dictionary=pieces[id]
	var box:=bounds(data)
	var grid:Dictionary=_floors[data.zone] if data.kind=="tile" else _cells[data.zone]
	for x in range(box.position.x,box.end.x):
		for y in range(box.position.y,box.end.y):grid[Vector2i(x,y)]=id

func ground_key(zone: String, p: Vector2i) -> String:
	return "%s/%d/%d"%[zone,p.x,p.y]

func in_bounds(zone: String, p: Vector2i) -> bool:
	return (HOUSE if zone==HOME else PLAIN).has_point(p)

func open_zone(zone: String, p: Vector2i) -> bool:
	if not in_bounds(zone,p): return false
	if zone==NORTH:
		var lot:=at_lot(p)
		return p.y>=101 or lot in clearings
	return true

func geology(zone: String, p: Vector2i) -> String:
	if not in_bounds(zone,p): return "界外"
	if zone==HOME:
		if p.x>=17 and p.x<=23: return "水域"
		if Rect2i(10,-3,3,2).has_point(p) or Rect2i(15,14,2,3).has_point(p) or Rect2i(37,5,4,3).has_point(p):
			return "松砂"
		if p.x>=43 and p.y>9: return "软泥"
		if Rect2i(-15,-14,7,8).has_point(p) or Rect2i(26,6,9,6).has_point(p): return "含水层"
		if p.y<=-7 or p.x>=25: return "岩基" if p.x>=25 else "硬土"
		if p.x>=5 and p.y>=4: return "实土"
		return "实土"
	if p.y>=101: return "硬土"
	var field:=at_lot(p)
	var local:=p-lot_origin(field)
	if local.y>=36: return "硬土"
	if field>=0 and lot_type(field)==4 and local.x<4: return "软泥"
	if local.x<3: return "松砂"
	return "实土"

func tilth_issue(zone:String,p:Vector2i) -> String:
	if not open_zone(zone,p):return "土地未开垦" if in_bounds(zone,p) else "界外"
	var earth:=geology(zone,p)
	if earth=="水域":return "基础伸入水域"
	if _floors[zone].has(p):return "石板铺装，需预制田框"
	if improved.has(ground_key(zone,p)):return "地基已加固，需预制田框"
	if earth in ["实土","硬土","含水层"]:return ""
	if earth=="软泥":return "软泥承载不足"
	return earth+"，需预制田框"

func bare(data:Dictionary) -> bool:
	var box:=bounds(data)
	for x in range(box.position.x,box.end.x):
		for z in range(box.position.y,box.end.y):
			if tilth_issue(data.zone,Vector2i(x,z))!="":return false
	return true

func elevation(zone: String, p: Vector2i) -> int:
	# Heights are integer centimetres at the grid vertices.
	if zone==HOME:
		return maxi(0, -p.x-23)*7 + maxi(0,p.y-15)*maxi(0,p.x-34)
	return 0

func grade(zone: String, p: Vector2i) -> int:
	var soil:=geology(zone,p)
	var base:int={"软泥":0,"松砂":1,"实土":2,"含水层":2,"硬土":3,"岩基":3}.get(soil,0)
	if not improved.is_empty(): return maxi(base,int(improved.get(ground_key(zone,p),0)))
	return base

func item_at(zone: String, p: Vector2i, floor_first := false) -> String:
	var floor_id:String=_floors.get(zone,{}).get(p,"")
	if floor_first and floor_id!="": return floor_id
	return _cells.get(zone,{}).get(p,floor_id)

func candidate(id: String) -> Dictionary:
	if not C.PROJECTS.has(id): return {}
	if id in C.STATIONS and not pieces.has(id):return station_candidate(id)
	if not pieces.has(id): return recommended(id)
	var old:Dictionary=pieces[id]
	var current:=recommended(id)
	if not DEFAULTS.has(id): return current
	var corner:Vector2i=bounds(current).position
	var difference:=shape(id)-shape(old.kind)
	var start:=corner+Vector2i(floori(difference.x*.5),floori(difference.y*.5))
	if old.zone==current.zone and Vector2i(old.x,old.y)==start and old.turn==current.turn: return current
	var target:=shape(id,old.turn)
	var center:=position(old)
	return make(id,old.zone,Vector2i(roundi(center.x*2-target.x*.5),roundi(center.z*2-target.y*.5)),old.turn)

func district(zone:String) -> Rect2i:
	return HOUSE if zone==HOME else PLAIN

func gateway(zone:String) -> Vector2i:
	return ARRIVAL if zone==HOME else Access.GATE

func access(zone:String) -> Access:
	if zone not in _routes:_routes[zone]=Access.new()
	var result:Access=_routes[zone]
	if result.version!=revision:result.setup(self,zone)
	return result

func routing(id:String,data:Dictionary,zone:String) -> Dictionary:
	return access(zone).evaluate(self,id,data,zone)

func can_place(id: String, data: Dictionary, check_route := true) -> Dictionary:
	var area:=bounds(data)
	var zone:String=data.zone
	var spec:=profile(data.kind)
	var kind:String=data.kind
	var min_grade:=3
	var low:=100000
	var high:=-100000
	var step:=0
	var bad:Dictionary={}
	var repair:Dictionary={}
	var extra := ""
	if id=="altar" or kind=="altar": extra="星穗祭坛是镇心，不能移动或拆除。"
	for x in range(area.position.x,area.end.x):
		for z in range(area.position.y,area.end.y):
			var p:=Vector2i(x,z)
			var soil:=geology(zone,p)
			var g:=grade(zone,p)
			var object:String=_cells[zone].get(p,"")
			var path:String=_floors[zone].get(p,"")
			var reason := ""
			var requires_water := (kind=="bridge" and x>=area.position.x+2 and x<area.end.x-1)
			if kind in ["pier","outpost"]:
				match int(data.turn):
					0:requires_water=z>=area.end.y-4
					1:requires_water=x<area.position.x+4
					2:requires_water=z<area.position.y+4
					3:requires_water=x>=area.end.x-4
			var center:=area.get_center()
			var bore:= (kind=="well" or kind=="spring") and Rect2i(center-Vector2i.ONE,Vector2i(2,2)).has_point(p)
			if not open_zone(zone,p):
				reason="界外" if soil=="界外" else "土地未开垦"
			elif kind in C.STATIONS and (zone!=NORTH or at_lot(p)<0 or at_lot(p)!=at_lot(center) or lot_type(at_lot(p))!=C.STATIONS.find(kind)):
				reason="整座需落在同一片已开垦的"+C.ZONES[C.STATIONS.find(kind)][0]
			elif zone==NORTH and id!="loan" and Rect2i(22,109,6,5).has_point(p):reason="公田预留地"
			elif object!="" and object!=id and (kind!="tile" or pieces[object].kind not in ["sign","lantern","bench","arch"]):
				reason="占用 · "+C.name_of(pieces[object].kind)
			elif kind=="tile" and path!="" and path!=id: reason="已有铺装"
			elif requires_water and soil!="水域": reason="泊位需要水面"
			elif not requires_water and soil=="水域": reason="基础伸入水域"
			elif bore and soil!="含水层": reason="井心没有淡水含水层"
			elif kind in C.TREES and zone==NORTH and (at_lot(p)<0 or at_lot(p)!=at_lot(center)):
				reason="果树根系须在同一块已开垦田区内"
			elif kind in C.TREES and path!="" and path!=id:
				reason="果树需要露土，先移走铺装"
			elif kind in C.TREES and (soil in ["岩基","松砂","软泥"] or improved.has(ground_key(zone,p))):
				reason="根系需要天然土层"
			elif kind=="soil" and data.get("earth",false) and tilth_issue(zone,p)!="":
				reason=tilth_issue(zone,p)
			elif not requires_water and g<int(spec.grade):
				reason="承载 %d 级，需要 %d 级"%[g,spec.grade]
				if g>0: repair[p]=int(spec.grade)-g
			if not requires_water:
				min_grade=mini(min_grade,g)
				for corner: Vector2i in CORNERS:
					var vertex:=p+corner
					var h:=elevation(zone,vertex)
					low=mini(low,h)
					high=maxi(high,h)
					if corner.x==0:step=maxi(step,absi(h-elevation(zone,vertex+Vector2i.RIGHT)))
					if corner.y==0:step=maxi(step,absi(h-elevation(zone,vertex+Vector2i.DOWN)))
			if reason!="": bad[p]=reason
	if extra=="" and (high-low>spec.rise or step>spec.step) and int(spec.rise)>0:
		extra="高差 %d 厘米，邻差 %d 厘米。请改选平整地面。"%[high-low,step]
	if kind=="mine_station" and (zone!=HOME or area.get_center().distance_to(Vector2i(41,-16))>11):
		extra="矿车站须靠近东岸矿道入口。"
	if kind=="bridge" and (zone!=HOME or int(data.turn)%2!=0):extra="河桥需要东西方向跨过河道。"
	var network:Dictionary={}
	if bad.is_empty() and extra=="" and kind in FOREGROUND:
		for key:String in pieces:
			if key==id: continue
			var other:Dictionary=pieces[key]
			if other.zone!=zone: continue
			if (kind=="mill" and other.kind in FOREGROUND) or (other.kind=="mill" and kind in FOREGROUND):
				var mill:Dictionary=data if kind=="mill" else other
				var rotor:=position(mill)+Vector3(0,0,1.65).rotated(Vector3.UP,-PI*.5*int(mill.turn))
				var blades:=Vector2(4.2,.56) if int(mill.turn)%2==0 else Vector2(.56,4.2)
				var rotor_box:=Rect2(Vector2(rotor.x,rotor.z)-blades*.5,blades)
				var target:Rect2i=bounds(other) if kind=="mill" else area
				if rotor_box.intersects(Rect2(Vector2(target.position)*.5,Vector2(target.size)*.5)):extra="风叶旋转空间不足。"
			if extra!="":break
	if bad.is_empty() and extra=="" and check_route and (kind not in PASSABLE or kind=="bridge"):
		network=routing(id,data,zone)
		extra=network.message
	var reason:=extra
	if not bad.is_empty(): reason="%d 格不合格 · %s"%[bad.size(),bad.values()[0]]
	return {"ok":bad.is_empty() and extra=="","bad":bad,"message":reason,"repair":repair,"grade":min_grade,
			"rise":maxi(0,high-low),"step":step,"box":area,"count":area.get_area(),"version":revision,"network":network}

func save() -> Dictionary:
	return {"pieces":pieces.duplicate(true),"stored":stored.duplicate(true),"lots":clearings.duplicate(),
			"improved":improved.duplicate(),"serial":_next_id}

func restore(raw: Dictionary) -> void:
	if not raw.get("pieces") is Dictionary: return
	var altar:Dictionary=pieces.altar
	pieces={"altar":altar}
	stored.clear()
	clearings.clear()
	improved=C.copy_data(raw.get("improved"),{})
	for i in C.copy_data(raw.get("lots"),[]):
		if (i is float or i is int) and i>=0 and i<24 and int(i) not in clearings:clearings.append(int(i))
	for group in ["pieces","stored"]:
		var values:Dictionary=C.copy_data(raw.get(group),{})
		for id:String in values:
			var data:Variant=values[id]
			if not data is Dictionary or not data.has_all(["turn","kind","zone","x","y"]):continue
			if id=="altar" or data.kind=="altar" or not data.zone in [HOME,NORTH]:continue
			if not Profiles.PROFILES.has(data.kind) and not EXTRAS.has(data.kind):continue
			if not (data.x is float or data.x is int) or not (data.y is int or data.y is float): continue
			data.x=int(data.x)
			data.y=int(data.y)
			data.turn=C.clean_int(data.turn)%4
			if data.kind!="soil" or data.get("earth",false)!=true:data.erase("earth")
			if data.kind!="soil" or data.zone!=HOME or not data.get("bank","") in BANKS:data.erase("bank")
			if group=="pieces":pieces[id]=data
			else: stored[id]=data
	_next_id=maxi(C.clean_int(raw.get("serial"),1),1)
	reindex()
