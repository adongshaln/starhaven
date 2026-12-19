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

## Rebuild the historical location from the existing 3D kit. Never depend
## on the building still standing or the original plot being unoccupied.
func _week_scene(props:Dictionary) -> void:
	var scene:String=props.week
	var people:Array=props.cast
	_daytime=float(props.at)
	_story_weather=props.get("weather","")
	var center:=Club._outdoor(self,"","week")
	# This particular memory takes place as the rain stops. Keep the wet
	# ground and overcast sky without putting an umbrella through a face.
	var after_rain:=scene=="SIDE_RAIN"
	if after_rain:_rain.hide()
	if scene=="SIDE_HOSHINO":_daytime=771.
	var landmark:String={"OFFER_READY":"altar","OFFER_LOW":"altar","MEAL":"kitchen",
		"WELL":"well","CAMP":"camp","SIDE_RAIN":"camp"}.get(scene,props.get("residence",""))
	if landmark!="":
		var model:=art.spawn(stage_props,landmark,center+Vector3(-.82,0,-2.84),.86)
		if landmark=="altar":art.spawn(model,"heartstone",Vector3.UP*2.39)
		if landmark=="well":art.spawn(stage_props,"water_pail",center+Vector3(-1.84,0,-.33),.85)
		if after_rain:
			art.spawn(stage_props,"stepping_stones",center+Vector3(-1.89,0,.73),.58)
			_rain_pool(center)
	else:
		art.spawn(stage_props,"tree",center+Vector3(-2.28,0,-2.12),1.44)
		art.spawn(stage_props,"aspen",center+Vector3(1.87,0,-3.6),1.22)
	if scene in ["SIDE_TEAM","SIDE_AKO","SIDE_ARISU","MEAL"]:
		art.spawn(stage_props,"farm_table",center+Vector3(-1.28,0,-1.07),.81)
	if scene in ["SIDE_FLOWER","SIDE_HINA","SEVEN"]:
		for i in 5:
			art.spawn(stage_props,"meadow_daisy",center+Vector3(-1.44+i*.234,0,.82+.16*sin(i)),1.1)
	if scene in ["SEVEN","REST","SIDE_HOSHINO"]:
		var rock:=center+Vector3(1.49,0,1.34) if scene=="SEVEN" else center+Vector3(.04,0,-.38)
		art.spawn(stage_props,"smooth_stone",rock)
		if scene=="SEVEN":
			for i in 3:art.spawn(stage_props,"wheat_bowl",rock+Vector3(.373*(i-1),.349,.09*cos(i)),.346)
	if scene=="CAMP":_daytime=maxf(1170.,_daytime)
	if _daytime>=1050. or _daytime<450.:
		art.spawn(stage_props,"lantern",center+Vector3(-2.41,0,-.65))
		var glow:=_illuminate(stage_props,center+Vector3(-1.93,2.36,1.14),Color("#FFD7A6"),5.9,0.,false)
		glow.light_energy=.86 if _daytime>=1150. or _daytime<450. else .438
	for i in people.size():
		var x:float=(float(i)-float(people.size()-1)*.5)*1.143
		var actor:=_arrange(people[i],center+Vector3(x,0,absf(x)*.209),-.312*x,1.527)
		if actor!=null:
			actor.set_umbrella_active(_story_weather=="rainy" and not after_rain,actor.character_profile.accent_color)
			var pose:="read" if scene in ["SIDE_TEAM","SIDE_AKO","SIDE_ARISU"] and i==0 else ""
			if scene=="SIDE_HOSHINO":pose="stretch"
			if scene in ["SEVEN","REST"] and i%2==1:pose="tea"
			if pose!="" and actor is FarmActor:actor.activity(pose,center+Vector3(0,.92,2.61))
			if scene in ["SEVEN","CAMP","REST","SIDE_HOSHINO"] and _story_weather!="rainy":
				var seat:=actor.position
				if scene!="SIDE_HOSHINO":
					var stool:=art.spawn(stage_props,"club_stool",seat-Vector3(sin(-.312*x),0,cos(-.312*x))*.147,.724)
					stool.rotation.y=-.312*x
				actor.position.y+=.068
				actor._set_pose_mode("sofa_drink_tea" if pose=="tea" else "sit_sofa")
				actor.foot_contact_shadow.hide()
	scene_point=center+Vector3.UP*.308

## A shallow patch of water below the two speakers. Only this set needs
## screen color. Project the bank in the current shot, so a pan or a zoom
## still puts the reflection at the characters' feet without a second camera.
func _rain_pool(center:Vector3) -> void:
	var pool:=MeshInstance3D.new()
	var patch:=PlaneMesh.new()
	patch.size=Vector2(3.66,2.56)
	pool.name="RainPool"
	pool.mesh=patch
	pool.position=center+Vector3(.12,.014,1.414)
	pool.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shader:=Shader.new()
	shader.code="""
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear;
varying float shore;
void vertex() {
	vec4 foot = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(0.0,0.0,-1.27,1.0);
	shore = 0.5 + 0.5 * foot.y / foot.w;
}
void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float edge = length(uv) + .071*sin(uv.x*8.0+uv.y*2.0) + .05*sin(uv.y*14.0+uv.x*4.0);
	if (edge>.9) discard;
	float phase = mod(TIME,3.6);
	float r = length((uv-vec2(.28,-.09))*vec2(1.43,1.0));
	float ripple = sin(54.0*r-16.0*phase)*exp(-48.0*pow(abs(r-.42*phase),2.0))*(1.0-smoothstep(.65,2.4,phase));
	vec2 at = vec2(SCREEN_UV.x,2.0*shore-SCREEN_UV.y);
	at.y += ripple*.009+.0015*sin(73.0*uv.y+TIME);
	vec3 reflected = texture(scene,at).rgb;
	float cloud = .503+.12*sin(5.1*uv.x+2.9*uv.y+.26*TIME);
	ALBEDO=mix(reflected,vec3(.25,.55,.69),cloud)+.071*max(0.0,ripple);
	ALBEDO+=vec3(.14,.2,.22)*smoothstep(.813,.875,edge);
	ALPHA=.87*(1.0-smoothstep(.86,.9,edge));
}
"""
	var wet:=ShaderMaterial.new()
	wet.shader=shader
	pool.material_override=wet
	stage_props.add_child(pool)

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
		"ST02","ST03","week_main","week_side":_week_scene(record.props)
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
		if agent.book_prop!=null and active_record.id not in ["moment","outing","ST13","week_side"]:agent.book_prop.visible=false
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
		"ST02","ST03","week_main","week_side":
			if speaking in cast and not beat.has("choices"):
				_set_shot(closeup.lerp(scene_point,.47),4.53 if cast.size()>2 else 3.665,.321,-.096,first)
			else:_set_shot(scene_point,4.79 if cast.size()<3 else 5.81,.38,.102,first)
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
	_story_weather=""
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
