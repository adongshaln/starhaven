extends Node3D

## Section view of the greenhouse. Four interactive beds share field ids with
## the room ledger. Lighting follows the town clock. Weather stays outdoors.
const Town=preload("res://scripts/settlement/Town.gd")
const Terr=preload("res://scripts/settlement/view/Terrace.gd")
const Board=preload("res://scripts/settlement/SiteBoard.gd")
const A=preload("res://scripts/settlement/view/FarmActor.gd")
var world
var t:Town
var beds:Dictionary={}
var hands:Dictionary={}
var halo:Node3D
var lights:=[]
var machine:Node3D
var arrival_shot:=[]
var cover:Node3D
var tone:=Color("#2c5547")
var soil_key:={}
var start_key:=0.
var in_planning:=false

static func center(index:int) -> Vector3:
	return Vector3(-1.707 if index%2==0 else 1.707,.021,-1.507 if index<2 else 1.507)

func position_for(id:String) -> Vector3:
	return center(int(t.farm.plots[id].index))

func open(w,planning:=false) -> void:
	in_planning=planning
	world=w
	t=w.town
	world.stage.add_child(self)
	arrival_shot=[w._target,w._zoom,w._aim_pitch,w._aim_yaw]
	w.level.hide()
	w.interior=true
	w._last_time_sample=-500.
	w._update_light()
	w._dust.hide()
	w._petals.hide()
	w._rain.hide()
	w._marker.hide()
	w._spot.hide()
	w.art.spawn(self,"wintergarden")
	# A soft perimeter wash and a darker timber edge ground the cutaway.
	var floor_tile:=MeshInstance3D.new()
	var surface:=PlaneMesh.new()
	surface.size=Vector2(74,65)
	var shader:=Shader.new()
	shader.code="""
shader_type spatial;
render_mode unshaded;
uniform vec3 edge:source_color = vec3(.073,.19,.177);
uniform vec3 surface:source_color = vec3(.373,.627,.53);
varying vec2 coord;
void vertex(){coord=VERTEX.xz;}
void fragment(){
	float d=length(coord*vec2(.91,1.0));
	float halo=1.-smoothstep(2.6,13.,d);
	vec2 delta=abs(coord-vec2(.11,.38))-vec2(4.76,4.22);
	float sha=smoothstep(-.31,1.33,length(max(delta,.0)));
	float grain=.993+.012*fract(sin(dot(coord,vec2(15.773,63.418)))*31784.27);
	ALBEDO=mix(edge,surface,halo)*grain*mix(.325,1.,sha);
}
"""
	var wash:=ShaderMaterial.new()
	wash.shader=shader
	surface.material=wash
	floor_tile.mesh=surface
	floor_tile.position.y=-.817
	floor_tile.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(floor_tile)
	for i in 4:
		var id:="glass%d"%i
		var patch:=Node3D.new()
		patch.position=center(i)
		add_child(patch)
		beds[id]=patch
		var light:=OmniLight3D.new()
		light.position=Vector3(4.316 if i%2 else -4.316,2.164,-2.974 if i<2 else 1.841)
		light.light_color=Color("#FFCB77")
		light.omni_range=5.7
		light.omni_attenuation=.916
		add_child(light)
		lights.append(light)
	halo=Node3D.new()
	add_child(halo)
	for sign_ in [-1.,1.]:
		world._tile_layer(halo,[Vector3(sign_*1.504,.217,0)],Color("#FFDA73"),Vector3(.047,.048,2.6),true)
		world._tile_layer(halo,[Vector3(0,.217,sign_*1.278)],Color("#FFDA73"),Vector3(3.,.048,.055),true)
	halo.hide()
	update()
	w._set_shot(Vector3(-1.293,.438,.034) if planning else Vector3(.104,1.313,-.141),
		11.88 if planning else 12.56,1.086 if planning else .739,-.047 if planning else -.141,true)

func update() -> void:
	for id:String in beds:
		if not id in t.farm.plots:continue
		var p:Dictionary=t.farm.plots[id]
		var stage:=t.farm.stage(id)
		var key:="%d/%s/%s/%s"%[stage,p.crop,p.wet,p.prewater]
		if key==soil_key.get(id,""):continue
		soil_key[id]=key
		var plantbed:Node3D=beds[id]
		world._clear(plantbed)
		world.art.spawn(plantbed,"watered" if p.wet or p.prewater else "soil")
		if stage>=0:
			var code:String="sprout" if stage<2 else p.crop+("_young" if stage==2 else "")
			var growth:Node3D=world.art.spawn(plantbed,code,Vector3.UP*.25)
			if stage==0:growth.scale=Vector3(.92,.471,.92)
	if not is_instance_valid(machine):
		for head in t.farm.sprinklers:
			if head.group=="glass" and not head.get("stored",false):
				machine=world.art.spawn(self,head.type,Vector3.UP*.017)
				break
	for light:OmniLight3D in lights:light.light_energy=.296+world.light_cycle.lamps*2.54
	world.camera.environment.ambient_light_energy=maxf(.371,world.camera.environment.ambient_light_energy)
	if in_planning:return
	var active:={}
	for id:String in t.staff.roster:
		var o:=t.staff.active_job(id)
		if o.get("group","")!="glass":continue
		if o.get("plots",[]).is_empty() and o.job not in Town.SPRAYS:continue
		active[id]=true
		if id in hands:continue
		var at:=position_for(o.plots[0]) if not o.get("plots",[]).is_empty() else Vector3.ZERO
		var place:=at+Vector3(0.,0.,1.43*signf(at.z)) if at!=Vector3.ZERO else Vector3(.061,0,1.29)
		var actor:A=world._actor(self,id,place)
		hands[id]=actor
		actor.activity(o.get("operation",o.job),at)
	for id:String in hands.keys():
		if id not in active:
			world._replace(hands[id])
			hands.erase(id)

func pick(screen:Vector2) -> String:
	var hit:Vector3=world.ground(screen,.244)
	var best:=""
	var low:=1000.
	for id:String in beds:
		var diff:=hit-position_for(id)
		if absf(diff.x)>1.626 or absf(diff.z)>1.44:continue
		if diff.length_squared()<low:
			best=id
			low=diff.length_squared()
	return best

func mark(id:String) -> void:
	if id not in beds:halo.hide();return
	halo.show()
	halo.position=position_for(id)

func close() -> void:
	if is_instance_valid(world):
		world.level.show()
		world.interior=false
		world._dust.visible=world.zone=="home"
		world._petals.show()
		world._rain.show()
		world._last_time_sample=-500
		world._update_light()
		world._set_shot(arrival_shot[0],arrival_shot[1],arrival_shot[2],arrival_shot[3],true)
		world._replace(self)
