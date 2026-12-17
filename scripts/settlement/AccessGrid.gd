extends RefCounted

## One walkability mask for surveying, path generation and both banks.  A
## one-cell border avoids out-of-bounds branches in the flood.  The terrain
## and occupied masks are immutable between edits. Previews copy only bytes.
const C=preload("res://scripts/settlement/Charter.gd")
const FREE:=0
const WALL:=1
const VISITED:=2
const GATE:=Vector2i(1,119)
const NO_BOAT:=-300
var region:Rect2i
var origin:Vector2i
var stride:=0
var root_cell:Vector2i
var riverside:=false
var version:=-1
var terrain:=PackedByteArray()
var ground:=PackedByteArray()
var walk:=PackedByteArray()
var exits:Dictionary={}
var yards:Dictionary={}
var sieves:Dictionary={}
var jetty:=NO_BOAT
var bridge_box:=Rect2i()
var _queue:=PackedInt32Array()

func loc(p:Vector2i) -> int:
	return (p.y-origin.y)*stride+p.x-origin.x

func _paint(bytes:PackedByteArray,box:Rect2i,kind:String) -> void:
	var area:=box.intersection(region)
	var bed:=kind in ["soil","meadow"]
	for y in range(area.position.y,area.end.y):
		var idx:=loc(Vector2i(area.position.x,y))
		for x in range(area.position.x,area.end.x):
			if kind=="":bytes[idx]=terrain[idx]
			elif kind=="bridge":bytes[idx]=FREE
			elif bed:
				# A half-metre walkway runs along either side of the raised bed.
				var line:=x-box.position.x if box.size.x==6 else y-box.position.y
				bytes[idx]=FREE if line==0 or line==5 else WALL
			else:bytes[idx]=WALL
			idx+=1

func setup(b,zone:String,obstacles:Array=[]) -> void:
	riverside=zone==b.HOME
	region=b.district(zone)
	root_cell=b.gateway(zone)
	origin=region.position-Vector2i.ONE
	stride=region.size.x+2
	terrain.resize(stride*(region.size.y+2))
	_queue.resize(terrain.size())
	terrain.fill(WALL)
	if zone==b.COAST:
		b.walkable_ground(terrain,stride)
	elif riverside:
		for y in range(region.position.y,region.end.y):
			for x in range(region.position.x,region.end.x):
				if x<17 or x>23:terrain[loc(Vector2i(x,y))]=FREE
	else:
		# Tracks around uncleared parcels connect the gate to each survey post.
		# Interior access opens with the reclamation project.
		for y in range(101,region.end.y):
			var k:=loc(Vector2i(region.position.x,y))
			for j in region.size.x:terrain[k+j]=FREE
		for lot in 24:
			var open:bool=lot in b.clearings
			var corner:Vector2i=b.lot_origin(lot)
			for y in 49:
				var k:=loc(corner+Vector2i(0,y))
				for x in 36:
					if open or x<3 or x>32 or y>=34 or y<=1:terrain[k+x]=FREE
	ground=terrain.duplicate()
	exits.clear()
	yards.clear()
	sieves.clear()
	bridge_box=Rect2i()
	for id:String in b.pieces:
		var site:Dictionary=b.pieces[id]
		if site.zone!=zone:continue
		var kind:String=site.kind
		if kind in b.PASSABLE and kind!="bridge":continue
		var box:Rect2i=b.bounds(site)
		_paint(ground,box,kind)
		if kind=="bridge":bridge_box=box
		elif b.has_door(kind):
			exits[id]=b.doors(site)[0]
			yards[id]=b.apron(site)
		elif kind in ["soil","meadow"]:sieves[id]=_sides(box)
	for cell:Vector2i in obstacles:
		if region.has_point(cell):ground[loc(cell)]=WALL
	walk=ground.duplicate()
	jetty=NO_BOAT
	if riverside and bridge_box.size.x==0:jetty=_ferry(walk)
	_flood(walk)
	version=b.revision

func _sides(box:Rect2i) -> PackedInt32Array:
	var slots:=PackedInt32Array()
	for a in [0,5]:
		for b in [2,1,3,0,4]:
			var p:=box.position+(Vector2i(a,b) if box.size.x==6 else Vector2i(b,a))
			if region.has_point(p):slots.append(loc(p))
	return slots

func _ferry(bytes:PackedByteArray) -> int:
	# Only one assisted crossing. Its landings follow the open riverbank.
	for i in 36:
		var row:=floori(i*.5) if i%2==0 else -ceili(i*.5)
		var k:=loc(Vector2i(16,row))
		if bytes[k]!=FREE or bytes[k+8]!=FREE:continue
		for x in range(1,8):bytes[k+x]=FREE
		return row
	return NO_BOAT

func _flood(bytes:PackedByteArray) -> void:
	var entry:=loc(root_cell)
	if bytes[entry]!=FREE:return
	bytes[entry]=VISITED
	var first:=0
	var last:=1
	_queue[0]=entry
	# Flood horizontal runs once. Each run in an adjacent row needs one seed.
	while first<last:
		var k:=_queue[first]
		first+=1
		var left:=k
		while bytes[left-1]==FREE:
			left-=1
			bytes[left]=VISITED
		var right:=k
		while bytes[right+1]==FREE:
			right+=1
			bytes[right]=VISITED
		var top:=false
		var bottom:=false
		for idx in range(left,right+1):
			var up:=bytes[idx-stride]==FREE
			var down:=bytes[idx+stride]==FREE
			if up and not top:
				_queue[last]=idx-stride
				bytes[idx-stride]=VISITED
				last+=1
			if down and not bottom:
				_queue[last]=idx+stride
				bytes[idx+stride]=VISITED
				last+=1
			top=up
			bottom=down

func reachable(p:Vector2i) -> bool:
	return region.has_point(p) and walk[loc(p)]==VISITED

func _bed_reached(bytes:PackedByteArray,sides:PackedInt32Array) -> bool:
	for k in sides:
		if bytes[k]==VISITED:return true
	return false

func evaluate(board,id:String,data:Dictionary,zone:String) -> Dictionary:
	var bytes:=ground.duplicate()
	var bridge:=bridge_box
	var previous:Dictionary=board.pieces.get(id,{})
	if not previous.is_empty() and previous.zone==zone:
		if not previous.kind in board.PASSABLE or previous.kind=="bridge":
			_paint(bytes,board.bounds(previous),"")
			if previous.kind=="bridge":bridge=Rect2i()
	var kind:String=data.get("kind","")
	var area:=Rect2i()
	if not data.is_empty() and data.zone==zone:
		area=board.bounds(data)
		if kind=="bridge":
			bridge=area
			_paint(bytes,area,kind)
		elif kind not in board.PASSABLE:_paint(bytes,area,kind)
	var link:="祭坛" if riverside else ("栈桥" if zone==board.COAST else "南门")
	if bytes[loc(root_cell)]!=FREE:
		return {"message":"请为%s留出落脚处。"%link,"point":root_cell}
	for other:String in yards:
		if other==id:continue
		for p:Vector2i in yards[other]:
			if area.has_point(p) and kind not in board.PASSABLE:
				return {"message":"会挡住%s的门前空地。"%C.name_of(board.pieces[other].kind),"point":p}
			if data.is_empty():
				var on_site:String=board._cells[zone].get(p,"")
				if not region.has_point(p) or bytes[loc(p)]!=FREE or (on_site!="" and board.pieces[on_site].kind not in board.PASSABLE):
					return {"message":"会挡住%s的门前空地。"%C.name_of(board.pieces[other].kind),"point":p}
	if board.has_door(kind):
		for p:Vector2i in board.apron(data):
			if not region.has_point(p) or bytes[loc(p)]!=FREE or (area.has_point(p) and kind!="bridge"):
				return {"message":"入口或装卸区被挡，请转向或留出门前空地。","point":p}
			var next_to:String=board._cells[zone].get(p,"")
			if next_to!="" and next_to!=id and board.pieces[next_to].kind in ["soil","meadow"]:
				return {"message":"门前空地与田埂重叠。","point":p}
	var landing:=NO_BOAT
	if riverside and not bridge.has_area():
		landing=_ferry(bytes)
		if landing==NO_BOAT:return {"message":"河岸没有位置停靠渡筏，请留出两岸的落脚点。"}
	_flood(bytes)
	if bridge.has_area():
		for side in [bridge.position.x-1,bridge.end.x]:
			var p:=Vector2i(side,bridge.position.y+2)
			if not region.has_point(p) or bytes[loc(p)]!=VISITED:
				return {"message":"请为桥头留出一条能走通的路。","point":p}
	elif riverside and bytes[loc(Vector2i(24,landing))]!=VISITED:
		return {"message":"临时渡筏无法到达东岸。","point":Vector2i(16,landing)}
	if board.has_door(kind):
		var door:Vector2i=board.doors(data)[0]
		if bytes[loc(door)]!=VISITED:return {"message":"入口没有通向%s的路线。"%link,"point":door}
	if kind in ["soil","meadow"] and not _bed_reached(bytes,_sides(area)):
		return {"message":"没有从%s通往这块田埂的路。"%link,"point":area.position}
	for other:String in exits:
		if other==id:continue
		var exit_cell:Vector2i=exits[other]
		if not region.has_point(exit_cell) or bytes[loc(exit_cell)]!=VISITED:
			return {"message":"会切断%s通往%s的路。"%[C.name_of(board.pieces[other].kind),link],"point":exit_cell,"blocked":other}
	for other:String in sieves:
		if other!=id and not _bed_reached(bytes,sieves[other]):
			return {"message":"会封住一块田的最后一条田埂。","point":board.bounds(board.pieces[other]).position,"blocked":other}
	for delta in board.DIR:
		if bytes[loc(root_cell+delta)]==VISITED:return {"message":"","ferry":landing}
	return {"message":"不能封死%s的出入口。"%link,"point":root_cell}
