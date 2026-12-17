extends "res://scripts/settlement/view/Expeditions.gd"

var guide:Node3D
var lot_grid:Node3D
var proposal:Node3D
var actor_preview:Node3D
var hidden_for_move:Node3D
var blueprint_id:=""
var _selection:Node3D
var _guide_materials:Dictionary={}
var _survey_center:=Vector2i(-999,-999)
var _paint_mode:=""
var _paint_revision:=-1
var _preview_stamp:=""
var swap_site:Node3D
var swap_model:Node3D
var _preview_asset:=""

func _tile_layer(parent:Node3D,points:Array,color:Color,dims:Vector3,outline:=false) -> void:
	if points.is_empty():return
	var base:=BoxMesh.new()
	base.size=dims
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color=color
	if color.a<1:mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test=outline
	mat.render_priority=6 if outline else 1
	base.material=mat
	var multi:=MultiMesh.new()
	multi.mesh=base
	multi.transform_format=MultiMesh.TRANSFORM_3D
	multi.instance_count=points.size()
	for i in points.size():multi.set_instance_transform(i,Transform3D(Basis.IDENTITY,points[i]))
	var node:=MultiMeshInstance3D.new()
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.multimesh=multi
	parent.add_child(node)

func highlight(ids:Array) -> void:
	if is_instance_valid(_selection):_replace(_selection)
	if ids.size()<2:return
	_selection=_group(level,"HandSelection")
	var points:=[]
	for id in ids:points.append(pos(id)+Vector3.UP*.317)
	_tile_layer(_selection,points,Color(.49,.98,.8,.426),Vector3(2.6,.064,2.49),true)

## The preview and the finished field share the same tile and fence
## transforms. The ghost never mutates the board, including when resized.
func _earth_preview(draft:Dictionary,validation:Dictionary) -> Node3D:
	var center:=_group(guide,"GroundPlan")
	var native:={}
	var poses:={}
	var offset:=Board.position(draft)
	var wet:=town.weather=="rainy" and town.minute>=360 and town.minute<1080
	# Use the very same split and orientation that will be written to the
	# board. A rotated mixed layout cannot be reconstructed from row counts.
	for id:String in validation.sites:
		var site:Dictionary=validation.sites[id]
		var layer:=Rails.layer(site,wet)
		var pose:=_placement(site)
		pose.origin-=offset
		if not layer in poses:poses[layer]=[]
		poses[layer].append(pose)
		if site.get("earth",false):native[id]=site
	for key:String in poses:_instances(center,key,poses[key])
	var rails:=[]
	var gates:=[]
	for edge:Transform3D in Rails.poses(native,town.layout,null,gates):
		rails.append(Transform3D(edge.basis,edge.origin-offset))
	_instances(center,"fence",rails)
	var parts:={}
	for gate:Dictionary in gates:
		var pose:=Rails.transform(gate)
		pose.origin-=offset
		if not gate.asset in parts:parts[gate.asset]=[]
		parts[gate.asset].append(pose)
	for art_id:String in parts:_instances(center,art_id,parts[art_id])
	return center

func _preview_model(draft:Dictionary,validation:Dictionary={}) -> void:
	var art_id:String="tile0" if draft.kind=="tile" else draft.kind
	if draft.kind=="cropland":
		if not validation.has("sites"):return
		art_id="ground/%d/%d/%d/%s"%[draft.cols,draft.rows,draft.turn,validation.pattern]
	elif draft.kind=="soil" and validation.get("site",{}).get("earth",false):art_id="field_dry"
	if is_instance_valid(actor_preview) and actor_preview.get_parent()==guide and _preview_asset==art_id:return
	if is_instance_valid(actor_preview):_replace(actor_preview)
	_preview_asset=art_id
	actor_preview=_earth_preview(draft,validation) if draft.kind=="cropland" else art.spawn(guide,art_id)
	if draft.kind=="mill":art.add_blades(actor_preview)
	for part:GeometryInstance3D in actor_preview.find_children("*","GeometryInstance3D",true,false):
		part.transparency=.0
		part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func begin_plan(id:String,draft:Dictionary) -> void:
	cancel_plan()
	blueprint_id=id
	if draft.zone!=zone:switch_zone(draft.zone)
	guide=_group(level,"Survey")
	lot_grid=_group(guide,"Grid")
	proposal=_group(guide,"Foundation")
	actor_preview=null
	_preview_model(draft)
	hidden_for_move=sites.get(id,_bed_nodes.get(id))
	if is_instance_valid(hidden_for_move):hidden_for_move.hide()
	if id=="pier" and is_instance_valid(boat):boat.hide()
	if id=="shed" and is_instance_valid(vehicle):vehicle.hide()
	_aim_pitch=1.076
	_aim_yaw=-.074
	var size:=maxf(11.43,Board.footprint(draft).y*.71+4.4) if draft.kind=="cropland" else 11.43
	if draft.kind=="cropland":focus(Board.position(draft)-Vector3.RIGHT*size*.08,size)
	else:focus(Board.position(draft)+Vector3(1.32,0,0),11.43)
	_survey_center=Vector2i(-999,-999)
	_paint_mode=""
	_preview_stamp=""

func draw_plan(draft:Dictionary,validation:Dictionary,soil:bool) -> void:
	if not is_instance_valid(guide):return
	_preview_model(draft,validation)
	var stamp:=str(draft)+str(soil)+str(town.layout.revision)+str(validation.ok)+str(validation.has("taps"))
	var center:=Board.cell(_target)
	if _survey_center.distance_to(center)>3.0 or str(soil)!=_paint_mode or _paint_revision!=town.layout.revision:
		_paint_revision=town.layout.revision
		_survey_center=center
		_paint_mode=str(soil)
		_clear(lot_grid)
		var groups:={}
		var terrain_colors:={"岩基":"5D6878","实土":"AFBB73","硬土":"9B937D","含水层":"5AD7E3","水域":"3485BE","松砂":"E2AE56","软泥":"AB5A4D","界外":"AF4440"}
		for x in range(center.x-31,center.x+32):
			for y in range(center.y-26,center.y+27):
				var p:=Vector2i(x,y)
				if not town.layout.open_zone(zone,p):continue
				var ground_type:=town.layout.geology(zone,p)
				var shade:String=terrain_colors.get(ground_type,"EEFBE6") if soil else "FFFFCF"
				if soil and draft.kind in ["soil","cropland"]:
					var reason:=town.layout.tilth_issue(zone,p)
					var occupied:String=town.layout._cells[zone].get(p,"")
					if (occupied!="" and occupied!=blueprint_id) or ground_type=="水域" or town.layout.grade(zone,p)<1:shade="D66C64"
					else:shade="94DDA1" if reason=="" else "FEAA52"
				if not shade in groups:groups[shade]=[]
				var place:=Board.world(p)
				place.y=-.199 if ground_type=="水域" else .064
				groups[shade].append(place)
		for color in groups:
			_tile_layer(lot_grid,groups[color],Color(Color(color),.44 if soil else .139),Vector3(.461,.008,.461))
	if stamp==_preview_stamp:return
	_preview_stamp=stamp
	actor_preview.transform=Transform3D(Basis.IDENTITY,Board.position(draft)) if draft.kind=="cropland" else _placement(draft)
	for part:GeometryInstance3D in actor_preview.find_children("*","GeometryInstance3D",true,false):
		part.transparency=.61 if soil else (.0 if validation.ok else .285)
	_clear(proposal)
	var box:=Board.bounds(draft)
	var good:=[]
	var bad:=[]
	var portals:=[]
	var fixable:=[]
	var warnings:=[]
	for x in range(box.position.x,box.end.x):
		for z in range(box.position.y,box.end.y):
			var p:=Vector2i(x,z)
			var at:=Board.world(p)+Vector3.UP*.137
			if p in validation.get("repair",{}):fixable.append(at)
			elif p in validation.get("bad",{}):bad.append(at)
			else:good.append(at)
	if Board.has_door(draft.kind):
		for d in Board.apron(draft):portals.append(Board.world(d)+Vector3.UP*.184)
	var network:Dictionary=validation.get("network",{})
	if network.has("point"):
		var problem:=Board.world(network.point)
		warnings.append(problem+Vector3.UP*.19)
		_tile_layer(proposal,[problem+Vector3.UP*.721],Color("#FF623C"),Vector3(.089,1.1,.089),true)
		var label:=Terrace.plaque(proposal,"通行受阻",problem+Vector3.UP*1.53,.281)
		label.modulate=Color("#FFE5B9")
		label.outline_modulate=Color("#9E3023")
		label.no_depth_test=true
	var valid_ground:bool=validation.get("survey_ok",validation.ok)
	var tone:=Color("#59FDD5") if valid_ground else Color("#FFCE73")
	_tile_layer(proposal,good,Color(tone,.36 if soil else .25),Vector3(.449,.018,.449),soil)
	_tile_layer(proposal,bad,Color(.982,.164,.114,.761),Vector3(.477,.041,.477),true)
	_tile_layer(proposal,portals,Color(1.,.822,.404,.94),Vector3(.38,.1,.29),true)
	_tile_layer(proposal,fixable,Color("#F89939",.76),Vector3(.466,.036,.466),true)
	_tile_layer(proposal,warnings,Color("#F8582A",.89),Vector3(.566,.118,.566),true)
	if not fixable.is_empty():
		var bands:=[]
		for at:Vector3 in fixable:
			bands.append(at+Vector3(.119,.039,0))
			bands.append(at+Vector3(-.119,.039,0))
		_tile_layer(proposal,bands,Color("#FFEDBF",.83),Vector3(.061,.022,.434),true)
	if draft.kind=="cropland" and validation.native>1:_outline_beds(draft,box)
	if validation.get("taps",{}).get("usable",false):_trial_taps(validation.taps)
	var center3:=Board.position(draft)+Vector3.UP*.221
	var rim:=Color("#9DFFDB") if valid_ground else Color("#FF735F")
	for sign_ in [-1.,1.]:
		_tile_layer(proposal,[center3+Vector3.RIGHT*(float(sign_)*box.size.x*.25)],rim,Vector3(.052,.038,box.size.y*.5),true)
		_tile_layer(proposal,[center3+Vector3.BACK*(float(sign_)*box.size.y*.25)],rim,Vector3(box.size.x*.5,.038,.052),true)

func _outline_beds(draft:Dictionary,area:Rect2i) -> void:
	var unit:=Board.shape("soil",draft.turn)
	var center:=Board.position(draft)+Vector3.UP*.278
	var rows:=[]
	var columns:=[]
	for x in range(area.position.x+unit.x,area.end.x,unit.x):columns.append(Vector3(x*.5,center.y,center.z))
	for z in range(area.position.y+unit.y,area.end.y,unit.y):rows.append(Vector3(center.x,center.y,z*.5))
	var tone:=Color("#FFF7D6",.74)
	_tile_layer(proposal,columns,tone,Vector3(.029,.011,area.size.y*.5),true)
	_tile_layer(proposal,rows,tone,Vector3(area.size.x*.5,.011,.029),true)

func _trial_taps(spread:Dictionary) -> void:
	var heads:=[]
	for at:Vector3 in spread.ports:
		var installed:=false
		for item:Array in _sprinklers:
			if item[1].group!="glass" and Town.Water.center(item[1]).is_equal_approx(at):installed=true;break
		if not installed:heads.append(Transform3D(Basis.IDENTITY,at+Vector3.UP*.26))
	var preview:=_group(proposal,"TestSprinklers")
	_instances(preview,"spray4",heads)
	for part:GeometryInstance3D in preview.get_children():
		part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.transparency=.0
	var by_tint:={}
	for i in spread.sites.size():
		var site:Dictionary=spread.sites[i]
		var hue:="23DACB" if i in spread.covered else "FF9335"
		if hue not in by_tint:by_tint[hue]=[]
		by_tint[hue].append(Board.position(site)+Vector3.UP*.28)
	var dims:=Board.footprint(spread.sites[0])
	for hue in by_tint:_tile_layer(proposal,by_tint[hue],Color(Color(hue),.44),Vector3(dims.x*.5-.12,.022,dims.y*.5-.12))

func clear_swap() -> void:
	if is_instance_valid(swap_site):swap_site.show()
	if is_instance_valid(swap_model):_replace(swap_model)
	swap_site=null
	swap_model=null
	_preview_stamp=""

func show_swap(id:String,data:Dictionary) -> void:
	clear_swap()
	swap_site=sites.get(id,_bed_nodes.get(id))
	if is_instance_valid(swap_site):swap_site.hide()
	if data.zone!=zone:return
	swap_model=art.spawn(guide,data.kind)
	swap_model.transform=_placement(data)
	if data.kind=="mill":art.add_blades(swap_model)
	for part:MeshInstance3D in swap_model.find_children("*","MeshInstance3D",true,false):
		part.transparency=.28
		part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func cancel_plan() -> void:
	clear_swap()
	if is_instance_valid(guide):_replace(guide)
	if is_instance_valid(hidden_for_move):hidden_for_move.show()
	if is_instance_valid(boat):boat.show()
	if is_instance_valid(vehicle):vehicle.show()
	guide=null
	actor_preview=null
	hidden_for_move=null
	_daytime=-1.
	_last_time_sample=-500.
	_aim_pitch=1.04 if zone=="north" else .79
	blueprint_id=""
