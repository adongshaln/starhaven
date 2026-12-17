extends RefCounted
## Short, modelled verge plants share a single material. A new layout suppresses
## only the clumps under its actual footprint, without shuffling the neighbours.
const B=preload("res://scripts/settlement/SiteBoard.gd")
const PLANTS:=["meadow_clover","meadow_daisy","meadow_gold","meadow_lilac","meadow_sedge","wayside","foxtail","river_iris"]
const LOCAL:=[
	["meadow_daisy","meadow_clover","meadow_sedge","meadow_lilac"],
	["meadow_lilac","meadow_clover","meadow_clover","meadow_daisy"],
	["meadow_gold","meadow_gold","foxtail","meadow_sedge"],
	["meadow_daisy","meadow_gold","meadow_sedge","meadow_clover"],
	["river_iris","meadow_sedge","meadow_lilac","foxtail"],
	["foxtail","foxtail","meadow_sedge","meadow_daisy"]]
var plan:Array=[]
var _seed:=-1
var _board_id:=-1
var _revision:=-1
var _lots:=[]
var _safe:=[]
var _settled:={}

static func cover(at:Vector3,radius:float) -> Rect2i:
	var r:=Vector3(radius,0,radius)
	var first:=B.cell(at-r)
	return Rect2i(first,B.cell(at+r)-first+Vector2i.ONE)

static func clear_space(board:B,zone:String,patch:Rect2i) -> bool:
	for i in range(patch.position.x,patch.end.x):
		for j in range(patch.position.y,patch.end.y):
			if board.item_at(zone,Vector2i(i,j))!="":return false
	return true

static func _stash(rng:RandomNumberGenerator,rows:Array,kind:String,at:Vector3,scale:float,virgin:bool) -> void:
	var pose:=Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*scale),at)
	var radius:=.366 if kind in ["foxtail","river_iris"] else .311
	rows.append([kind,pose,cover(at,radius*scale),virgin])

static func _lot(seed_value:int,index:int) -> Array:
	var rows:=[]
	var rng:=RandomNumberGenerator.new()
	rng.seed=seed_value*9757+index*107+361
	var origin:=B.world(B.lot_origin(index))-Vector3(.25,0,.25)
	var palette:Array=LOCAL[B.lot_type(index)]
	# Grow patches together. Keep mature flowers off the dirt paths.
	for i in 48:
		var root:=Vector3(rng.randf_range(.87,17.03),-.015,rng.randf_range(.33,24.22))
		if i%4==0:root.z=rng.randf_range(16.19,19.86)
		if i%5==0:root.x=rng.randf_range(1.,1.97) if i%2 else rng.randf_range(15.6,17.)
		var flower:String=palette[rng.randi_range(0,palette.size()-1)]
		for j in rng.randi_range(2,5):
			var angle:=rng.randf()*TAU
			var point:=root+Vector3(cos(angle),0,sin(angle))*.247*j
			if point.x<.74 or point.x>17.26 or absf(point.z-20.7)<.76:continue
			var kind:=flower if j==0 or (j==1 and i%3==1) else ("meadow_clover" if i%2 else "meadow_sedge")
			if kind in ["foxtail","river_iris"] and point.z<16. and point.x>2. and point.x<15.:
				kind="meadow_clover"
			_stash(rng,rows,kind,origin+point,rng.randf_range(.68,1.21),i%3==0 or point.z>16.)
	for i in 17:
		var point:=Vector3(rng.randf_range(.23,17.62),.0,20.7+rng.randf_range(-.586,.59))
		if i%2:point=Vector3(rng.randf_range(-.56,.55),0,rng.randf_range(.22,24.4))
		_stash(rng,rows,"wayside",origin+point,rng.randf_range(.57,1.09),true)
	return rows

func fields(groups:Dictionary,board:B,lane,seed_value:int) -> void:
	if plan.is_empty() or _seed!=seed_value:
		_seed=seed_value
		plan.clear()
		for index in 24:plan.append(_lot(seed_value,index))
		_revision=-1
	if _board_id!=board.get_instance_id() or _revision!=board.revision or board.clearings!=_lots:
		_board_id=board.get_instance_id()
		_revision=board.revision
		_lots=board.clearings.duplicate()
		_safe.clear()
		_settled.clear()
		for index in 24:
			var virgin:=index not in board.clearings
			for patch:Array in plan[index]:
				if virgin and not patch[3]:continue
				if not clear_space(board,B.NORTH,patch[2]):continue
				_safe.append(patch)
				if patch[0] not in _settled:_settled[patch[0]]=[]
				_settled[patch[0]].append(patch[1])
	if lane==null or lane.length<=0.:
		for key:String in _settled:
			if key not in groups:groups[key]=[]
			groups[key].append_array(_settled[key])
		return
	for patch:Array in _safe:
		if lane.touches(patch[2]):continue
		if patch[0] not in groups:groups[patch[0]]=[]
		groups[patch[0]].append(patch[1])

static func garden(groups:Dictionary,board:B) -> void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=45672
	for i in 96:
		var x:=rng.randf_range(-12.,21.3)
		var z:=rng.randf_range(-8.6,9.28)
		var plant:String=PLANTS[i%5]
		if i%5==2:
			x=(7.86 if i%2 else 12.67)+rng.randf_range(-.107,.108)
			plant="river_iris"
		var angle:=rng.randf()*TAU
		var s:=rng.randf_range(.736,1.142)
		var at:=Vector3(x,0,z)
		if (x>8.05 and x<12.38) or at.distance_to(Vector3(.75,0,0))<2.4:continue
		if not clear_space(board,B.HOME,cover(at,s*.39)):continue
		if plant not in groups:groups[plant]=[]
		groups[plant].append(Transform3D(Basis(Vector3.UP,angle).scaled(Vector3.ONE*s),at))
