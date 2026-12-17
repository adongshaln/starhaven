extends RefCounted

## Only edits which overlap a known sweep have to run the vehicle search
## again. The rigid foundation/footpath rules stay in SiteBoard. A lost
## machine route is advisory unless an actual shift has already set out.
const B=preload("res://scripts/settlement/SiteBoard.gd")
const Grid=preload("res://scripts/settlement/DriveGrid.gd")
const Track=preload("res://scripts/settlement/DrivePath.gd")
var revision:=-1
var reference:Dictionary={}
var waiting:=[]
var invalid:=[]
var reduced:=[]
var old_board:B
var trial:B
var updated:=false

static func count_plan(board:B,i:int,plots:Array) -> Dictionary:
	if not "shed" in board.pieces or board.pieces.shed.zone!=B.NORTH or plots.size()<Grid.MINIMUM:return {}
	return Grid.new().plan(board,plots,8 if B.lot_type(i)==2 else 16)

static func _plots(board:B) -> Dictionary:
	var ids:={}
	for key:String in board.pieces:
		var data:Dictionary=board.pieces[key]
		if data.zone!=B.NORTH or data.kind!="soil" or key=="loan":continue
		var i:=B.at_lot(B.bounds(data).get_center())
		if i<0 or i not in board.clearings:continue
		if not i in ids:ids[i]=[]
		ids[i].append(key)
	return ids

func _remember(board:B) -> void:
	if revision==board.revision and old_board==board:return
	revision=board.revision
	old_board=board
	reference.clear()
	var plots:=_plots(board)
	for i:int in plots:
		var plan:=count_plan(board,i,plots[i])
		if not plan.get("ok",false):continue
		var trace:=Track.new()
		trace.build(plan.drive)
		reference[i]={"count":plan.n,"route":trace,"fields":plan.plots}

func reset() -> void:
	waiting.clear()
	invalid.clear()
	reduced.clear()
	updated=false
	trial=null

func single(board:B,id:String,loc:Dictionary) -> void:
	reset()
	var current:Dictionary=board.pieces.get(id,{})
	if loc.zone!=B.NORTH and current.get("zone","")!=B.NORTH:return
	if loc.kind in Grid.SAFE:return
	if not "shed" in board.pieces:
		if loc.kind=="shed" and loc.zone!=B.NORTH:invalid.append("北原全部田区")
		return
	var b:=B.new(false)
	b.pieces=board.pieces.duplicate()
	b.clearings=board.clearings
	var key:=id if id!="" else "@"
	b.pieces[key]=loc.duplicate()
	var prior:={}
	if not current.is_empty():prior[key]=current
	review(board,b,prior,{key:loc})

func review(board:B,planned:B,before:Dictionary,edits:Dictionary) -> void:
	reset()
	if not "shed" in board.pieces:return
	if edits.is_empty() and before.is_empty():return
	var changes:=[]
	for obj:Dictionary in edits.values():
		if obj.zone==B.NORTH and obj.kind not in Grid.SAFE:changes.append(B.bounds(obj))
	var lost:=[]
	for id:String in before:
		var data:Dictionary=before[id]
		if data.zone==B.NORTH and data.kind=="soil":lost.append(id)
	var moves_shed:bool=edits.has("shed") or before.has("shed")
	if changes.is_empty() and not moves_shed and lost.is_empty():return
	_remember(board)
	if reference.is_empty():return
	if "shed" not in planned.pieces or planned.pieces.shed.zone!=B.NORTH:
		invalid.append("北原全部田区")
		return
	trial=planned
	var plots:=_plots(planned)
	for i:int in reference:
		var prior:Dictionary=reference[i]
		var affected:=moves_shed
		if not affected:
			for id in lost:
				if id in prior.fields:affected=true;break
		if not affected:
			for rect:Rect2i in changes:
				if prior.route.touches(rect):affected=true;break
		if affected:waiting.append({"i":i,"plots":plots.get(i,[])})
	if not waiting.is_empty() and trial.revision==0:trial.reindex()
	step()

func step(ms:=5) -> void:
	if waiting.is_empty():return
	var time:=Time.get_ticks_msec()
	updated=true
	while not waiting.is_empty():
		var request:Dictionary=waiting.pop_front()
		var i:int=request.i
		var p:=count_plan(trial,i,request.plots)
		var label:=String.chr(65+i%6)+str(1+floori(i/6.))
		if not p.get("ok",false):invalid.append(label)
		elif int(p.n)<int(reference[i].count):reduced.append(label+" 降至 %d 畦"%p.n)
		if Time.get_ticks_msec()-time>=ms:break

func message() -> String:
	var pieces:=[]
	if not invalid.is_empty():
		var scope:="、".join(invalid.slice(0,3))
		if invalid.size()>3:scope+="等 %d 处"%invalid.size()
		pieces.append(scope+"将暂停机耕，仍可手作")
	if not reduced.is_empty():pieces.append("、".join(reduced.slice(0,2)))
	if not waiting.is_empty():pieces.append("正在复核 %d 处车道"%waiting.size())
	updated=false
	return "。".join(pieces)
