extends Node3D

## Tabletop cutaway. All parts of the live pot, simmering food, ladle and
## serving plate are independent meshes lit by the town clock and hearth.
const Meals=preload("res://scripts/settlement/Meals.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const POT:=Vector3(0,1.058,.832)
const DISH:=Vector3(1.479,1.007,1.036)
const COOK:=Vector3(1.057,.308,-.327)
var host
var t:Town
var pot:Node3D
var pan:Node3D
var pancake:Node3D
var spatula:Node3D
var flipping:=false
var turn:=0.
var face:=1
var recipe_bases:={}
var food:Node3D
var contents:Node3D
var spoon:Node3D
var board:Node3D
var plate:Node3D
var flames:OmniLight3D
var lamp:OmniLight3D
var hand
var chef:=""
var before:=[]
var clock:=0.
var heat:=.11
var steam:=[]
var sparks:=[]
var cooking:=false
var previous:=""
var stir:=.0
var angle:=0.
var smoke:GPUParticles3D
var puff:GPUParticles3D
var plated:=false
var vapor:ShaderMaterial
var daylight:=Color("#FFF3C7")

func open(view) -> void:
	host=view
	t=host.town
	before=[view._target,view._zoom,view._aim_pitch,view._aim_yaw]
	view.stage.add_child(self)
	view.level.hide()
	view.interior=true
	view._last_time_sample=-500.
	view._update_light()
	view._marker.hide()
	view._spot.hide()
	view._dust.hide()
	view._petals.hide()
	view._rain.hide()
	_underlay()
	host.art.spawn(self,"cooking_house")
	pot=host.art.spawn(self,"stockpot",POT)
	contents=host._group(pot,"Contents")
	contents.position=Vector3.UP*.391
	food=host.art.spawn(contents,"broth")
	for flavor in ["corn_broth","daikon_broth","grain_broth"]:
		var soup:Node3D=host.art.spawn(contents,flavor)
		recipe_bases[flavor]=soup
		soup.hide()
	pan=host.art.spawn(self,"griddle",POT)
	pancake=host.art.spawn(pan,"pancake",Vector3.UP*.119)
	spatula=host.art.spawn(pan,"spatula",Vector3(.29,.161,.0))
	pan.hide()
	spoon=host.art.spawn(pot,"ladle",Vector3(.073,.389,.0))
	plate=host._group(self,"TastingBoard")
	board=host._group(self,"MiseEnPlace")
	_firelight()
	_steam()
	_duty()
	view._set_shot(Vector3(.0,1.292,.133),6.017,.497,-.033,true)

func _underlay() -> void:
	var bg:=MeshInstance3D.new()
	var mesh:=PlaneMesh.new()
	mesh.size=Vector2(88.,89.)
	bg.mesh=mesh
	bg.position.y=-.64
	bg.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bg)
	var program:=Shader.new()
	program.code="""
shader_type spatial;
render_mode unshaded;
varying vec2 p;
void vertex(){p=VERTEX.xz;}
void fragment(){
	vec3 shade=vec3(.012,.049,.045);
	vec3 light=vec3(.116,.29,.215);
	float spread=length(p*vec2(.86,1.13));
	vec2 d=abs(p-vec2(-.17,.52))-vec2(3.2,2.28);
	float shadow=mix(.22,1.,smoothstep(-.064,1.71,length(max(d,0.))));
	float v=sin(p.x*1.92+.027*TIME)*cos(p.y*.676+.052*TIME);
	ALBEDO=mix(shade,light,1.-smoothstep(1.,8.2,spread))*shadow*(.98+.066*v);
}
"""
	var wash:=ShaderMaterial.new()
	wash.shader=program
	mesh.material=wash

func _firelight() -> void:
	for x in [-1.922,1.922]:
		var glow:OmniLight3D=host._illuminate(self,Vector3(x,2.204,-.315),Color("#FFD195"),3.427,1.,false)
		glow.light_energy=.706+host.light_cycle.lamps*1.15
		glow.light_cull_mask=3
	flames=host._illuminate(self,Vector3(.038,.578,1.847),Color("#FF9237"),2.546,1.,false)
	lamp=host._illuminate(self,Vector3(.233,1.707,2.289),daylight,4.073,1.,false)
	lamp.light_cull_mask=3
	lamp.light_energy=.496+host.light_cycle.lamps*1.41
	var backdrop:OmniLight3D=host._illuminate(self,Vector3(.07,2.021,-1.45),Color("#F4D293") if t.minute>=1020 else Color("#BDE9E5"),2.823,1.,false)
	backdrop.light_energy=.383+host.light_cycle.lamps*.39
	for i in 8:
		var ember:=MeshInstance3D.new()
		var mesh:=SphereMesh.new()
		mesh.radius=.037
		mesh.height=.149
		mesh.radial_segments=8
		mesh.rings=5
		mesh.material=host.art.light
		ember.mesh=mesh
		ember.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ember.position=Vector3(.083*(i-3.5),.425,1.612)
		add_child(ember)
		sparks.append(ember)

func _steam() -> void:
	smoke=host._particles(28,Vector3(.296,.021,.235),Vector3(.063,.16,.0),Vector3(.026,.47,-.059),1.534,Color(1.,.967,.88,.61),.063)
	var vapor_shader:=Shader.new()
	vapor_shader.code="""
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled;
void fragment(){
	float rim=abs(dot(normalize(NORMAL),normalize(VIEW)));
	ALBEDO=vec3(1.,.947,.86);
	ALPHA=smoothstep(.1,.91,rim)*.117;
}
"""
	vapor=ShaderMaterial.new()
	vapor.shader=vapor_shader
	smoke.reparent(self,false)
	smoke.position=POT+Vector3.UP*.477
	puff=host._particles(21,Vector3(.24,.021,.184),Vector3(.0,.047,-.043),Vector3(.039,.357,.021),1.4,Color(1.,.961,.83,.533),.042)
	puff.reparent(self,false)
	puff.position=DISH+Vector3.UP*.362
	puff.emitting=false
	for plume:GPUParticles3D in [smoke,puff]:
		var soft:=SphereMesh.new()
		soft.radius=.095 if plume==smoke else .07
		soft.height=soft.radius*2.36
		soft.rings=4
		soft.radial_segments=8
		soft.material=vapor
		plume.draw_pass_1=soft
	var color:=StandardMaterial3D.new()
	color.albedo_color=Color("#FFE5A0")
	color.roughness=.239
	for i in 17:
		var b:=MeshInstance3D.new()
		var orb:=SphereMesh.new()
		orb.radius=.035
		orb.height=.065
		orb.rings=4
		orb.radial_segments=7
		orb.material=color
		b.mesh=orb
		b.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		contents.add_child(b)
		b.position=Vector3(.442*sin(1.576*i),.024,.419*cos(2.036*i)).limit_length(.469)
		steam.append(b)

func _duty() -> void:
	var guests:=[]
	for id:String in t.staff.roster:
		if t.sea.fed_today(id,t.day) or t.staff.pupils[id].stop or not t.staff.strike.is_empty():continue
		var task:=t.staff.active_job(id)
		if task.get("job","")=="chef":
			chef=id
			break
		if task.is_empty() or task.job=="rest":
			if t.staff.pupils[id].warn or t.minute>=1320:continue
			if C.student_interest(id)=="料理":guests.push_front(id)
			else:guests.append(id)
	if chef=="" and not guests.is_empty():chef=guests[0]
	if chef=="":return
	hand=host._actor(self,chef,COOK,1.817)
	hand.activity("tea",Vector3(.807,1.31,1.473))
	hand.rotation.y=-.21

func recipe(id:String) -> void:
	if previous==id and not plated:return
	previous=id
	flipping=false
	face=1
	var fry:=id in ["roll","bento","lantern","jam_roll"]
	pot.visible=not fry
	pan.visible=fry
	pancake.visible=id=="roll"
	spatula.visible=id=="roll"
	if pan.has_node("Toasting"):host._replace(pan.get_node("Toasting"))
	if fry and id!="roll":
		var dish:Node3D=host.art.spawn(pan,{"lantern":"pumpkin_dish","jam_roll":"jam_roll"}.get(id,"lunch"),Vector3.UP*.063,.924 if id!="bento" else 1.664)
		dish.name="Toasting"
	var base:String={"porridge":"grain_broth","winter":"daikon_broth","summer":"corn_broth","peach_bowl":"grain_broth","citrus_pot":"corn_broth","apple_stew":"daikon_broth"}.get(id,"broth")
	food.visible=base=="broth"
	for flavor in recipe_bases:recipe_bases[flavor].visible=flavor==base
	smoke.position=POT+Vector3.UP*(.231 if fry else .477)
	plated=false
	host._clear(board)
	host._clear(plate)
	var spec:Dictionary=Meals.MENU[id]
	var j:=0
	for key in spec.items:
		var at:=Vector3(-1.691+.205*j,1.061,.893+.082*cos(j*2.313))
		if key in C.CROPS or key in t.preserves.BATCHES:
			var item:Node3D=host.art.spawn(board,C.packaged(key),at,.594)
			var extents:AABB=host.Models.bounds(item)
			var factor:=.381/maxf(.069,extents.size[extents.get_longest_axis_index()])
			item.scale*=factor
			extents=host.Models.bounds(item)
			item.position.y+=1.063-extents.position.y
			item.rotation.y=.991*(j-1)
		else:host.art.spawn(board,"lunch" if key=="bread" else "seed_sack",at,.824)
		j+=1
	var sample:Node3D=host.art.spawn(plate,spec.art,DISH,.737)
	sample.rotation.y=.141
	puff.emitting=false

func _feed(node:Node3D,delay:float) -> void:
	var from:=node.position
	var original:=node.scale
	var tween:=node.create_tween()
	tween.tween_interval(delay)
	tween.tween_method(func(u:float) -> void:
		node.position=from.lerp(POT+Vector3.UP*.481,u)+Vector3.UP*.66*sin(u*PI)
		node.rotation.z=u*3.91
		node.scale=original*(1.-.994*smoothstep(.641,1.,u))
	,.0,1.,.479)
	tween.tween_callback(node.hide)

func begin() -> void:
	cooking=true
	plated=false
	heat=.32
	stir=1.
	board.show()
	host._clear(plate)
	var n:=0
	for item:Node3D in board.get_children():
		_feed(item,.103*n)
		n+=1
	if is_instance_valid(hand):
		hand.set_emotion("happy")
		hand.activity("watch",Vector3(.533,1.618,1.546))
	host._set_shot(Vector3(.0,1.473,.886),4.397,.528,-.057)

func beat(step:int) -> void:
	stir=1.081
	if previous=="roll" and step==1:
		flipping=true
		turn=0.
	if is_instance_valid(hand):hand.play_oneshot_anim("nod","react")

func finish(gold:bool) -> void:
	cooking=false
	plated=true
	heat=.18
	stir=1.7
	board.hide()
	host._clear(plate)
	var entree:Node3D=host.art.spawn(plate,Meals.MENU[previous].art,DISH+Vector3.UP*.45,.345)
	var show_food:=entree.create_tween().set_parallel(true)
	show_food.tween_property(entree,"scale",Vector3.ONE*.89,.534).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	show_food.tween_property(entree,"position",DISH,.471).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	puff.emitting=previous!="bento"
	if gold:host.art.spawn(plate,"morning_star",DISH+Vector3.UP*.468,.452)
	if is_instance_valid(hand):
		hand.activity("watch",Vector3(1.17,1.46,2.439))
		hand.play_oneshot_anim("greet","react")
	host._set_shot(Vector3(.511,1.352,.897),4.64,.434,-.074)

func reset() -> void:
	cooking=false
	heat=.11
	plated=false
	board.show()
	previous=""
	if is_instance_valid(hand):hand.activity("tea",Vector3(.807,1.31,1.473))
	host._set_shot(Vector3(.0,1.292,.133),6.017,.497,-.033)

func _process(dt:float) -> void:
	if not is_instance_valid(spoon):return
	clock+=dt
	if pan.visible:
		if flipping:
			turn=minf(1.,turn+dt*1.723)
			if turn>=1.:
				flipping=false
				face=-1
		var u:=turn if flipping else (1. if face<0 else .0)
		pancake.rotation.z=u*PI
		pancake.position.y=.116+.427*4.*u*(1.-u)
		spatula.rotation.z=.114+.13*sin(clock*3.)+.367*sin(u*PI)
		spatula.position.x=.332-.128*sin(clock*1.47)
		spatula.position.z=.146*cos(clock*1.47)
	stir=move_toward(stir,.0,dt)
	angle+=dt*(.384+1.961*heat+2.82*stir)
	contents.position.y=.392+.011*sin(clock*(2.+heat*9.))
	contents.rotation.y=angle*.51
	spoon.position=Vector3(.281*cos(angle),.361+.041*sin(angle*2.1),.273*sin(angle))
	spoon.rotation=Vector3(.248*sin(angle),-angle,.073+.226*cos(angle*.896))
	for j in steam.size():
		var b:MeshInstance3D=steam[j]
		var fraction:=fposmod(clock*(.782+heat*2.641)+j*.685,1.)
		var size:=.12+.842*sin(fraction*PI)*(.366+heat)
		b.scale=Vector3(size,size*.638,size)
		b.position.y=.016+.121*heat*fraction
	flames.light_energy=.49+heat*1.66+.117*sin(clock*23.)
	for j in sparks.size():
		var ember:Node3D=sparks[j]
		ember.scale.y=.88+(1.+.49*sin(clock*13.+j*1.27))*(.821+heat)
	smoke.amount_ratio=.24+.76*heat

func close() -> void:
	if is_instance_valid(host):
		host.level.show()
		host.interior=false
		host._dust.visible=host.zone=="home"
		host._petals.show()
		host._rain.show()
		host._last_time_sample=-500
		host._update_light()
		host._set_shot(before[0],before[1],before[2],before[3],true)
		host._replace(self)
