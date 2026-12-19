extends "res://scripts/settlement/view/RiverScene.gd"

const Profiles=preload("res://scripts/settlement/StudentRegistry.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const Board=preload("res://scripts/settlement/SiteBoard.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const Art=preload("res://scripts/settlement/view/SeasonModels.gd")
const Terrace=preload("res://scripts/settlement/view/Terrace.gd")
var display:=preload("res://scripts/settlement/view/VisualPrefs.gd").new()
var grove:=preload("res://scripts/settlement/view/OrchardView.gd").new()
var north:=Terrace.new()
var lanes:=preload("res://scripts/settlement/view/WalkMesh.gd").new()
const FarmActor=preload("res://scripts/settlement/view/FarmActor.gd")
var events:=preload("res://scripts/settlement/view/Footfall.gd").new()
const InvitationStand=preload("res://scripts/settlement/view/InvitationStand.gd")
var invitation_stand:InvitationStand
var daily_rounds:=preload("res://scripts/settlement/view/Rounds.gd").new()
const TOWN_CENTER:=Vector3(.75,0,0)
const Rails=preload("res://scripts/settlement/view/FarmRails.gd")
const BATCHABLE:=["tile","fence","tuft","sprig"]
var town:Town
var art:=Art.new()
var zone:="home"
var level:Node3D
var terrain:Node3D
var structures:Node3D
var gear:Node3D
var decor:Node3D
var stage:Node3D
var boat:Node3D
var vehicle:Node3D
const Crossing=preload("res://scripts/settlement/view/Crossing.gd")
var crossing:Crossing
var farm_gates:=preload("res://scripts/settlement/view/FarmGates.gd").new()
var machine:=preload("res://scripts/settlement/view/MachineRun.gd").new()
var _daytime:=-1.0
var _story_weather:=""
const FieldLight=preload("res://scripts/settlement/view/FieldLight.gd")
var skylight:DirectionalLight3D
var portrait_sun:DirectionalLight3D
var _covered:Dictionary={}
var _batch_models:Dictionary={}
var interior:=false
var _resting:Dictionary={}
var _wardrobe:Node3D
var _bed_nodes:Dictionary={}
var _bed_keys:Dictionary={}
var _all_lights:Array=[]
var _clocks:Array=[]
var _campus:Array=[]
var _signals:Array=[]
const Trellis=preload("res://scripts/settlement/Trellis.gd")
var _walk_map:RefCounted
var _trellis_cells:Array=[]
var _trellis_root:Node3D
var _field_rev:=-1
var _sprinklers:Array=[]
var _boat_base:=Vector3.ZERO
var _layout_version:=-1
var _season:=-1
var goal_pin
var _last_gear:=""
var _active_lane:=""
var _lane_signs:Node3D
var _pools:Array=[]
var _spotlights:Array=[]
var _animation_load:=false
var _extra:Dictionary={}
var _overlays:Dictionary={}
var _north_pos:=Vector3(-28,0,42.)
var _camera_bookmarks:Dictionary={}
var _map_turn:=0.0
var _aim_pitch:=.785
var _aim_yaw:=-.16
var _mode:="town"
var _special:Node3D
var _actor_phase:=""
var _actor_idle:=0.0
var _water_time:=0.0
var _sprayed:={}
var _spraying_day:=-1
var _stage_active:=false
var ready_for_click:=false
var _suspended:=false
var last_beat:=""

func _group(parent:Node,group_name:String) -> Node3D:
	var node:=Node3D.new()
	node.name=group_name
	parent.add_child(node)
	return node

func _clear(node:Node) -> void:
	if is_instance_valid(node):
		for child in node.get_children():
			node.remove_child(child)
			child.queue_free()

var streaming:=false
func setup(engine:Sim,env:Environment,initial:="home",destination:="",defer_students:=false) -> void:
	name="StarhavenSeasons"
	sim=engine
	town=engine.township
	daily_rounds.setup(self)
	events.setup(self)
	models=art
	camera=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.environment=env.duplicate() if env!=null else Environment.new()
	camera.environment.background_mode=Environment.BG_COLOR
	camera.environment.glow_enabled=true
	camera.environment.ssao_enabled=true
	camera.near=.1
	camera.far=60.
	add_child(camera)
	camera.make_current()
	region=NavigationRegion3D.new()
	add_child(region)
	sun=DirectionalLight3D.new()
	sun.shadow_enabled=true
	sun.shadow_bias=.012
	sun.shadow_normal_bias=.372
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1=.604
	sun.directional_shadow_blend_splits=true
	sun.directional_shadow_max_distance=60.
	sun.sky_mode=DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	sun.light_cull_mask=3
	add_child(sun)
	portrait_sun=DirectionalLight3D.new()
	portrait_sun.name="WarmKey"
	portrait_sun.light_cull_mask=2
	portrait_sun.sky_mode=DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	portrait_sun.light_specular=.03
	add_child(portrait_sun)
	skylight=FieldLight.sky_lamp()
	add_child(skylight)
	spill=LightCycle.make_spill_material()
	_make_weather()
	_make_marker()
	_wardrobe=_group(self,"WaitingRoom")
	_wardrobe.hide()
	_wardrobe.process_mode=Node.PROCESS_MODE_DISABLED
	stage=_group(self,"Scene")
	town.changed.connect(_on_settled)
	streaming=defer_students
	switch_zone(initial,destination)
	display.read_from()
	display.apply(self)
	get_viewport().size_changed.connect(_resized)
	ready_for_click=true
	var shelf:=get_node_or_null("/root/ResidentShelf")
	if shelf!=null:shelf.warm(sim.profiles)

func _resized() -> void:
	if is_visible_in_tree():display.resize(get_viewport())

func switch_zone(next:String,target:="",smooth:=false) -> void:
	farm_gates.clear()
	events.reset_sprays()
	_water_time=0.0
	events.clear()
	if is_instance_valid(level):
		_camera_bookmarks[zone]=[_target,_zoom,_aim_yaw,_aim_pitch]
		for who:String in students:_park(who)
		_replace(level)
	zone=next
	interior=false
	invitation_stand=null
	sites.clear()
	_active_lane=""
	_lane_signs=null
	students.clear()
	crossing=null
	_wander_timers.clear()
	_site_bounds.clear()
	_bed_keys.clear()
	_bed_nodes.clear()
	_all_lights.clear()
	_clocks.clear()
	_campus.clear()
	_signals.clear()
	_extra.clear()
	_spotlights.clear()
	_last_gear=""
	_layout_version=-1
	_field_rev=-1
	_last_time_sample=-500
	_actor_phase=""
	gem=null
	boat=null
	ring=null
	aura=null
	blades=null
	vehicle=null
	_dust.visible=zone=="home"
	_marker.hide()
	_spot.hide()
	level=_group(self,"Area_"+zone)
	terrain=_group(level,"Landscape")
	structures=_group(level,"Landmarks")
	decor=_group(level,"Pathways")
	gear=_group(level,"Irrigation")
	if zone=="home":
		art.spawn(terrain,"riverside")
		_make_river()
		get_child(-1).reparent(terrain,false)
		_dust.position=TOWN_CENTER+Vector3.UP*.82
	elif zone=="north":
		_load_north()
	else:
		_load_remote()
	update_layout()
	if not streaming and zone in ["north","home"]:_spawn_roster()
	overview()
	if _camera_bookmarks.has(zone) and zone in ["home","north"]:
		var snap:Array=_camera_bookmarks[zone]
		_target=snap[0]
		_zoom=snap[1]
		_aim_yaw=snap[2]
		_aim_pitch=snap[3]
	if target!="" and zone in ["home","north"]:focus_id(target)
	if not smooth:snap_camera()
	_update_light()

func _load_north() -> void:
	north.create(self)

func _load_remote() -> void:
	pass

func _actor(parent:Node,id:String,at:Vector3,height:=1.27) -> ChibiAgent:
	var agent:=FarmActor.new()
	agent.art=art
	agent.agent_id=id
	# Visiting the catalog must never add residents or change relationships.
	if sim.profiles.has(id):
		agent.character_profile=sim.profiles[id].duplicate()
	else:
		agent.character_profile=Profiles.build_profile(id)
	agent.character_profile.target_body_height=height
	agent.position=at
	agent.rotation.y=-.08
	agent.walk_pace_scale=.76
	parent.add_child(agent)
	agent.set_bubble("")
	if is_instance_valid(agent.foot_contact_shadow):
		agent.foot_contact_shadow.scale=Vector3(2.32,1.,1.97)*height/1.69
		agent.foot_contact_shadow.material_override.albedo_color=Color(.146,.105,.043,.61)
	for surface:MeshInstance3D in agent.model_instance.find_children("*","MeshInstance3D",true,false):
		surface.layers=2
		for i in surface.mesh.get_surface_count():
			var tint:=surface.get_surface_override_material(i) as StandardMaterial3D
			if tint==null or surface.name.to_lower().contains("halo"):continue
			tint.diffuse_mode=BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
			tint.roughness=.88
			tint.emission_energy_multiplier*=.83
	return agent

func _park(who:String) -> void:
	var actor:FarmActor=students[who]
	actor.break_for_next()
	actor.set_umbrella_active(false,actor.character_profile.accent_color)
	actor.set_bubble("","normal")
	actor.position_token=""
	actor.keyphrase=""
	actor.crossing=null
	actor.collision_layer=0
	actor.collision_mask=0
	actor.hide()
	actor.reparent(_wardrobe,false)
	_resting[who]=actor

func _returning(who:String,at:Vector3) -> FarmActor:
	if not who in _resting:return _actor(level,who,at)
	var actor:FarmActor=_resting[who]
	_resting.erase(who)
	actor.position=at
	actor.rotation=Vector3(0,-.08,0)
	actor.collision_layer=actor.RESIDENT_COLLISION_LAYER
	actor.collision_mask=actor.PLACEMENT_COLLISION_MASK
	actor.reparent(level,false)
	actor.task_turn=0
	actor.next_wander=0.
	actor.set_idle()
	actor.show()
	return actor

func _spawn_roster() -> void:
	var people:=daily_rounds.roster()
	for id:String in students.keys():
		if id not in people:
			_park(id)
			students.erase(id)
			_wander_timers.erase(id)
	for id:String in people:
		if id not in students:_join(id,people.find(id))

func _join(id:String,index:int) -> void:
	var start:Vector3=_start_of(id,index)
	var student:=_returning(id,start)
	student.crossing=crossing
	students[id]=student
	_wander_timers[id]=1.9+1.84*index
	student.set_umbrella_active(town.weather=="rainy",student.character_profile.accent_color)

## Only the covered arrival uses this path. Gameplay and forecasts never
## observe a partially built roster. Decode each visitor just before joining
## so that the bounded preview cache also works for large older towns.
func finish_arrival() -> void:
	if not streaming:return
	var shelf:=get_node("/root/ResidentShelf")
	var people:=daily_rounds.roster()
	for i in people.size():
		await get_tree().process_frame
		var id:String=people[i]
		if id in students:continue
		if sim.profiles.has(id):
			var path:String=sim.profiles[id].glb_path
			while not shelf.preview_ready(path):await get_tree().process_frame
		_join(id,i)
	streaming=false

func _start_of(id:String,index:int) -> Vector3:
	var spot:Vector3=[Vector3(-4.52,0,-2.16),Vector3(-1.94,0,2.89),
		Vector3(3.46,0,.36),Vector3(.52,0,4.474)][index%4]
	if index>=4:spot=Vector3(3.5+(index%5)*.84,0,-2.65+.68*floori(index/5.0))
	if zone=="north":
		var o:=town.staff.active_job(id)
		var site:=daily_rounds.site_for(o)
		if o.get("job","rest")=="rest":site=town.city.site_for(town,id)
		if o.get("job","")=="seminar" and site in town.layout.pieces:spot=daily_rounds.station_front(site,0)
		elif site in town.layout.pieces:spot=daily_rounds._door(site,index)
		elif not o.get("plots",[]).is_empty():spot=pos(o.plots[0])+Vector3.BACK*1.51
		else:spot=Vector3(1.3*index,0,53.)
	return path_point(spot)

func pos(id:String) -> Vector3:
	if id in students:return students[id].position
	if id in _extra:return _extra[id]
	if id in town.layout.pieces:return Board.position(town.layout.pieces[id])
	if id.begins_with("glass"):return pos("glasshouse")
	if id.begins_with("lot/") or id.begins_with("field:"):
		return Board.world(Board.lot_origin(int(id.substr(4 if id.begins_with("lot/") else 6)))+Vector2i(17,22))
	return Vector3.ZERO

func content_zone(id:String) -> String:
	if id in town.layout.pieces:return town.layout.pieces[id].zone
	if id.begins_with("glass"):return content_zone("glasshouse")
	if id.begins_with("lot/") or id.begins_with("field:"):return "north"
	return "home"

func _placement(data:Dictionary) -> Transform3D:
	var basis:=Basis(Vector3.UP,-float(data.turn)*PI*.5)
	return Transform3D(basis,Board.position(data)+Board.offset(data))

func _make_piece(id:String,data:Dictionary,groups:Dictionary) -> void:
	var kind:String=data.kind
	var transform3:=_placement(data)
	if kind in C.TREES:
		grove.register(self,id,transform3)
		return
	if kind in BATCHABLE:
		var variant:=kind
		if kind=="tile":
			var h:=hash(id+"%d"%data.y)
			variant+="%d"%posmod(h,4)
			transform3.basis=Basis(Vector3.UP,float((h>>3)%4)*PI*.5)
		if variant not in groups:groups[variant]=[]
		groups[variant].append(transform3)
		return
	if kind in ["soil","meadow"]:
		var root:=_group(structures,"Bed_"+id)
		root.transform=transform3
		_bed_nodes[id]=root
		return
	var asset:="foundation" if id in town.projects else kind
	var node:=art.spawn(structures,asset)
	node.transform=transform3
	sites[id]=node
	if asset=="foundation":
		var spec:=Board.profile(kind)
		node.scale=Vector3(maxf(.57,float(spec.w)*.205),1,maxf(.52,float(spec.h)*.201))
	elif kind=="altar":
		gem=art.spawn(node,"heartstone",Vector3.UP*2.39)
		ring=art.spawn(node,"corona",gem.position)
		aura=_illuminate(node,Vector3.UP*2.1,Color("#68ffec"),3.8,.71,false)
	elif kind=="mill":blades=art.add_blades(node)
	elif kind=="lantern":
		_illuminate(node,Vector3.UP*1.95,Color("#ffd395"),5.26,.87)
		LightCycle.pool(node,spill,Vector3.UP*.115,Vector2(4.35,4.35))
	elif kind=="firefly_lamp":
		_illuminate(node,Vector3.UP*1.694,Color("#FDDC80"),4.762,.852)
		LightCycle.pool(node,spill,Vector3.UP*.112,Vector2(3.7,3.7))
	elif kind in ["guest_board","tea_corner","study_desk","quay_crane"]:
		_illuminate(node,Vector3(.4,1.26,.21),Color("#FFCA85"),3.26,.607)
	elif kind=="market_hall":
		_clocks.append(node.get_node("MarketClock"))
		for side in [-1,1]:_illuminate(node,Vector3(.894*side,1.789,1.061),Color("#FFCA70"),3.86,.832)
	elif kind=="fruit_house":
		var copper:=preload("res://scripts/settlement/view/Kettle.gd").new()
		copper.build(self,node)
	elif kind=="island_light":
		var lantern:=preload("res://scripts/settlement/view/HarborLight.gd").new()
		lantern.build(node)
		_signals.append(lantern)
		_illuminate(node,Vector3(.0,3.399,.026),Color("#FFE5A7"),5.56,1.434)
		_illuminate(node,Vector3(.0,1.147,.825),Color("#FFC078"),3.904,.747)
		LightCycle.pool(node,spill,Vector3.UP*.115,Vector2(5.392,5.392))
	elif kind=="four_winds":
		_clocks.append(node.get_node("FlowerClock"))
		for x in [-.62,.62]:_illuminate(node,Vector3(x,2.07,-.22),Color("#FBB259"),2.91,.877)
	elif kind=="frost_globe":_illuminate(node,Vector3(.0,1.17,.177),Color("#8CF9FF"),2.614,.984)
	elif kind=="six_paths":_illuminate(node,Vector3(0,2.16,.134),Color("#FFCA6E"),3.18,.791)
	elif kind=="boat_beacon":_illuminate(node,Vector3(.0,.71,.028),Color("#FFAB49"),2.7,1.31)
	elif kind=="bridge":
		for x in [-2.48,0.,2.48]:
			for z in [-1.12,1.12]:
				_illuminate(node,Vector3(x,1.39 if x==0.0 else 1.20,z),Color("#ffd276"),2.79,.64)
	elif kind=="fire":
		_illuminate(node,Vector3.UP*.821,Color("#ff9129"),3.2,1.25,true,.46)
	elif kind=="camp":
		_illuminate(node,Vector3(.6,.85,1.19),Color("#ffa550"),3.93,1.23)
	if asset in Art.Campus.PARTS:
		var motion:Art.Campus=node.get_node("StationMotion")
		_campus.append(motion)
		motion.connect_lights(self)
	if (kind in C.PROJECTS or kind in C.BLOCKS) and asset!="foundation":
		if kind=="smeltery":
			_illuminate(node,Vector3(1.03,.923,1.44),Color("#ff6931"),2.68,1.29,true,.64)
		if kind=="pier":_illuminate(node,Vector3(-1.06,2.63,-.79),Color("#ffdd8d"),5.66,1.33)
		var depth:=Board.shape(kind).y*.233
		var amount:=.88 if kind!="compost" else .35
		_illuminate(node,Vector3(0,1.52,depth+.19),Color("#ffd497"),4.35,amount)
		LightCycle.pool(node,spill,Vector3(0,.105,depth),Vector2(4.,3.1))
	_site_bounds[id]=Models.bounds(node).grow(.036)
	if id==_pending_build:
		node.scale=Vector3.ONE*.44
		node.create_tween().tween_property(node,"scale",Vector3.ONE,.56).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_confetti(node.position+Vector3.UP*1.59)
		_pending_build=""

func _prototype(parent:Node,asset:String) -> Array:
	# Shared across zone switches, including the local transforms from the GLB.
	# Material resources still receive the season and lamp uniforms each tick.
	if asset in _batch_models:return _batch_models[asset]
	var demo:=art.spawn(parent,asset)
	var parts:=[]
	for piece:MeshInstance3D in demo.find_children("*","MeshInstance3D",true,false):
		var model:Mesh=piece.mesh.duplicate()
		for index in model.get_surface_count():model.surface_set_material(index,piece.get_active_material(index))
		parts.append([model,demo.global_transform.affine_inverse()*piece.global_transform])
	_replace(demo)
	_batch_models[asset]=parts
	return parts

func _instances(parent:Node,asset:String,poses:Array) -> void:
	if poses.is_empty():return
	for part:Array in _prototype(parent,asset):
		var local:Transform3D=part[1]
		var multimesh:=MultiMesh.new()
		multimesh.mesh=part[0]
		multimesh.transform_format=MultiMesh.TRANSFORM_3D
		multimesh.instance_count=poses.size()
		for i in poses.size():multimesh.set_instance_transform(i,poses[i]*local)
		var out:=MultiMeshInstance3D.new()
		out.multimesh=multimesh
		if asset in Terrace.Wayside.PLANTS:out.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.name=asset+"s"
		out.set_meta("source_asset",asset)
		parent.add_child(out)

func _foliage(groups:Dictionary) -> void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=24233
	for i in 420:
		var v:=Vector3(rng.randf_range(-12.1,21.4),0,rng.randf_range(-8.85,9.93))
		if v.x>8.02 and v.x<12.39:continue
		if town.layout.item_at(zone,Board.cell(v))!="":continue
		if v.distance_to(TOWN_CENTER)<2.41:continue
		var kind:="sprig" if i%5==0 else "tuft"
		if kind not in groups:groups[kind]=[]
		var s:=rng.randf_range(.61,1.09)
		groups[kind].append(Transform3D(Basis(Vector3.UP,rng.randf_range(-PI,PI)).scaled(Vector3.ONE*s),v))

func _illuminate(parent:Node,at:Vector3,color:Color,reach:float,energy:float,animate:=true,base:=0.0) -> OmniLight3D:
	var lamp:=OmniLight3D.new()
	lamp.light_color=color
	lamp.light_cull_mask=3
	lamp.position=at
	lamp.omni_range=reach
	lamp.omni_attenuation=.83
	lamp.light_energy=0.0
	parent.add_child(lamp)
	if animate:_all_lights.append([lamp,energy,base])
	return lamp

func _draw_layout() -> void:
	grove.reset()
	_clear(structures)
	_trellis_root=null
	_trellis_cells.clear()
	_clear(decor)
	invitation_stand=null
	sites.clear()
	_site_bounds.clear()
	_all_lights.clear()
	_clocks.clear()
	_campus.clear()
	_signals.clear()
	_bed_nodes.clear()
	_bed_keys.clear()
	_last_time_sample=-500.
	_last_gear=""
	_field_rev=-1
	_layout_version=town.layout.revision
	blades=null
	var groups:={}
	for id:String in town.layout.pieces:
		var data:Dictionary=town.layout.pieces[id]
		if data.zone!=zone:continue
		_make_piece(id,data,groups)
	var place:=town.club.room(town)
	var host:="hall" if place=="camp" else place
	if host!="" and host in sites:
		invitation_stand=InvitationStand.new()
		invitation_stand.attach(self,host)
		daily_rounds.turn_timer=.0
	grove.update(self)
	crossing=null
	if zone=="home":
		_foliage(groups)
		Terrace.Wayside.garden(groups,town.layout)
		crossing=Crossing.new()
		crossing.create(self)
	elif zone=="north":_roadside()
	for key in groups:_instances(decor,key,groups[key])
	_rebuild_navigation()

func _roadside(ghost_route=null) -> void:
	if zone!="north":return
	if is_instance_valid(_lane_signs) and _lane_signs.is_inside_tree():_replace(_lane_signs)
	_lane_signs=_group(decor,"Roadside")
	north.fields(self,ghost_route)
	if is_instance_valid(farm_gates.container) and (ghost_route!=null or farm_gates.preview):
		var perimeter:=farm_gates.container
		_clear(perimeter)
		farm_gates.build(self,perimeter,ghost_route)

func _harvester_effect(id:String,job:String) -> void:
	if not id in _bed_nodes or not id in town.farm.plots:return
	var parent:Node3D=_bed_nodes[id]
	var p:Dictionary=town.farm.plots[id]
	_clear(parent)
	art.spawn(parent,Rails.layer(town.layout.pieces[id],p.wet or p.prewater))
	art.spawn(parent,"cut_rows" if job=="reap" else "seeded_rows",Vector3.UP*.251)
	_bed_keys[id]=job+"/working"

func _draw_crops() -> void:
	_field_rev=town.farm.rev
	for id:String in _bed_nodes:
		if not town.farm.plots.has(id):continue
		var data:Dictionary=town.farm.plots[id]
		var step:=town.farm.stage(id)
		var wet:bool=data.wet or data.prewater
		var key:="%s/%d/%s"%[data.crop,step,wet]
		if _bed_keys.get(id,"")==key:continue
		if id in machine.completed and is_instance_valid(vehicle) and vehicle==machine.vehicle and not town.vehicle_order().is_empty():
			if _bed_keys.get(id,"").ends_with("/working"):continue
		var prior:bool=id in _bed_keys
		_bed_keys[id]=key
		var bed:Node3D=_bed_nodes[id]
		_clear(bed)
		if step==-2:
			art.spawn(bed,"meadow")
			continue
		art.spawn(bed,Rails.layer(town.layout.pieces[id],wet))
		if step<0:continue
		var crop_id:String="sprout" if step<2 else data.crop+("_young" if step==2 else "")
		var plant:=art.spawn(bed,crop_id,Vector3.UP*.25)
		if step==0:plant.scale=Vector3.ONE*.93;plant.scale.y=.47
		if step==3 and (zone=="home" or _bed_nodes.size()<65):
			var effect:=_particles(10,Vector3(1.057,.21,.892),Vector3.ZERO,Vector3.UP*.34,1.53,Color("#ffe191"),.084)
			effect.reparent(bed,false)
			effect.position=Vector3.UP*1.01
		if prior:
			var size:=plant.scale
			plant.scale.y*=.59
			plant.create_tween().tween_property(plant,"scale",size,.38)

	_sync_trellises()

func _sync_trellises() -> void:
	var cells:=Trellis.cells(town.layout,town.farm.plots,zone)
	if cells==_trellis_cells:return
	_trellis_cells=cells
	if is_instance_valid(_trellis_root):_replace(_trellis_root)
	_trellis_root=Trellis.build(structures,cells) if not cells.is_empty() else null
	_rebuild_navigation()

func _draw_tools() -> void:
	events.reset_sprays()
	_clear(gear)
	var perimeter:=_group(gear,"FieldPerimeter")
	farm_gates.build(self,perimeter)
	_sprinklers.clear()
	vehicle=null
	boat=null
	if town.active("pier") and sites.has("pier") and not town.sea.trip.get("at_sea",false):
		var pier:Node3D=sites.pier
		boat=art.spawn(gear,"boat",pier.transform*Vector3(.16,-.19,2.491),.71)
		boat.rotation.y=pier.rotation.y+PI*.5
		_boat_base=boat.position
	var driver:=town.vehicle_order()
	if town.tractor and town.active("shed"):
		if not driver.get("plots",[]).is_empty() and driver.plots[0] in _bed_nodes:
			vehicle=machine.build(self,driver,gear)
		elif sites.has("shed"):
			var shed:Node3D=sites.shed
			vehicle=art.spawn(gear,"tractor",shed.transform*Vector3(-.68,.12,.754),.829)
			vehicle.rotation.y=shed.rotation.y
	for u:Dictionary in town.farm.sprinklers:
		if u.get("stored",false):continue
		if u.group=="glass":
			if not sites.has("glasshouse") or not town.active("glasshouse"):continue
			var data:Dictionary=town.layout.pieces.glasshouse
			var controller:=art.spawn(gear,u.type,_placement(data)*Vector3(-1.362,0,1.593),.826)
			_sprinklers.append([controller,u])
			continue
		if zone!=("home" if Board.local_group(u.group) else "north"):continue
		var center:=Town.Water.center(u)
		var under:=town.layout.item_at(zone,Board.cell(center))
		if under!="" and town.layout.pieces[under].get("earth",false):center.y+=.23
		var asset:=art.spawn(gear,u.type,center)
		if u.get("vertical",false):asset.rotation.y=PI*.5
		if u.group==driver.get("group",""):asset.scale.y=.106
		_sprinklers.append([asset,u])
	if _spraying_day==town.day and _water_time>1.4 and zone in _sprayed:
		events.irrigate()
	if zone=="north":
		for group:String in town.farm.irrigated:
			var origin:=Board.world(Board.lot_origin(int(group.substr(1))))
			for i in 5:art.spawn(gear,"sluice",origin+Vector3(1.67+3.5*i,0,1.29))

func update_layout() -> void:
	if not zone in ["home","north"]:return
	if _layout_version!=town.layout.revision:_draw_layout()
	grove.update(self)
	if zone=="north":north.tick(camera)
	if _field_rev!=town.farm.rev:_draw_crops()
	var order:=town.vehicle_order() if town.tractor else {}
	var driver:="%s/%d/%d"%[order.get("who",""),order.get("day",0),order.get("half",0)]
	if driver!=_active_lane:
		var changed:=not _active_lane.is_empty()
		_active_lane=driver
		daily_rounds.turn_timer=0.
		if changed and zone=="north":
			_roadside()
			_field_rev=-1
	var status:="%s/%s/%d/%d/%s"%[town.tractor,town.sea.trip.get("at_sea",false),town.farm.gear_revision,_layout_version,driver]
	if _last_gear!=status:
		_last_gear=status
		_draw_tools()

func _walkable(p:Vector2i) -> bool:
	return _walk_map.reachable(p) if _walk_map!=null else town.layout.access(zone).reachable(p)

func path_point(start:Vector3) -> Vector3:
	var p:=Board.cell(start)
	var nearest:=Vector3.ZERO
	var low:=1e8
	for radius in 10:
		for x in range(-radius,radius+1):
			for z in range(-radius,radius+1):
				if absi(x)!=radius and absi(z)!=radius:continue
				var check:=p+Vector2i(x,z)
				var point:=Board.world(check)
				var distance:=point.distance_squared_to(start)
				if distance<low and _walkable(check) and (zone!="home" or check.x<17 or check.x>23):
					low=distance
					nearest=point
		if low<1e7:return nearest
	return Board.world(town.layout.access(zone).root_cell)

func _rebuild_navigation() -> void:
	var region_map:=Trellis.walk(town.layout,zone,_trellis_cells)
	_walk_map=region_map
	var nav:=lanes.mesh(region_map,zone)
	region.navigation_mesh=nav
	for agent:FarmActor in students.values():
		agent.break_for_next()
		agent.crossing=crossing
		agent.position=path_point(agent.position)

func _on_settled(kind:String,data:Dictionary) -> void:
	if kind in ["shift_start","shift_done","day","enroll","return","homecoming","sail","remove"]:
		_actor_phase=""
		_last_gear=""
		_actor_idle=0.
		for id:String in _wander_timers:_wander_timers[id]=randf_range(.35,2.1)
	if kind=="built":_pending_build=data.target
	if kind in ["shift_start","shift_done","enroll","remove","meeting","day","club","club_quiet","move","renovate","built","housing"]:daily_rounds.turn_timer=.0
	if _stage_active or not zone in ["home","north"]:return
	if kind=="offered" and zone=="home":
		var goal:=TOWN_CENTER+Vector3.UP*2.061
		for i in mini(data.n,5):
			_fly(data.crop,TOWN_CENTER+Vector3((i-1.59)*.471,.365,1.58),goal,i*.082)
		_burst=1.31
		_confetti(goal)
	elif kind=="orchard_work" or kind=="manual" and data.get("tree",false):grove.celebrate(self,data)
	elif kind in ["manual","field_work","water"]:
		if data.get("ids",[]).is_empty():return
		for i in mini(4,data.ids.size()):
			var key:String=data.ids[i]
			if not key in _bed_nodes:continue
			var p:=pos(key)
			if data.get("job","water")=="water":_water(p)
			if data.get("job","")=="harvest" and "crop" in data:_fly(data.crop,p+Vector3.UP*.59,p+Vector3(.4,1.044,1.0))
	elif kind=="meal" and sites.has("kitchen"):_confetti(pos("kitchen")+Vector3.UP*.96)
	elif kind=="dawn" and data.spray>0:
		_sprayed.clear()
		_spraying_day=town.day
		_water_time=.0
	elif kind=="festival":
		events.tick_interval=0.
		_confetti(TOWN_CENTER+Vector3.UP*2.2)

func indoor_stage() -> bool:
	return interior or zone in ["class","map","mine"]

func _update_light() -> void:
	var weather:=_story_weather if _story_weather!="" else town.weather
	var at:=_daytime if _daytime>=0 else town.minute
	if absf(_last_time_sample-at)<.12 and _weather==weather and _season==C.season(town.day):return
	_last_time_sample=at
	_weather=weather
	_season=C.season(town.day)
	art.season(_season,weather)
	var indoor:=indoor_stage()
	FieldLight.sample(light_cycle,skylight,camera.environment,indoor,at,_season,weather)
	display.sample(camera.environment)
	camera.environment.ssao_radius=.584
	camera.environment.ssao_intensity=2.28
	camera.environment.ssao_power=1.429
	if zone=="mine":
		camera.environment.ambient_light_color=Color("#9ebada")
		camera.environment.ambient_light_energy=.26
		camera.environment.background_color=Color("#232438")
		light_cycle.key_color=Color("#a7c9e9")
		light_cycle.key_power=.58
		light_cycle.lamps=1.
		light_cycle.angle=Vector3(-62.,-44.,0)
	sun.rotation_degrees=light_cycle.angle
	sun.light_color=light_cycle.key_color
	sun.light_energy=light_cycle.key_power
	portrait_sun.rotation_degrees=Vector3(-37.,-28.,0.)
	portrait_sun.light_color=light_cycle.key_color.lerp(Color("#FFF4E0"),.56)
	portrait_sun.light_energy=lerpf(.135,.265,light_cycle.night)+.072*light_cycle.cloud
	sun.shadow_opacity=.81-light_cycle.cloud*.46-light_cycle.gold*.057
	sun.shadow_blur=1.18+light_cycle.cloud*1.5
	models.update(light_cycle.lamps)
	for beacon in _signals:
		if is_instance_valid(beacon):beacon.set_power(light_cycle.lamps)
	for clock in _clocks:
		if is_instance_valid(clock):clock.set_time(at)
	spill.set_shader_parameter("strength",light_cycle.lamps*.36)
	spill.set_shader_parameter("wet",light_cycle.wet)
	for rec:Array in _all_lights:
		var lamp:OmniLight3D=rec[0]
		if not is_instance_valid(lamp):continue
		lamp.light_energy=float(rec[1])*light_cycle.lamps+float(rec[2])
		lamp.visible=lamp.light_energy>.015
	_rain.emitting=weather=="rainy" and not indoor and display.values.weather==1
	_petals.emitting=weather in ["sakura","snow"] and not indoor and display.values.weather==1
	if _petals.emitting:
		var mat:StandardMaterial3D=_petals.draw_pass_1.material
		mat.albedo_color=Color.WHITE if weather=="snow" else Color("#ffb7cf")
		mat.emission=mat.albedo_color
	for actor:ChibiAgent in students.values():actor.set_umbrella_active(_rain.emitting,actor.character_profile.accent_color)

func _direction(p:Vector3,amount:float=0.) -> Vector3:
	return Vector3(p.x+sin(_yaw)*amount,p.y,p.z+cos(_yaw)*amount)

func _position_camera() -> void:
	var orientation:=Vector3(sin(_yaw)*cos(_pitch),sin(_pitch),cos(_yaw)*cos(_pitch))
	var depth:=maxf(34.,_distance*1.35)
	camera.position=_focus+orientation*depth
	camera.look_at(_focus,Vector3.UP)
	var size:=get_viewport().get_visible_rect().size
	camera.size=_distance*maxf(1.,1.52*size.y/maxf(1,size.x))
	# A single 294 m frustum spent most shadow texels on empty sky when
	# zoomed in. Fit the ground visible at this tilt plus the tallest roofs.
	var span:=maxf(15.,camera.size*.55/maxf(.085,tan(_pitch))+7.2)
	camera.near=maxf(.1,depth-span-7.)
	camera.far=depth+span
	sun.directional_shadow_max_distance=camera.far
	FieldLight.distance_haze(camera.environment,depth,span,camera.size)
	_rain.position=_focus+Vector3.UP*7.91
	_petals.position=_focus+Vector3.UP*5.13

func snap_camera() -> void:
	_focus=_target
	_distance=_zoom
	_pitch=_aim_pitch
	_yaw=_aim_yaw
	_position_camera()

func focus(at:Vector3,size:=12.5) -> void:
	_target=at
	if zone=="home":
		_target.x=clampf(at.x,-10.91,20.97)
		_target.z=clampf(at.z,-7.,8.)
		_zoom=clampf(size,4.,23.8)
	elif zone=="north":
		_target.x=clampf(at.x,-51.5,51.5)
		_target.z=clampf(at.z,-47.,57.)
		_zoom=clampf(size,6.15,91.)
	else:
		_target.x=clampf(at.x,-8,8)
		_target.z=clampf(at.z,-6,5)
		_zoom=clampf(size,4.3,31.)

func overview() -> void:
	_aim_yaw=-.16
	_aim_pitch=.803
	match zone:
		"home":focus(Vector3(-.62,.19,.04),18.35 if town.score<30 else 19.47)
		"north":
			_aim_pitch=1.06
			_aim_yaw=-.05
			focus(_north_pos,38.)
		_:focus(Vector3.ZERO,18.)

func zoom(amount:float) -> void:
	focus(_target,_zoom+amount*maxf(.51,_zoom/15.))

func pan(by:Vector2) -> void:
	if _stage_active:return
	var shift:=Vector3(by.x,0,by.y/maxf(.42,sin(_pitch))).rotated(Vector3.UP,_yaw)
	focus(_target+shift,_zoom)

func focus_id(id:String,size:=-1.) -> void:
	var scene:=content_zone(id)
	if scene!=zone:switch_zone(scene)
	var z:=size
	if z<0:z=8.7 if id in town.farm.plots else (24.7 if id.begins_with("lot/") or id.begins_with("field:") else 10.9)
	focus(pos(id)+Vector3.UP*.512,z)

func _animate_roster(delta:float,speed:float,roam:bool) -> void:
	if _stage_active or zone not in ["home","north"]:return
	daily_rounds.tick(delta,speed,roam)

func tick(delta:float,speed:float,can_roam:bool) -> void:
	_time+=delta
	update_layout()
	_update_light()
	events.tick(delta)
	if crossing!=null:crossing.tick(_time)
	for module:Art.Campus in _campus:module.tick(delta,self)
	if can_roam and not _stage_active and zone in ["north","home"]:
		if _spraying_day==town.day and zone not in _sprayed and town.minute>=360. and town.minute<405.:
			_water_time=5.37
			_sprayed[zone]=true
			events.irrigate()
		if _water_time>0:
			_water_time=maxf(.0,_water_time-delta)
			events.sprinkle(_water_time)
	elif not events.watering.is_empty():
		for item in events.watering:
			if is_instance_valid(item[0]):item[0].emitting=false
	if is_instance_valid(gem):
		gem.rotate_y(delta*.75)
		gem.position.y=2.426+sin(_time*2.0)*.108
		ring.rotate_y(-delta*.638)
		ring.rotation.z=sin(_time*1.65)*.24
		_burst=maxf(0.,_burst-delta)
		aura.light_energy=.76+light_cycle.lamps*1.4+.133*sin(_time*2.1)+_burst*(.38 if display.less_motion() else 2.53)
		gem.scale=Vector3.ONE*(1.0+.21*_burst)
	if is_instance_valid(blades):blades.rotate_z(-delta*(1.397 if town.weather=="wind" else .688))
	if is_instance_valid(boat):
		boat.position.y=_boat_base.y+.034*sin(_time*2.39)
		boat.rotation.z=.039*sin(_time*1.79)
	if is_instance_valid(vehicle) and machine.vehicle==vehicle:
		machine.tick(delta if can_roam else 0.0,speed)
	_animate_roster(delta,speed,can_roam)
	if not _stage_active and zone in ["home","north"]:farm_gates.update(delta,self)
	if is_instance_valid(invitation_stand):invitation_stand.sample(self)
	var smooth:=1. if display.less_motion() else 1.-exp(-delta*8.6)
	_focus=_focus.lerp(_target,smooth)
	_distance=lerpf(_distance,_zoom,smooth)
	_yaw=lerp_angle(_yaw,_aim_yaw,smooth)
	_pitch=lerpf(_pitch,_aim_pitch,smooth)
	_position_camera()

func ground(screen:Vector2,height:=.1) -> Vector3:
	var result:Variant=Plane(Vector3.UP,height).intersects_ray(camera.project_ray_origin(screen),camera.project_ray_normal(screen))
	return result if result is Vector3 else Vector3.ZERO

func pick_street(screen:Vector2) -> String:
	var item:=pick(screen)
	if item in students:return item
	if ready_for_click and not _stage_active and is_instance_valid(invitation_stand) and invitation_stand.hit(camera,screen):
		return "activity_stand"
	return item

func pick(screen:Vector2) -> String:
	if not ready_for_click or _stage_active:return ""
	if is_instance_valid(goal_pin) and goal_pin.visible and goal_pin.active!="":
		var center:=camera.unproject_position(goal_pin.item.to_global(Vector3.UP*.419))
		if center.distance_to(screen)<maxf(17.,get_viewport().get_visible_rect().size.y*.31*goal_pin.item.scale.y/camera.size):return goal_pin.active
	var ray:=camera.project_ray_origin(screen)
	var dir:=camera.project_ray_normal(screen)
	var point:=ground(screen,.22)
	for id:String in students:
		if not students[id].visible:continue
		var foot:=camera.unproject_position(students[id].position)
		var head:=camera.unproject_position(students[id].position+Vector3.UP*1.23)
		if Geometry2D.get_closest_point_to_segment(screen,foot,head).distance_to(screen)<maxf(9.,foot.distance_to(head)*.354):return id
	var cell:=Board.cell(point)
	var selected:=town.layout.item_at(zone,cell)
	if selected in _bed_nodes or selected in C.PROJECTS or selected in ["bridge","altar"]:return selected
	var closest:=INF
	var result:=""
	for id:String in _site_bounds:
		var box:AABB=_site_bounds[id]
		var hit:Variant=box.intersects_ray(ray,dir)
		if hit!=null and ray.distance_squared_to(hit)<closest:
			closest=ray.distance_squared_to(hit)
			result=id
	if result!="":return result
	if selected!="":return selected
	if zone=="north":
		var index:=Board.at_lot(cell)
		if index>=0:return "lot/"+str(index)
	return ""

func hover(id:String) -> void:
	_marker.visible=id in _bed_nodes
	_spot.visible=id in sites or id in students
	if _marker.visible:_marker.position=pos(id)+Vector3.UP*.129
	if _spot.visible:
		_spot.position=pos(id)+Vector3.UP*.089
		var radius:=.47 if id in students else maxf(.55,Board.shape(town.layout.pieces[id].kind).length()*.14)
		_spot.scale=Vector3.ONE*radius
