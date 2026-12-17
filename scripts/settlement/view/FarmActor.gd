extends "res://scripts/ChibiAgent.gd"

## Occupational poses are driven by the live skeleton. A prop is never used
## to settle farm state. Only completed shifts in the calendar can do that.
var art
const Crossing=preload("res://scripts/settlement/view/Crossing.gd")
var crossing:Crossing
var equipment:Node3D
var props:Dictionary={}
var job:=""
const Drops=preload("res://scripts/settlement/view/DropletStream.gd")
var shower:Drops
var nozzle_joint:Marker3D
var voice_timer:=.0
var carried:=""
var _pose_timer:=0.
var _move_finished:=false
var on_site:=false
var outfit:Node3D
var holding_dialogue:=false
var position_token:=""
var next_wander:=0.
var task_turn:=0
var stops:=[]
var site_target:=Vector3.ZERO
var deck:=false
var rest_pose:=""
var eating:=false
var seating_tween:Tween
var guided_walk:=false
var keyphrase:=""
var speaking_job:=""
var last_line_time:=-80.
var local_action_timer:=0.

func _get_prop(asset:String) -> Node3D:
	if not props.has(asset):
		var part:Node3D=art.spawn(self,asset)
		part.hide()
		props[asset]=part
	return props[asset]

func _lower_tools() -> void:
	for item:Node3D in props.values():item.hide()
	if is_instance_valid(shower):shower.emitting=false
	_hide_all_props()
	equipment=null
	on_site=false
	carried=""

func follow_trail(point:Vector3,delta:float) -> void:
	if not guided_walk:
		break_for_next()
		guided_walk=true
		_is_moving=true
		_set_pose_mode("walk")
		_walk_rig_sync_active=true
		_walk_speed_norm=1.
		_walk_speed_blend=1.
	var offset:=point-position
	var measure:=offset.length()
	offset.y=.0
	if offset.length()>.0001:
		_smooth_face_direction(offset.normalized(),delta*16.)
	position=point
	_walk_last_horiz_speed=measure/maxf(.001,delta)
	_walk_cycle_time+=measure/_move_speed
	_walk_cycle_phase=fposmod(_walk_cycle_phase+measure/WALK_STRIDE_CYCLE_METERS*TAU,TAU)
	_sync_motion_rig_walk_state()

func _step_walk(delta:float) -> void:
	if guided_walk:return
	if crossing!=null and crossing.intercept(self,delta):return
	super(delta)
	if crossing!=null and crossing.arch.has_area() and _is_moving:
		position.y=crossing.height(position)
		if foot_contact_shadow:foot_contact_shadow.position.y=.014

func break_for_next() -> void:
	guided_walk=false
	if crossing!=null:crossing.abandon(self)
	if eating:
		eating=false
		if is_instance_valid(seating_tween) and seating_tween.is_valid():seating_tween.kill()
		if is_instance_valid(foot_contact_shadow):foot_contact_shadow.show()
	if job=="driver":
		collision_layer=RESIDENT_COLLISION_LAYER
		foot_contact_shadow.show()
	_lower_tools()
	if motion_rig!=null:motion_rig.clear_look_target()
	if is_inside_tree():set_idle()
	_is_interacting=false
	job=""

func walk_with(point:Vector3,look:Vector3,cb:Callable,tool:="") -> void:
	break_for_next()
	site_target=look
	walk_to_point_and_callback(point,look,cb,"work_site")
	if tool!="" and not _umbrella_active:
		carried=tool
		equipment=_get_prop(carried)
		equipment.show()

func activity(kind:String,look:Vector3) -> void:
	break_for_next()
	if not is_inside_tree():return
	job=kind
	var aim:=look-global_position
	aim.y=0.
	if aim.length_squared()>.0001:
		_fixed_interact_yaw=atan2(aim.x,aim.z)
		_use_fixed_interact_yaw=true
	_face_target_pos=look
	_has_face_target=true
	_is_interacting=true
	_current_action="settlement"
	_pose_timer=0.
	on_site=true
	var mode:="stand"
	match kind:
		"water":
			mode="water_bed"
			carried="watering_can"
			if not is_instance_valid(shower):shower=_spray()
		"sow","care":
			mode="sow_bed"
			carried="seed_sack"
		"harvest":
			mode="pick_bed"
			basket_prop.visible=true
		"wood","stone","copper","iron","quartz":
			mode="carry_load"
			carried={"wood":"wood_bundle","stone":"rock","copper":"vein_copper","iron":"vein_iron","quartz":"vein_quartz"}[kind]
		"river_wheel","birch_retreat","sun_nursery","reed_basin":
			mode="carry_load"
			carried={"river_wheel":"water_pail","birch_retreat":"wood_bundle","sun_nursery":"plant_tray","reed_basin":"gravel_sieve"}[kind]
		"construct","smelt_c","smelt_i","can","spray4","spray8","spray16","engine_yard":
			mode="tune_bike"
			wrench_prop.visible=true
		"lesson","tutor","exam","practice","coach","pilot","chart","hydro","read","signal_house":
			mode="read_book"
			book_prop.visible=true
		"bread","flour","serve","chef":
			mode="carry_load"
			carried="lunch" if kind!="flour" else "hamper"
		"tea","meal":
			mode="tea_party"
			tea_mug_prop.visible=true
		"music":
			mode="play_guitar"
			guitar_prop.visible=true
		"paint":
			mode="paint_art"
			paintbrush_prop.visible=true
			palette_prop.visible=true
		"chat":
			mode="window_gaze"
			play_oneshot_anim("greet","react")
		"stretch":
			mode="stretch_exercise"
		"driver":
			mode="sit_desk"
			foot_contact_shadow.hide()
		_:
			mode="window_gaze"
			if motion_rig!=null:motion_rig.set_look_target(look,.52)
	if carried!="":
		equipment=_get_prop(carried)
		equipment.show()
	_set_pose_mode(mode)

func _spray() -> Drops:
	nozzle_joint=Marker3D.new()
	add_child(nozzle_joint)
	var drops:=Drops.new()
	drops.source=nozzle_joint
	add_child(drops)
	return drops

func _process(delta:float) -> void:
	super(delta)
	_pose_timer+=delta
	voice_timer=maxf(.0,voice_timer-delta)
	if voice_timer<=0.0 and not keyphrase.is_empty():
		keyphrase=""
		set_bubble("","normal")
	if not is_instance_valid(equipment) or not equipment.visible or not motion_rig:return
	var hands:=motion_rig.get_synced_hand_positions()
	if hands.size()!=2:return
	var mid:=hands[0].lerp(hands[1],.5)
	var basis3:=global_basis.orthonormalized()
	var forward:=basis3.z
	var now:=motion_rig.anim_time
	var scale_factor:float=_body_height/1.32
	match carried:
		"watering_can":
			var tilt:=smoothstep(-.55,.76,sin(now*2.36)) if on_site else .0
			var rotation3:=basis3*Basis(Vector3.UP,-PI*.5)*Basis(Vector3.BACK,-.139-1.012*tilt)
			var size:=.61*scale_factor
			var grip:=hands[1]+forward*(.113 if on_site else .071)-basis3.x*.062
			var origin:=grip-rotation3*(Vector3(.002,.683,0)*size)
			equipment.global_transform=Transform3D(rotation3.scaled(Vector3.ONE*size),origin)
			if is_instance_valid(shower):
				nozzle_joint.global_position=equipment.global_transform*Vector3(.561,.554,0)
				var nozzle:=rotation3*Vector3(.68,.73,0)
				nozzle_joint.global_basis=Basis.looking_at(nozzle,Vector3.UP)
				shower.emitting=on_site and tilt>.79 and _pose_timer>.41 and not _umbrella_active
		"seed_sack":
			equipment.global_transform=Transform3D(basis3.scaled(Vector3.ONE*scale_factor),hands[0]+forward*.078+Vector3.UP*.021)
		_:
			var dim:float={"hamper":.899,"wood_bundle":1.01,"rock":.248,"lunch":1.04,"plant_tray":.946,"water_pail":.927,"gravel_sieve":.893}.get(carried,.161)
			var lift:=.017 if carried in ["hamper","lunch"] else -.03
			equipment.global_transform=Transform3D(basis3.scaled(Vector3.ONE*(scale_factor*dim)),mid+forward*.103+Vector3.UP*lift)

func talk(words:String,mood:="normal",seconds:=3.12) -> void:
	voice_timer=seconds
	keyphrase=words
	set_bubble(words,mood)

func settle(seat:Vector3,table:Vector3,dinner:bool) -> void:
	eating=true
	foot_contact_shadow.hide()
	_fixed_interact_yaw=PI if seat.z>table.z else .0
	_use_fixed_interact_yaw=true
	set_umbrella_active(false)
	var start:=position
	seat.y+=.28*(1.27-_body_height)
	seating_tween=create_tween()
	seating_tween.tween_method(func(f:float):
		position=start.lerp(seat,f)+Vector3.UP*(.163*sin(f*PI))
		if f>.32:_set_pose_mode("sofa_drink_tea" if dinner else "sit_sofa")
	,.0,1.,.473).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	tea_mug_prop.visible=dinner
