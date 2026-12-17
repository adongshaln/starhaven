extends Node3D

## Real occupants and real scenery. The tabletop is part of the cutaway,
## photographed from above during play, not an overlay painted on the HUD.
const Club=preload("res://scripts/settlement/AfterClass.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const Stage=preload("res://scripts/settlement/view/ClubStage.gd")
const Table=preload("res://scripts/settlement/ClubTable.gd")
const Play=preload("res://scripts/settlement/view/ClubBoard.gd")
const Model=preload("res://scripts/settlement/view/SeasonModels.gd")
const Actor=preload("res://scripts/settlement/view/FarmActor.gd")
const SEATS:=[Vector3(-.881,.136,-1.523),Vector3(.881,.136,-1.523),Vector3(-2.37,.136,.391),Vector3(2.37,.136,.391)]
const CORNERS:={"pages":Vector3(-4.231,.076,-2.656),"music":Vector3(4.246,.076,-2.636),
	"blooms":Vector3(-4.396,.076,1.496),"signal":Vector3(4.404,.076,1.474)}
var world
var town
var art:Model
var seats:={}
var chairs:=[]
var souvenir:Node3D
var lineup:=[]
var standing:=.0
var grouped:=false
var furniture:={}
var play:Play
var saved:=[]
var fireflies:=[]
var nightfall:=.0
var elapsed:=.0
var decor:Node3D
var focus:=""
var corner:=""
var stage_lights:=[]

func open(w,crew:Array) -> void:
	world=w
	town=w.town
	art=w.art
	name="AfterschoolClub"
	w.stage.add_child(self)
	saved=[w._target,w._zoom,w._aim_pitch,w._aim_yaw,w._daytime,w._rain.visible,w._petals.visible,w._dust.visible,w.level.visible,w.interior]
	for prop in [w.level,w._rain,w._dust,w._petals,w._marker,w._spot]:prop.hide()
	w.interior=true
	w._daytime=town.minute
	w._last_time_sample=-500.
	w._update_light()
	nightfall=w.light_cycle.lamps
	w.portrait_sun.light_energy=maxf(.389,w.portrait_sun.light_energy)
	var env:Environment=w.camera.environment
	env.ambient_light_energy=maxf(.418,env.ambient_light_energy)
	env.background_color=Color("#2D7364").lerp(Color("#222C4B"),nightfall)
	art.spawn(self,"hearth_floor")
	art.spawn(self,"club_canvas" if Club.room(town)=="camp" else "club_oak")
	art.spawn(self,"club_table",Vector3(0,.084,.251))
	for position_:Vector3 in SEATS:chairs.append(art.spawn(self,"club_stool",Vector3(position_.x,.088,position_.z)))
	show_keepsake()
	lighting()
	through_window()
	decor=w._group(self,"Corners")
	refresh_furniture()
	for i in mini(4,crew.size()):sit(crew[i],i)
	wide(true)

func show_keepsake() -> void:
	if is_instance_valid(souvenir) or town.club.best.size()!=Club.NIGHTS.size():return
	souvenir=art.spawn(self,"class_keepsake",Vector3(0,.981,-3.648),1.052)

func _light(at:Vector3,shade:String,reach:float,strength:float) -> void:
	var source:OmniLight3D=world._illuminate(self,at,Color(shade),reach,.0,false)
	source.light_energy=strength
	stage_lights.append([source,strength])

func lighting() -> void:
	for side in [-1,1]:
		_light(Vector3(5.104*side,2.208,-.622),"#FFBE74",5.482,.793+1.114*nightfall)
		_light(Vector3(side*2.733,2.468,-2.921),"#FFBB64",3.916,.398+1.011*nightfall)
		_light(Vector3(side*3.874,2.325,2.12),"#FFDA92",4.21,.281+.622*nightfall)
	_light(Vector3(.0,3.727,1.223),"#FFE0A4",6.02,.717+.964*nightfall)
	_light(Vector3(-.416,2.618,-3.573),"#62A3F6",6.072,1.439)
	_light(Vector3(0.,1.066,-6.119),"#719FDE",5.917,1.681)

func through_window() -> void:
	var plane:=MeshInstance3D.new()
	var mesh:=PlaneMesh.new()
	mesh.size=Vector2(79,66)
	plane.mesh=mesh
	plane.position.y=-.671
	plane.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shader:=Shader.new()
	shader.code="""
shader_type spatial;
render_mode unshaded;
uniform float night;
varying vec2 p;
void vertex(){p=VERTEX.xz;}
void fragment(){
	vec2 dist=abs(p)-vec2(5.771,4.093);
	float shade=smoothstep(-.123,2.77,length(max(vec2(.0),dist)));
	vec3 far=mix(vec3(.042,.181,.156),vec3(.018,.027,.076),night);
	vec3 bright=mix(vec3(.157,.363,.203),vec3(.049,.129,.162),night);
	float mottling=sin(p.x*1.46-p.y*.441)+sin(p.y*2.217+p.x*.988);
	ALBEDO=mix(far,bright,shade*(1.-smoothstep(4.,16.,length(p))))*(.44+.56*shade+.037*mottling);
}
"""
	var mat:=ShaderMaterial.new()
	mat.shader=shader
	mat.set_shader_parameter("night",nightfall)
	plane.material_override=mat
	add_child(plane)
	for n in 17:
		var x:float=n*.827-6.539
		var at:=Vector3(x,-1.271,-7.467-(n+1)%3*1.18)
		var shrub:=art.spawn(self,["birch","tree","fir","aspen"][n%4],at,1.131+.246*cos(.91*n))
		shrub.rotation.y=n*2.417
		var bush:=art.spawn(self,"undergrowth",Vector3(x,-.639,-5.724-.272*sin(n*7.)),1.152)
		bush.rotation.y=n*1.143
	for n in 12:
		var point:=Vector3(sin(n*1.827)*3.146,1.791+.861*sin(n*.852),-4.791-.467*cos(n*1.448))
		var pulse:=Play.disc(self,point,.023,.048,Play.pigment(Color("#F7E1A6"),1.377))
		pulse.rotation.x=.644
		pulse.visible=nightfall>.17
		fireflies.append([pulse,point,n*1.472])

func _corner_asset(parent:Node3D,id:String,at:Vector3,scale_factor:=1.,yaw:=.0) -> Node3D:
	if id.begins_with("ba_") or id.begins_with("kk_"):return Stage.furniture(parent,id,at,scale_factor,yaw)
	var model:=art.spawn(parent,id,at,scale_factor)
	model.rotation.y=yaw
	return model

func refresh_furniture(draft:Dictionary={}) -> void:
	world._clear(decor)
	furniture.clear()
	for spot:String in CORNERS:
		var local:Node3D=world._group(decor,spot.capitalize())
		local.position=CORNERS[spot]
		furniture[spot]=local
		var owner:String=draft.get(spot,town.club.displayed.get(spot,""))
		var yaw:float={"pages":.146,"music":-.146,"blooms":.634,"signal":-.612}[spot]
		if owner!="" and Club.supports(owner,spot):
			var id:String=Club.LOANS[owner][2]
			var s:float={"hina_dress":1.23,"arisu_maid":1.11,"mari_idol":1.086,"kazusa_band":1.188,
				"ako_dress":1.04,"noa_pajama":.961,"midori_maid":1.113,"kisaki":1.063}.get(owner,1.)
			_corner_asset(local,id,Vector3.ZERO,s,yaw)
		else:
			match spot:
				"pages":
					_corner_asset(local,"ba_loaded_bookcase",Vector3(-.28,0,-.315),1.162,yaw)
					_corner_asset(local,"kk_cozy_armchair",Vector3(.505,0,.315),.842,.394)
				"music":
					_corner_asset(local,"club_console",Vector3.ZERO,1.,-.257)
					_corner_asset(local,"evening_player",Vector3(.142,.679,-.027),1.266,-.332)
					_corner_asset(local,"club_drum",Vector3(-.531,.681,-.113),.644,.0)
				"blooms":
					_corner_asset(local,"club_console",Vector3.ZERO,1.,.332)
					for n in 3:_corner_asset(local,"club_bud%d"%n,Vector3((n-1)*.5,.683,-.166*(n-1)),.926,0.)
				"signal":
					_corner_asset(local,"kk_cozy_armchair",Vector3(.176,0,.181),1.196,-.79)
					_corner_asset(local,"club_book",Vector3(-.669,.087,-.576),.688,.2)

func sit(id:String,index:int) -> void:
	var at:Vector3=SEATS[index]
	var pupil:Actor=world._actor(self,id,at,1.529)
	pupil.collision_layer=0
	pupil.collision_mask=0
	pupil.rotation.y=atan2(-at.x*.623,.296-at.z)
	pupil.activity("watch",Vector3(0,1.212,.296))
	pupil.foot_contact_shadow.hide()
	pupil._set_pose_mode("sit_desk")
	seats[id]=pupil

func show_board(game:Table) -> void:
	if play!=null:world._replace(play)
	play=Play.new()
	play.name="ActivityTable"
	add_child(play)
	play.position=Vector3(0.,1.05,.251)
	play.load_game(world,game)
	for id in seats:
		var pupil:Actor=seats[id]
		pupil._set_pose_mode("play_piano" if game.activity=="music" else "sit_desk")
	table_shot()

func wide(instant:=false) -> void:
	corner=""
	focus="room"
	world._set_shot(Vector3(.0,1.441,.073),8.787,.566,-.043,instant)

func table_shot() -> void:
	focus="table"
	var high:=play!=null and play.game.activity in ["signal","blooms"]
	world._set_shot(Vector3(0,1.194,.252),4.13 if high else 4.273,1.135 if high else .826,.0,world.display.less_motion())

func closeup(key:String) -> void:
	if key not in CORNERS:return
	focus="corner"
	corner=key
	var center:Vector3=CORNERS[key]
	world._set_shot(center+Vector3(.0,1.02,.0),3.675,.401,-.309 if center.x>0 else .309,world.display.less_motion())

func company() -> void:
	focus="seats"
	if seats.is_empty():
		table_shot()
		return
	# Slide the stools in as the group stands up, then walk round the two
	# ends of the table. Sort by x so the classmates never pass through one
	# another. The outer two stay outside the table edge until behind it.
	var actors:=seats.values()
	actors.sort_custom(func(a,b):return a.position.x<b.position.x)
	var total:=actors.size()
	for i in total:
		var actor:Actor=actors[i]
		var origin:=actor.position
		var offset:float=i-(total-1)*.5
		var final:=Vector3(1.382*offset,.091,-1.877+.047*absf(offset))
		var corner:=Vector3(origin.x,.092,final.z) if absf(origin.x)>1.98 else origin.lerp(final,.421)
		lineup.append([actor,origin,corner,final])
		actor.break_for_next()
		actor.foot_contact_shadow.show()
	standing=0.
	portrait(0)

func portrait(index:int) -> void:
	var wide:bool=index==1
	var aim:=Vector3(.0,1.263,-.591) if not wide else Vector3(.0,1.302,-.353)
	world._set_shot(aim,4.623 if not wide else 6.786,.412 if not wide else .477,.0 if not wide else -.159,world.display.less_motion())

func _stand(dt:float) -> void:
	if lineup.is_empty() or grouped:return
	standing+=2. if world.display.less_motion() else dt
	var f:=smoothstep(.0,.469,standing)
	for index in chairs.size():
		var base:Vector3=SEATS[index]
		chairs[index].position=Vector3(base.x,.088,base.z).lerp(Vector3(base.x*.482,.088,base.z*.431),f)
	play.scale=Vector3.ONE*lerpf(1.,.759,f)
	play.position.z=lerpf(.251,.517,f)
	var walk:=smoothstep(.124,1.412,standing)
	for row:Array in lineup:
		var actor:Actor=row[0]
		var side:bool=absf(row[1].x)>1.98
		var place:Vector3=row[1].lerp(row[3],walk)
		if side:
			place=row[1].lerp(row[2],minf(1.,walk/.701))
			if walk>.701:place=row[2].lerp(row[3],(walk-.701)/.299)
		if walk>0. and walk<1.:actor.follow_trail(place,dt)
		if walk>=1.:
			actor.position=row[3]
			actor.activity("watch",Vector3(0.,1.734,9.))
			actor.set_emotion("happy")
			actor.rotation.y=actor._fixed_interact_yaw
	grouped=walk>=1.

func wave() -> void:
	for i in lineup.size():
		var actor:Actor=lineup[i][0]
		actor.play_oneshot_anim("greet" if i%2 else "cheer","react")

func tick(dt:float) -> void:
	elapsed+=dt
	if focus=="seats":_stand(dt)
	if play!=null:play.tick(dt)
	if world.display.less_motion():return
	for i in stage_lights.size():
		var pair:Array=stage_lights[i]
		pair[0].light_energy=pair[1]*(1.+.019*sin(elapsed*2.712+i*2.43))
	for row in fireflies:
		var a:=float(row[2])+elapsed*.47
		row[0].position=row[1]+Vector3(.219*cos(a*.637),.121*sin(a),.06*cos(a))
		row[0].scale=Vector3.ONE*(.831+.278*sin(2.03*a))

func close() -> void:
	if not is_instance_valid(world):return
	world._daytime=saved[4]
	world._rain.visible=saved[5]
	world._petals.visible=saved[6]
	world._dust.visible=saved[7]
	world.level.visible=saved[8]
	world.interior=saved[9]
	world._last_time_sample=-500.
	world._update_light()
	world._set_shot(saved[0],saved[1],saved[2],saved[3],true)
	world._replace(self)
