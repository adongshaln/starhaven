extends "res://scripts/settlement/view/Grounds.gd"

const Keepsake=preload("res://scripts/settlement/view/KeepsakeStage.gd")
const Club=preload("res://scripts/settlement/view/ClubStage.gd")
const Hand=preload("res://scripts/HandheldPropsLibrary.gd")
const START_ROLES:=["arisu_maid","hina_dress","ako_dress","hoshino"]
var cast:Dictionary={}
var saved_view:Dictionary={}
var active_record:Dictionary={}
var shot_time:=0.
var stamp:Node3D
var choreography:Tween
var active_cue:=""
var scene_point:=Vector3.ZERO
var speaking:=""
var last_zone:=""
var previous_time:=-1.
var previous_light:=-1.
var original_world:=true
var stage_props:Node3D
var _lock_lighting:=false

func indoor_stage() -> bool:
	return super() or (_stage_active and not original_world)

func _update_light() -> void:
	if not _lock_lighting:super()

func _arrange(id:String,at:Vector3,direction:float,height:=1.446) -> ChibiAgent:
	if id=="" or id not in sim.profiles or cast.has(id):return null
	var student:=_actor(stage,id,at,height)
	student.set_idle()
	student.rotation.y=direction
	student.set_meta("direction",direction)
	student.set_emotion("normal")
	cast[id]=student
	return student

func _set_shot(center:Vector3,size:float,pitch:float,yaw:float,snap:=false) -> void:
	_target=center
	_zoom=size
	_aim_pitch=pitch
	_aim_yaw=yaw
	if snap:snap_camera()

func _furnish_class(course:="学 园 农 机 课     /     排 程 考 核",topic:="田块适配　　收工时间　　设备占用") -> void:
	art.spawn(stage_props,"classroom")
	art.spawn(stage_props,"examination",Vector3(0,.054,.922))
	var tea:=Hand.create_tea_mug_prop()
	stage_props.add_child(tea)
	tea.visible=true
	tea.position=Vector3(1.123,.926,1.046)
	tea.scale=Vector3.ONE*1.418
	var pen:=Hand.create_study_pencil_prop()
	stage_props.add_child(pen)
	pen.visible=true
	pen.position=Vector3(.541,.896,.969)
	pen.scale=Vector3.ONE*1.531
	pen.rotation=Vector3(1.43,.212,.0)
	if not course.is_empty():
		Terrace.plaque(stage_props,course,Vector3(0,2.157,-3.01),.229,Color("#F1E7CD"),false)
	Terrace.plaque(stage_props,topic,Vector3(0,1.647 if course!="" else 1.541,-3.01),.164 if course!="" else .191,Color("#CFDDAB"),false)
	for side in [-1,1]:
		var lamp:=_illuminate(stage_props,Vector3(side*3.7,2.794,-2.29),Color("#FFD998"),4.73,.0,false)
		lamp.light_energy=.99
	var light:=_illuminate(stage_props,Vector3(-2.873,3.038,1.632),Color("#FFEAC1"),6.23,.0,false)
	light.light_energy=.62

func _open_class(props:Dictionary) -> void:
	var subject:String=props.subject
	var study=town.lessons.Cases
	level.hide()
	original_world=false
	for effects in [_dust,_rain,_petals]:effects.hide()
	_daytime=935. if props.get("half",0)==1 else 586.
	_furnish_class("",study.TITLES[subject])
	var kit:Node3D=art.spawn(stage_props,study.model(subject),Vector3(-.078,.856,.932),1.26)
	kit.name="LessonKit"
	for seat in ["teacher","pupil"]:
		var person:String=props.get(seat,"")
		if person not in town.staff.roster:continue
		var side:float=-1. if seat=="teacher" else 1.
		var actor:=_arrange(person,Vector3(side*.875,.051,-.071),-.247*side,1.686)
		if is_instance_valid(actor) and actor is FarmActor:
			actor.activity("chat" if side<.0 else "read",Vector3(side*.461,.93,1.564))
			actor.set_meta("direction",-.247*side)
	scene_point=kit.position

func _first_arrival() -> void:
	var origins:=[Vector3(-7.756,0,-2.05),Vector3(-6.276,0,-2.044),Vector3(-4.984,0,-2.157),Vector3(-3.66,0,-1.94)]
	for i in 4:_arrange(START_ROLES[i],origins[i],[.26,.199,-.054,-.226][i])
	scene_point=Vector3(-5.658,.307,-1.893)
	_daytime=532.

func _at_exam(props:Dictionary) -> void:
	level.hide()
	original_world=false
	_dust.hide()
	_rain.hide()
	_petals.hide()
	_daytime=929.
	_furnish_class()
	var company:String=""
	if props.get("branch","")=="pass_second_holder":
		if props.get("present",false):company=props.first
	elif props.get("branch","")=="pass_first":company=props.companion
	_arrange(props.who,Vector3(-.378 if company!="" else 0.,.048,-.041),.064,1.67)
	if company!="":_arrange(company,Vector3(1.257,.048,-.423),-.334,1.499)
	scene_point=Vector3(0,.385,.051)

func _on_quay(props:Dictionary) -> void:
	_daytime=1083.
	var pier:Dictionary=town.layout.pieces.get("pier",{})
	if not pier.is_empty():
		scene_point=_placement(pier)*Vector3(-.199,.178,.733)
	else:
		scene_point=Vector3(9.233,.178,4.699)
		var model:=art.spawn(stage_props,"pier",Vector3(8.5,0,4.5))
		model.rotation.y=PI*.5
	_arrange(props.who,scene_point,.067)
	scene_point+=Vector3.UP*.251

func _on_isle(props:Dictionary) -> void:
	_daytime=764.
	scene_point=_island_speaker()
	_arrange(props.who,scene_point,.13)
	scene_point+=Vector3.UP*.25

func _island_speaker() -> Vector3:
	return Vector3(6.52,0,2.746)

func _party() -> void:
	_daytime=1078.
	for i in 4:
		_arrange(START_ROLES[i],Vector3(-1.57+i*1.188,.026,3.442+cos(i)*.23),.19-.11*i)
	scene_point=Vector3(.2,.5,3.747)

func _stop_pan() -> void:
	if choreography!=null and choreography.is_valid():choreography.kill()
	choreography=null

func start_scene(record:Dictionary) -> void:
	if _stage_active:finish_scene()
	saved_view={"zone":zone,"target":_target,"zoom":_zoom,"pitch":_aim_pitch,"yaw":_aim_yaw,"time":_daytime}
	_stage_active=true
	if record.id=="ST09" and record.props.get("island","") in town.sea.islands:
		if zone!="island":switch_zone("island",record.props.island)
	elif zone!="home":switch_zone("home")
	active_record=record
	active_cue=""
	speaking=""
	stage_props=_group(stage,"Props")
	_marker.hide()
	_spot.hide()
	for id:String in students:
		students[id].hide()
		students[id].set_idle()
	original_world=true
	match record.id:
		"S01","S02":Keepsake.arrange(self,record.props)
		"ST01":_first_arrival()
		"ST06":_at_exam(record.props)
		"open_class":_open_class(record.props)
		"ST08":_on_quay(record.props)
		"ST09":_on_isle(record.props)
		"ST10":_party()
		"moment","outing","ST13":Club.open(self,record.props)
		_:scene_point=TOWN_CENTER+Vector3.UP*.92
	_last_time_sample=-500.
	_update_light()
	sun.light_energy*=.85
	if not original_world:
		sun.rotation_degrees=Vector3(-43,-23,0)
		sun.light_energy=.728
		camera.environment.ambient_light_energy=.561
		camera.environment.background_color=Color("#214443")
		if record.id in ["S01","S02"]:
			Keepsake.relight(self,0)
			_lock_lighting=true
		if record.props.get("setting","")=="parlor":
			sun.light_energy=.184
			portrait_sun.light_energy=.36
			camera.environment.ambient_light_energy=.328
			camera.environment.background_color=Color("#233652" if _daytime>1140 else "#E4975B")

func _speak(id:String,beat:Dictionary) -> void:
	for name_id in cast:
		var agent:ChibiAgent=cast[name_id]
		if name_id!=id:agent.set_bubble("","normal")
		if agent.book_prop!=null and active_record.id not in ["moment","outing","ST13"]:agent.book_prop.visible=false
	if not id in cast:return
	var actor:ChibiAgent=cast[id]
	var mood:String=beat.get("emote","")
	if mood=="":mood="normal"
	actor.set_bubble(beat.text,mood)
	var action:String=beat.get("action","")
	if speaking=="hina_dress" and action=="greet":action="react"
	if active_cue=="stamp" and speaking=="arisu_maid":action="greet"
	if action!="":actor.play_oneshot_anim(action,"greet")
	if beat.get("prop","")=="open_book":actor.book_prop.visible=true

func scene_beat(beat:Dictionary,first:=false) -> void:
	if not _stage_active or beat.is_empty():return
	_stop_pan()
	active_cue=beat.get("cue","")
	shot_time=0.
	speaking=str(beat.speaker)
	_speak(speaking,beat)
	var actor_pos:Vector3=cast[speaking].position if speaking in cast else scene_point
	var closeup:=actor_pos+Vector3.UP*.242
	match active_record.id:
		"ST01":
			if active_cue=="bridge_to_camp":
				_set_shot(Vector3(5.987,.03,-1.712),12.276,.478,-.199,true)
				choreography=create_tween().set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
				choreography.tween_property(self,"_target",Vector3(-2.799,.083,-3.21),5.92)
			elif active_cue=="altar_to_plot0" or active_cue=="pulse":
				_burst=1.44
				_confetti(TOWN_CENTER+Vector3.UP*2.291)
				_set_shot(TOWN_CENTER+Vector3.UP*.979,5.06,.503,-.254)
				choreography=create_tween().set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
				choreography.tween_interval(1.081)
				choreography.tween_property(self,"_target",pos("plot0")+Vector3(1.023,.12,-.81),1.64)
				choreography.parallel().tween_property(self,"_zoom",5.631,1.64)
			elif active_cue=="plot0_focus" or speaking=="arisu_maid":
				_set_shot(Vector3(-7.979,.414,-1.19),4.18 if active_cue=="plot0_focus" else 3.62,.497,-.121,first)
			elif speaking in cast:
				_set_shot(closeup+Vector3(-.173,0,.046),3.513,.323,-.107 if speaking!="hoshino" else .082,first)
			else:_set_shot(scene_point-Vector3.UP*.432,5.25,.421,-.089,first)
		"ST06":
			if active_cue=="stamp":
				if not is_instance_valid(stamp):
					stamp=art.spawn(stage_props,"pass_stamp",Vector3(.054,1.363,1.026),.549)
					stamp.create_tween().tween_property(stamp,"position:y",.862,.30).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
				_set_shot(Vector3(.083,.769,.37),3.52,.447,-.16,first)
			elif active_cue=="tea":_set_shot(Vector3(.81,.64,.714),2.31,.491,.216,first)
			elif speaking in cast:_set_shot(closeup+Vector3(.0,.246,.16),3.13,.216,-.102,first)
			else:_set_shot(scene_point,4.38,.346,-.094,first)
		"ST08":
			if active_cue=="return":_set_shot(scene_point+Vector3(.226,-.23,0),7.3,.549,-.189,first)
			else:_set_shot(scene_point,3.67 if speaking in cast else 5.53,.332,.19,first)
		"ST09":
			_set_shot(scene_point,4.11 if speaking in cast else 7.913,.441,-.267,first)
		"moment","outing","ST13":Club.shot(self,active_record,beat,first)
		"ST10":
			if speaking in cast:_set_shot(closeup,3.96,.284,-.096,first)
			else:_set_shot(scene_point-Vector3.UP*.544,7.354,.339,-.082,first)
		_:_set_shot(scene_point,8.363,.676,-.124,first)

func finish_scene() -> void:
	if not _stage_active:return
	_stop_pan()
	_stage_active=false
	_lock_lighting=false
	_clear(stage)
	stamp=null
	cast.clear()
	daily_rounds.restart()
	level.show()
	_rain.show()
	_petals.show()
	_daytime=saved_view.time
	if zone!=saved_view.zone:switch_zone(saved_view.zone)
	_dust.visible=zone=="home"
	_last_time_sample=-500.
	_update_light()
	_set_shot(saved_view.target,saved_view.zoom,saved_view.pitch,saved_view.yaw)
	active_record={}
	saved_view={}

func tick(delta:float,speed:float,can_roam:bool) -> void:
	super(delta,speed,can_roam)
	if _stage_active:
		shot_time+=delta
		for who in cast:
			var performer:ChibiAgent=cast[who]
			var yaw:float=performer.get_meta("direction",.0)
			if speaking in cast and speaking!=who:yaw+=.19*signf(cast[speaking].position.x-performer.position.x)
			performer.rotation.y=lerp_angle(performer.rotation.y,yaw,1.-exp(-delta*8.7))
