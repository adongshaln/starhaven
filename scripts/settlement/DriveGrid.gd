extends RefCounted

## A 1.93 m implement needs four clear half-metre columns. Grid points are
## centres of 4 x 4 patches, not the centres of walkable pedestrian cells.
## The same compact integer waypoints are used by the roster and the view.
const B=preload("res://scripts/settlement/SiteBoard.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const Track=preload("res://scripts/settlement/DrivePath.gd")
const WIDTH:=4
const MINIMUM:=8
const DIRECTION:=[Vector2i.DOWN,Vector2i.LEFT,Vector2i.UP,Vector2i.RIGHT]
const SAFE:=["tile","canal"]
var field:B
var main:=AStarGrid2D.new()
var origin:Vector2i
var tip:Vector2i
var aisle:=Rect2i()
var reason:=""
var obstacle:=""
var _forward:=Vector2i.DOWN
var _graph:Dictionary={}
var _points:Dictionary={}

static func _expand(area:Rect2i,r:int) -> Rect2i:
	return Rect2i(area.position-Vector2i.ONE*(r-1),area.size+Vector2i.ONE*(r*2-1))

func _fill(box:Rect2i,solid:bool,r:=2) -> void:
	var section:=main.region.intersection(_expand(box,r))
	if not section.has_area():return
	main.fill_solid_region(section,solid)
	if solid and r<4:
		var outer:=main.region.intersection(_expand(box,6))
		main.fill_weight_scale_region(outer,3.75)

func _landscape(passages:Array,wide:=false) -> void:
	var margin:=3 if wide else WIDTH/2
	var region:=B.PLAIN.grow(-margin)
	region.size+=Vector2i.ONE
	main.region=region
	main.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_NEVER
	main.default_compute_heuristic=AStarGrid2D.HEURISTIC_MANHATTAN
	main.default_estimate_heuristic=AStarGrid2D.HEURISTIC_MANHATTAN
	main.update()
	main.fill_solid_region(region,false)
	main.fill_weight_scale_region(region,1.)
	for i in 24:
		if i in field.clearings:continue
		var corner:=B.lot_origin(i)
		_fill(Rect2i(corner+Vector2i(3,2),Vector2i(30,32)),true,margin)
	for id:String in field.pieces:
		var site:Dictionary=field.pieces[id]
		if site.zone!=B.NORTH or site.kind in SAFE or id in passages:continue
		var radius:=4 if wide else margin
		if id=="shed":radius=6
		_fill(B.bounds(site),true,radius)
	# Exit straight before the first turn. Do not let a shortest path double
	# back through the quarter-turn area at the garage door.
	for n in range(3):
		if main.region.has_point(origin+_forward*n):main.set_point_solid(origin+_forward*n,true)

static func yard(shed:Dictionary) -> Rect2i:
	var loc:=B.apron(shed)
	var low:=loc[0].min(loc.back())
	return Rect2i(low,Vector2i(4,4))

func setup(board:B) -> void:
	field=board
	_graph.clear()
	_points.clear()
	reason=""
	obstacle=""
	if not "shed" in board.pieces or board.pieces.shed.kind!="shed":
		reason="要先在北原建好农机棚。"
		return
	var shed:Dictionary=board.pieces.shed
	if shed.zone!=B.NORTH:
		reason="农机棚在河湾。把它移到北原，才能连上车道。"
		return
	var face:Vector2i=DIRECTION[int(shed.turn)]
	aisle=yard(shed)
	origin=aisle.get_center()+face
	_forward=face
	tip=origin+face*3
	for x in range(aisle.position.x,aisle.end.x):
		for z in range(aisle.position.y,aisle.end.y):
			var p:=Vector2i(x,z)
			var id:=board.item_at(B.NORTH,p)
			if not board.in_bounds(B.NORTH,p) or (id!="" and board.pieces[id].kind not in SAFE):
				reason="棚门前要留 4 × 4 格的调头位置。"
				return

func _open(p:Vector2i) -> bool:
	return main.region.has_point(p) and not main.is_point_solid(p)

func _link(a:Vector2i,b:Vector2i) -> bool:
	if a.x!=b.x and a.y!=b.y:return false
	var delta:=(b-a).sign()
	for k in maxi(absi(a.x-b.x),absi(a.y-b.y))+1:
		if not _open(a+delta*k):return false
	return true

func _neighbors(ids:Array) -> void:
	_graph.clear()
	_points.clear()
	for id:String in ids:
		if not id in field.pieces:continue
		var data:Dictionary=field.pieces[id]
		if data.zone!=B.NORTH or data.kind!="soil":continue
		var center:=B.bounds(data).get_center()
		if not _open(center):continue
		_points[id]=center
		_graph[id]=[]
	for a:String in _points:
		var first:=B.bounds(field.pieces[a])
		for b:String in _points:
			if a>=b:continue
			var next:=B.bounds(field.pieces[b])
			if next.size!=first.size:continue
			var delta:Vector2i=(_points[b]-_points[a]).abs()
			if not ((delta.x==0 and delta.y<=first.size.y+2) or (delta.y==0 and delta.x<=first.size.x+2)):continue
			if not _link(_points[a],_points[b]):continue
			_graph[a].append(b)
			_graph[b].append(a)

func _prefer(a:String,b:String) -> bool:
	var n:int=_graph[a].size()-_graph[b].size()
	if n!=0:return n<0
	var loc:Vector2i=_points[a]
	var dst:Vector2i=_points[b]
	return loc.distance_squared_to(tip)<dst.distance_squared_to(tip)

func _rank(a:String,b:String,from:Vector2i,facing:Vector2i,horizontal:bool) -> bool:
	var da:Vector2i=(_points[a]-from).sign()
	var db:Vector2i=(_points[b]-from).sign()
	if (da.x!=0)!=(db.x!=0):return (da.x!=0)==horizontal
	if da==facing and db!=facing:return true
	if da!=facing and db==facing:return false
	return _prefer(a,b)

func _branch(current:String,prev:Vector2i,state:Dictionary) -> void:
	var cost:=int(state.weights.get(current,0))
	if current in state.visited or state.budget<cost or state.plots.size()>=state.limit:return
	state.budget-=cost
	state.visited[current]=true
	state.plots.append(current)
	var p:Vector2i=_points[current]
	state.path.append(p)
	var neighbors:Array=_graph[current].duplicate()
	neighbors.sort_custom(_rank.bind(p,(p-prev).sign(),int(field.pieces[current].turn)%2==0))
	for neighbor:String in neighbors:
		if state.plots.size()>=state.limit:break
		if neighbor in state.visited:continue
		var size:int=state.path.size()
		_branch(neighbor,p,state)
		if state.path.size()>size:state.path.append(p)

static func _trim(trace:Array,selected:int) -> Array:
	var used:={}
	var output:=[]
	for p:Vector2i in trace:
		used[p]=true
		output.append(p)
		if used.size()==selected:break
	return output

static func _compact(points:Array) -> Array:
	var packed:=[]
	var prior:=Vector2i(-9999,-9999)
	var normal:=Vector2i.ZERO
	for p:Vector2i in points:
		if p==prior:continue
		var dir:Vector2i=(p-prior).sign()
		if dir==normal and packed.size()>=4:
			packed[-2]=p.x
			packed[-1]=p.y
		else:
			packed.append(p.x)
			packed.append(p.y)
		normal=dir
		prior=p
	return packed

func _approach(dest:Vector2i,avoid:Vector2i) -> Array:
	if not _open(tip) or not _open(dest):return []
	var next:=dest+(avoid-dest).sign()
	if not _open(next):return main.get_id_path(tip,dest)
	main.set_point_solid(next,true)
	var points:=main.get_id_path(tip,dest)
	main.set_point_solid(next,false)
	if points.is_empty():return main.get_id_path(tip,dest)
	return points

func _front_clear() -> bool:
	var edge:=aisle
	edge.position+=_forward*4
	if not B.PLAIN.encloses(edge):return false
	for x in range(edge.position.x,edge.end.x):
		for z in range(edge.position.y,edge.end.y):
			var id:=field.item_at(B.NORTH,Vector2i(x,z))
			if id!="" and field.pieces[id].kind not in SAFE:return false
	return true

func _arrange(state:Dictionary,run:Array,wide:bool) -> Dictionary:
	_landscape(state.plots,wide)
	var inbound:=_approach(run[0],run[1])
	if inbound.is_empty():return {}
	var outbound:=_approach(run.back(),run[-2])
	if outbound.is_empty():return {}
	outbound.reverse()
	var approach:=[origin]
	approach.append_array(inbound)
	outbound.append(origin)
	var drive:={"approach":_compact(approach),"rows":_compact(run),"back":_compact(outbound)}
	var trace:=Track.new()
	trace.build(drive)
	for id:String in field.pieces:
		var feature:Dictionary=field.pieces[id]
		if feature.zone!=B.NORTH or feature.kind in SAFE or id in state.visited:continue
		if trace.touches(B.bounds(feature)):
			obstacle=id
			return {}
	drive.total=trace.length
	drive.inside=trace.leave-trace.arrive
	return drive

func plan(board:B,ids:Array,limit:=16,weights:Dictionary={},budget:=999999) -> Dictionary:
	setup(board)
	if reason!="":return C.fail(reason)
	if ids.size()<MINIMUM:return C.fail("适用田只有 %d 畦，至少要八畦。"%ids.size())
	_landscape(ids)
	_neighbors(ids)
	if not _open(tip) or not _front_clear():return C.fail("棚门前车道不足。向外保留四格宽的直路，再留出转向空地。")
	var order:=_points.keys()
	order.sort_custom(_prefer)
	var best:={}
	var longest:=0
	var failed:=0
	var partial:=[]
	for start:String in order:
		if _graph[start].is_empty():continue
		var state:={"path":[],"plots":[],"visited":{},"limit":limit,"weights":weights,"budget":budget}
		var first:Vector2i=_points[start]
		var horizontal:bool=int(field.pieces[start].turn)%2==0
		var dir:=Vector2i.RIGHT if horizontal else Vector2i.DOWN
		if _graph[start].any(func(id):return (_points[id]-first).sign()==-dir):dir=-dir
		_branch(start,first-dir,state)
		var n:int=state.plots.size()
		longest=maxi(n,longest)
		if n<MINIMUM or n<=best.get("n",0):continue
		var run:=_trim(state.path,n)
		var drive:=_arrange(state,run,false)
		if drive.is_empty():drive=_arrange(state,run,true)
		if drive.is_empty():
			failed+=1
			if partial.is_empty() and _open(tip) and _open(first):partial=main.get_id_path(tip,first,true)
			continue
		best={"ok":true,"n":n,"plots":state.plots,"taken":budget-int(state.budget),"drive":drive}
		if n>=mini(ids.size(),limit):break
	if not best.is_empty():return best
	if failed>0 and obstacle!="":return {"ok":false,"message":"转弯会碰到%s，请给车身和机具留出空地。"%C.name_of(field.pieces[obstacle].kind),"blocked":obstacle,"partial":_compact(partial)}
	if failed>0:return {"ok":false,"message":"农机开不到连片田。沿途至少要四格宽，门口和转弯处再留出空地。","partial":_compact(partial)}
	if not weights.is_empty() and budget<int(weights.values().min())*MINIMUM:
		return C.fail("仓库或种子预算不够完成八畦连片作业。")
	return C.fail("最大连片只有 %d 畦。至少要八畦同向成行，间距不超过两格，中间不设围栏。"%longest)

static func unpack(line:Array) -> PackedVector3Array:
	var points:=PackedVector3Array()
	for i in range(0,line.size()-1,2):
		points.append(Vector3(float(line[i])*.5,0.,float(line[i+1])*.5))
	return points
