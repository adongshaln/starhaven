extends RefCounted

## Half-metre fence modules sit inside the surveyed boundary. The access
## strips on a bed stay walkable via gates. Nothing is added to decor stock.
const B=preload("res://scripts/settlement/SiteBoard.gd")
const Fields=preload("res://scripts/settlement/Cropland.gd")
const Soil=preload("res://scripts/settlement/SoilLedger.gd")
const LIFT:=.166

static func layer(site:Dictionary,wet:bool) -> String:
	if site.get("earth",false):return "field_wet" if wet else "field_dry"
	return "watered" if wet else "soil"

static func _gate(openings:Array,cell:Vector2i,edge:Vector2i,n:int,lane,main:bool) -> void:
	var axis:=Vector2i.RIGHT if edge.y else Vector2i.DOWN
	var center:=B.world(cell)+Vector3(axis.x,0.,axis.y)*.25*(n-1)+Vector3(edge.x,0.,edge.y)*.176+Vector3.UP*LIFT
	var yaw:=atan2(float(edge.x),float(edge.y))
	var area:=Rect2i(cell,Vector2i.ONE+axis*(n-1))
	var across:bool=lane!=null and lane.touches(area)
	var span:=n*.5
	# Long irrigation channels have two half-gates hinged at opposite posts.
	var leaves:=2 if n>2 else 1
	var width:=span/leaves
	var facing:=Basis(Vector3.UP,yaw)
	for i in leaves:
		var sign_:float=1. if i==0 else -1.
		var hinge:=center-facing.x*.5*span*sign_
		openings.append({"center":center,"asset":"field_gate" if main and n>1 else "field_hurdle",
			"hinge":hinge,"yaw":yaw,"side":sign_,"width":width,"span":span,"vehicle":across,"amount":0.,"open":false})

static func transform(gate:Dictionary) -> Transform3D:
	var ratio:=float(gate.amount)
	var smooth:=ratio*ratio*(3.-2.*ratio)
	var angle:=float(gate.yaw)+signf(gate.side)*1.46*smooth
	var basis:=Basis(Vector3.UP,angle)
	var place:Vector3=gate.hinge+basis.x*float(gate.side)*float(gate.width)*.5
	if gate.vehicle:
		# The access span retracts below the tyre track during a machine pass.
		basis=Basis(Vector3.UP,gate.yaw)
		place=gate.hinge+basis.x*float(gate.side)*float(gate.width)*.5-Vector3.UP*smooth
	basis.x*=float(gate.width)
	if gate.side<0:basis=basis.rotated(Vector3.UP,PI)
	return Transform3D(basis,place)

static func _touches_other(sites:Dictionary,graph:Dictionary,id:String,axis:Vector2i,edge:Vector2i) -> bool:
	if not graph[id].has(axis):return false
	var adjacent:String=graph[id][axis]
	if graph[adjacent].has(edge):return false
	return B.bounds(sites[adjacent]).size==B.bounds(sites[id]).size

static func poses(sites:Dictionary,board=null,lane=null,openings:Array=[]) -> Array:
	var graph:=Fields.neighbors(sites)
	var placed:=[]
	for id:String in sites:
		var site:Dictionary=sites[id]
		var area:=B.bounds(site)
		for edge:Vector2i in B.DIR:
			if graph[id].has(edge):continue
			var along_x:=edge.y!=0
			var count:=area.size.x if along_x else area.size.y
			var gates:=count==6
			var axis:=Vector2i.RIGHT if along_x else Vector2i.DOWN
			var origin:=area.position
			if edge.x>0:origin.x=area.end.x-1
			if edge.y>0:origin.y=area.end.y-1
			var facing:=Basis(Vector3.UP,0. if along_x else -PI*.5)
			var has_next:=_touches_other(sites,graph,id,axis,edge)
			var gap:=0
			if has_next:
				var next:=B.bounds(sites[graph[id][axis]])
				gap=next.position.x-area.end.x if along_x else next.position.y-area.end.y
				if board!=null:
					for j in gap:
						var p:=origin+axis*(count+j)
						if board.item_at(site.zone,p)!="":has_next=false;gap=0;break
			for k in count:
				var cell:=origin+axis*k
				if board!=null:
					var neighbor:String=board.item_at(site.zone,cell+edge)
					if neighbor!="" and board.pieces[neighbor].kind=="fence":continue
				if gates and k==0:
					if not _touches_other(sites,graph,id,-axis,edge):_gate(openings,cell,edge,1,lane,false)
					continue
				if gates and k==count-1:
					_gate(openings,cell,edge,2+gap if has_next else 1,lane,true)
					continue
				if lane!=null and lane.touches(Rect2i(cell,Vector2i.ONE)):
					_gate(openings,cell,edge,1,lane,false)
					continue
				var center:=B.world(cell)+Vector3(edge.x,0.,edge.y)*.176+Vector3.UP*LIFT
				placed.append(Transform3D(facing,center))
			if not gates and gap>0:_gate(openings,origin+axis*count,edge,gap,lane,false)
	return placed

static func town_rails(t,zone:String,openings:Array=[],projection=null) -> Array:
	var groups:={}
	for id:String in t.layout.pieces:
		var site:Dictionary=t.layout.pieces[id]
		if not site.get("earth",false) or site.zone!=zone:continue
		var group:=Soil.region(site)
		if not groups.has(group):groups[group]={}
		groups[group][id]=site
	var result:=[]
	var lane=projection
	if lane==null and zone==B.NORTH and not t.vehicle_order().is_empty():lane=t.driving_path()
	for group:Dictionary in groups.values():result.append_array(poses(group,t.layout,lane,openings))
	return result
