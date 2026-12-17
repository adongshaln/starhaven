extends RefCounted

## The frame takes up three half-metre cells on one side, not the entire bed.
## Compute the same cells for validation, walking and collision.
const C=preload("res://scripts/settlement/Charter.gd")
const B=preload("res://scripts/settlement/SiteBoard.gd")
const Access=preload("res://scripts/settlement/AccessGrid.gd")

static func bed_cells(site:Dictionary) -> Array:
	if site.is_empty():return []
	var box:=B.bounds(site)
	var along_x:=box.size.x!=6
	var reverse:=int(site.turn)>=2
	var result:=[]
	for i in range(1,4):
		var p:=Vector2i(i,box.size.y-1 if reverse else 0) if along_x else Vector2i(box.size.x-1 if reverse else 0,i)
		result.append(box.position+p)
	return result

static func cells(board,plots:Dictionary,zone:String,extra:="") -> Array:
	var result:=[]
	var keys:=plots.keys()
	keys.sort()
	for id:String in keys:
		var site:Dictionary=board.pieces.get(id,{})
		if site.is_empty() or site.zone!=zone:continue
		var crop:String=plots[id].get("crop","")
		if id!=extra and not C.CROPS.get(crop,{}).get("trellis",false):continue
		result.append_array(bed_cells(site))
	return result

static func walk(board,zone:String,obstacles:Array) -> Access:
	if obstacles.is_empty():return board.access(zone)
	var map:=Access.new()
	map.setup(board,zone,obstacles)
	return map

static func can_sow(board,plots:Dictionary,id:String) -> bool:
	var site:Dictionary=board.pieces.get(id,{})
	if site.is_empty() or site.zone not in [B.HOME,B.NORTH]:return false
	var normal:Access=board.access(site.zone)
	var preview:=walk(board,site.zone,cells(board,plots,site.zone,id))
	if not preview.reachable(preview.root_cell):return false
	for door:Vector2i in normal.exits.values():
		if normal.reachable(door) and not preview.reachable(door):return false
	if preview.jetty!=Access.NO_BOAT and not preview.reachable(Vector2i(24,preview.jetty)):return false
	for bed:String in normal.sieves:
		var sides:PackedInt32Array=normal.sieves[bed]
		if normal._bed_reached(normal.walk,sides) and not preview._bed_reached(preview.walk,sides):return false
	return true

static func _bar(parent:Node3D,at:Vector3,size:Vector3,wood:StandardMaterial3D) -> void:
	var bar:=MeshInstance3D.new()
	var mesh:=BoxMesh.new()
	mesh.size=size
	mesh.material=wood
	bar.mesh=mesh
	bar.position=at
	parent.add_child(bar)

static func build(parent:Node,obstacles:Array) -> Node3D:
	var frames:=Node3D.new()
	frames.name="CropTrellises"
	parent.add_child(frames)
	var wood:=StandardMaterial3D.new()
	wood.albedo_color=Color("#946740")
	wood.roughness=.9
	for cell:Vector2i in obstacles:
		var body:=StaticBody3D.new()
		body.collision_layer=1
		body.collision_mask=0
		body.position=B.world(cell)
		frames.add_child(body)
		var hitbox:=CollisionShape3D.new()
		var box:=BoxShape3D.new()
		box.size=Vector3(.49,1.03,.49)
		hitbox.shape=box
		hitbox.position.y=.515
		body.add_child(hitbox)
		var along_z:=cell+Vector2i.DOWN in obstacles or cell+Vector2i.UP in obstacles
		var rail:=Vector3(.07,.065,.5) if along_z else Vector3(.5,.065,.07)
		_bar(body,Vector3.UP*.55,Vector3(.08,1.1,.08),wood)
		for h in [.39,.70,1.02]:_bar(body,Vector3.UP*h,rail,wood)
	return frames
