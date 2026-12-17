extends Node3D

const Ledger = preload("res://scripts/sim/ValleyState.gd")
const Models = preload("res://scripts/world/ValleyModels.gd")
const LightCycle = preload("res://scripts/world/TownLighting.gd")
const Sim = preload("res://scripts/sim/LifeSimEngine.gd")
const ALTAR := Vector3(0.56,0,0.15)
const BRIDGE := Vector3(9.96,0,0)
const HOME := Vector3(-0.42,0.22,0.12)
const MAX_ZOOM := 19.55
const STARTS := {
	"arisu_maid": Vector3(-4.27,0,1.32),
	"hina_dress": Vector3(-2.83,0,-2.35),
	"ako_dress": Vector3(2.84,0,-0.96),
	"hoshino": Vector3(1.41,0,4.24),
}
const STOPS := [Vector3(-7.2,0,1.32),Vector3(-1.36,0,4.4),Vector3(-5.58,0,-2.5),
	Vector3(3.7,0,-2.28),Vector3(5.75,0,.12),Vector3(.11,0,3.87),Vector3(2.91,0,1.82)]
var sim: Sim
var state: Ledger
var models := Models.new()
var light_cycle := LightCycle.new()
var camera: Camera3D
var sun: DirectionalLight3D
var gem: Node3D
var ring: Node3D
var aura: OmniLight3D
var blades: Node3D
var spill: ShaderMaterial
var _lanterns: Array[OmniLight3D] = []
var _front_lights: Dictionary = {}
var _time := 0.0
var _revision := -1
var _focus := HOME
var _target := HOME
var _zoom := 16.0
var _distance := 16.0
var _yaw := -0.16
var _pitch := 0.79
var _weather := ""
var _dust: GPUParticles3D
var _rain: GPUParticles3D
var _petals: GPUParticles3D
var _marker: MeshInstance3D
var _spot: MeshInstance3D
var _plots: Array[Node3D] = []
var _stamps: Array[String] = []
var sites: Dictionary = {}
var _site_bounds: Dictionary = {}
var students: Dictionary = {}
var _wander_timers: Dictionary = {}
var region: NavigationRegion3D
var _burst := 0.0
var _pending_build := ""
var _last_time_sample := -100.0


static func plot_pos(i: int) -> Vector3:
	return Vector3(-8.60 + (i%3)*2.9,0.0,-.20 + floorf(i/3.0)*3.07)


func setup(engine: Sim, env: Environment) -> void:
	name = "StargrainValley"
	sim = engine
	state = sim.valley
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.environment = env.duplicate()
	camera.near = 0.2
	camera.far = 95.0
	add_child(camera)
	camera.make_current()
	overview()
	_focus = _target
	_distance = _zoom
	_position_camera()
	models.spawn(self,"valley")
	models.spawn(self,"altar",ALTAR)
	gem = models.spawn(self,"heartstone",ALTAR+Vector3.UP*2.39)
	ring = models.spawn(self,"corona",gem.position)
	_make_river()
	_make_lights()
	_make_weather()
	_make_marker()
	_make_navigation()
	for i in 9:
		var root := Node3D.new()
		root.position = plot_pos(i)
		add_child(root)
		_plots.append(root)
		_stamps.append("")
	update_layout()
	for aid: String in STARTS:
		var student := ChibiAgent.new()
		student.agent_id = aid
		student.character_profile = sim.profiles[aid].duplicate()
		student.character_profile.target_body_height = 1.28
		student.position = STARTS[aid]
		student.rotation.y = 0.10
		student.walk_pace_scale = 0.67
		add_child(student)
		student.set_bubble("")
		students[aid] = student
		_wander_timers[aid] = 4.0 + students.size() * 2.8
	state.action.connect(_action)
	_update_light()


func _make_river() -> void:
	var river := MeshInstance3D.new()
	var water := PlaneMesh.new()
	water.size = Vector2(10,44)
	river.mesh = water
	river.position = Vector3(10.0,-.246,0)
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode cull_disabled;
void fragment() {
	vec2 p = UV * vec2(10.,44.);
	float a = sin(p.x*5.2 + sin(p.y*2.5 - TIME*1.4)*2.4 + TIME);
	float b = cos(p.y*15. - TIME*3. + 1.4*a);
	float ripple = smoothstep(1.63, 1.94, a+b);
	ALBEDO = mix(vec3(.025,.32,.34),vec3(.08,.6,.60),0.52+0.36*a)+ripple*vec3(.22,.35,.39);
	NORMAL = normalize(NORMAL + vec3(a*.045,b*.026,.0));
	ROUGHNESS = .27;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	river.material_override = mat
	river.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(river)


func _make_lights() -> void:
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.shadow_bias = .014
	sun.shadow_normal_bias = .40
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 52.0
	add_child(sun)
	spill = LightCycle.make_spill_material()
	for xz: Vector2 in [Vector2(-10.5,-1.66),Vector2(-10.5,7.62),Vector2(-1.61,7.62),Vector2(6.57,5.92), Vector2(2.07,2.63),Vector2(2.15,-2.43),Vector2(-2.09,-2.71),Vector2(7.41,-1.73)]:
		LightCycle.pool(self,spill,Vector3(xz.x,.094,xz.y),Vector2(4.6,4.6))
		_lanterns.append(_lamp(Vector3(xz.x,1.98,xz.y),Color("#ffcc87"),5.1))
	aura = _lamp(ALTAR+Vector3.UP*2.1,Color("#51ffe6"),3.85)
	# The six lanterns on the new bridge follow the arch of the deck.
	for side in [-1.15,1.15]:
		for offset in [-2.48,0.0,2.48]:
			var y := 1.39 if offset == 0.0 else 1.20
			_lanterns.append(_lamp(BRIDGE+Vector3(offset,y,side),Color("#ffbf76"),2.42))
	_front_lights.kitchen = _lamp(Vector3(4.64,1.2,4.14),Color("#ffad54"),4.6)
	for key: String in Ledger.PLANS:
		if key == "kitchen": continue
		_front_lights[key] = _lamp(Ledger.PLANS[key].pos+Vector3(0,1.9,1.95),Color("#ffc07c"),4.0)


func _lamp(pos: Vector3, tint: Color, radius: float) -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.light_color = tint
	lamp.position = pos
	lamp.omni_range = radius
	lamp.omni_attenuation = .84
	lamp.light_energy = .0
	add_child(lamp)
	return lamp


func _make_weather() -> void:
	_dust = _particles(52, Vector3(1.0,.025,1.0), Vector3.ZERO, Vector3(0,.64,0),3.2,Color("#ffdf78"),.06)
	_dust.position = ALTAR + Vector3.UP*.78
	_rain = _particles(1700,Vector3(14,.20,12),Vector3(-1,-5,0),Vector3(-1,-9,0),1.19,Color("#badcef"),.021)
	_rain.position = Vector3.UP*8.0
	var drop := BoxMesh.new()
	drop.size = Vector3(.012,.23,.012)
	drop.material = _rain.draw_pass_1.material
	_rain.draw_pass_1 = drop
	_petals = _particles(510,Vector3(15,.7,12),Vector3(0,-.42,0),Vector3(.83,-.65,.23),5.5,Color("#ffb7cf"),.112)
	_petals.position = Vector3.UP*6.5
	_rain.emitting = false
	_petals.emitting = false


func _particles(count: int, extent: Vector3, gravity: Vector3, speed: Vector3, lifetime: float, tint: Color, radius: float) -> GPUParticles3D:
	var fx := GPUParticles3D.new()
	fx.amount = count
	fx.lifetime = lifetime
	fx.visibility_aabb = AABB(Vector3(-18,-13,-18),Vector3(36,29,36))
	var mat := ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	mat.emission_box_extents = extent
	mat.direction = speed.normalized()
	mat.spread = 3 if count > 1000 else 34
	mat.initial_velocity_min = speed.length()*.81
	mat.initial_velocity_max = speed.length()*1.2
	mat.gravity = gravity
	mat.scale_min = .46
	mat.scale_max = 1
	mat.scale_curve = CurveTexture.new()
	var curve := Curve.new()
	curve.add_point(Vector2(0,0))
	curve.add_point(Vector2(.14,1))
	curve.add_point(Vector2(.75,.87))
	curve.add_point(Vector2(1,0))
	mat.scale_curve.curve = curve
	fx.process_material = mat
	fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mesh := SphereMesh.new()
	mesh.radius = radius*.5
	mesh.height = radius
	mesh.radial_segments = 6
	mesh.rings = 3
	var paint := StandardMaterial3D.new()
	paint.albedo_color = tint
	paint.emission_enabled = true
	paint.emission = tint
	paint.emission_energy_multiplier = 1.7 if count < 100 else .43
	mesh.material = paint
	fx.draw_pass_1 = mesh
	add_child(fx)
	return fx


func _update_light() -> void:
	var weather := sim.get_weather_id()
	if absf(_last_time_sample-sim.game_minutes)<.15 and _weather == weather: return
	_last_time_sample = sim.game_minutes
	light_cycle.sample(sim.game_minutes/60.0,weather,camera.environment)
	sun.rotation_degrees = light_cycle.angle
	sun.light_color = light_cycle.key_color
	sun.light_energy = light_cycle.key_power
	sun.shadow_opacity = .84-light_cycle.cloud*.48
	sun.shadow_blur = 1.15+light_cycle.cloud*1.5
	models.update(light_cycle.lamps)
	spill.set_shader_parameter("strength",light_cycle.lamps*.33)
	spill.set_shader_parameter("wet",light_cycle.wet)
	for lamp in _lanterns:
		lamp.light_energy = .76 * light_cycle.lamps
		lamp.visible = lamp.light_energy > .001
	for key: String in _front_lights:
		var lamp: OmniLight3D = _front_lights[key]
		if key == "kitchen":
			lamp.light_energy = .13 + 1.72 * light_cycle.lamps
		else:
			lamp.light_energy = 1.24 * light_cycle.lamps if key in state.built else 0.0
	if weather != _weather:
		_weather = weather
		_rain.emitting = weather == "rainy"
		_petals.emitting = weather == "sakura"
		for student: ChibiAgent in students.values():
			student.set_umbrella_active(_rain.emitting, student.character_profile.accent_color)


func _make_navigation() -> void:
	# A shared, indexed ground mesh with alleys between furrows. Buildings
	# occupy the same reservation before and after construction.
	region = NavigationRegion3D.new()
	var nav := NavigationMesh.new()
	nav.cell_size = .05
	nav.cell_height = .05
	var vertices := PackedVector3Array()
	var width := 74
	var depth := 48
	var origin := Vector3(-9.75,0,-3.25)
	for row in depth+1:
		for col in width+1:
			vertices.append(origin + Vector3(col*.25,0,row*.25))
	nav.vertices = vertices
	for row in depth:
		for col in width:
			var p := origin + Vector3((col+.5)*.25,0,(row+.5)*.25)
			if p.distance_to(ALTAR)<2.03 or (p.z > 2.16 and p.z < 6.3 and p.x>1.87) or p.x>7.35: continue
			var field := false
			for i in 9:
				var d := p-plot_pos(i)
				if absf(d.x) < 1.17 and absf(d.z)<1.22:
					field = true
					break
			if field: continue
			var k := row*(width+1)+col
			nav.add_polygon(PackedInt32Array([k,k+1,k+width+2,k+width+1]))
	region.navigation_mesh = nav
	add_child(region)


func _make_marker() -> void:
	_marker = MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(2.59,.065,2.52)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color("#ffec95")
	mesh.material = mat
	_marker.mesh = mesh
	_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_marker.hide()
	add_child(_marker)
	_spot = MeshInstance3D.new()
	var circle := TorusMesh.new()
	circle.inner_radius = 1.21
	circle.outer_radius = 1.274
	circle.material = mat
	_spot.mesh = circle
	_spot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_spot.hide()
	add_child(_spot)


func _replace(old: Node3D) -> void:
	if is_instance_valid(old):
		old.get_parent().remove_child(old)
		old.queue_free()


func update_layout() -> void:
	if _revision == state.revision: return
	_revision = state.revision
	for key: String in Ledger.PLANS:
		var plan: Dictionary = Ledger.PLANS[key]
		var which: String = key if key in state.built else plan.old
		var old: Node3D = sites.get(key)
		if old != null and old.get_meta("asset") == which: continue
		_replace(old)
		var building := models.spawn(self,which,plan.pos)
		building.set_meta("asset",which)
		sites[key] = building
		# Measure the delivered mesh at full size, before the construction tween.
		_site_bounds[key] = Models.bounds(building).grow(.06)
		_last_time_sample = -100.0
		if which == "mill":
			blades = models.add_blades(building)
		if _pending_build == key:
			_pending_build = ""
			building.scale = Vector3.ONE*.15
			building.create_tween().tween_property(building,"scale",Vector3.ONE,.65).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			_confetti(plan.pos + Vector3.UP*1.55)
	for i in 9:
		var plot := state.plots[i]
		var stage := state.stage(i)
		var stamp := "%s%d" % [plot.get("crop",""),stage]
		if _stamps[i] == stamp: continue
		_stamps[i] = stamp
		var parent := _plots[i]
		for child in parent.get_children(): _replace(child)
		if stage == -2:
			models.spawn(parent,"meadow")
			continue
		models.spawn(parent,"watered" if stage >= 1 else "soil")
		if stage < 0: continue
		var asset: String = "sprout" if stage < 2 else plot.crop
		var young := str(plot.crop)+"_young"
		if stage == 2 and ResourceLoader.exists(Models.BASE + young + ".glb"):
			asset = young
		var plant := models.spawn(parent,asset,Vector3.UP*.25)
		if stage < 3 and asset != young: plant.scale.y = [.35,1.0,.59][stage]
		if stage == 3:
			var flecks := _particles(14,Vector3(1.04,.13,.97),Vector3.ZERO,Vector3.UP*.41,1.66,Color("#fff18b"),.094)
			flecks.reparent(parent,false)
			flecks.position = Vector3.UP*.97
		if stage >= 1:
			var target := plant.scale
			plant.scale.y *= .65
			plant.create_tween().tween_property(plant,"scale",target,.43).set_trans(Tween.TRANS_SINE)


func _confetti(pos: Vector3) -> void:
	var sparkle := _particles(90,Vector3(.94,.13,.91),Vector3.DOWN*3.7,Vector3.UP*3.6,1.5,Color("#ffcc48"),.145)
	sparkle.position = pos
	sparkle.one_shot = true
	sparkle.explosiveness = .96
	sparkle.finished.connect(sparkle.queue_free)
	sparkle.restart()


func _action(kind: String, data: Dictionary) -> void:
	if kind == "build": _pending_build = data.key
	update_layout()
	var worker := state.leader if str(data.get("worker","")).is_empty() else str(data.worker)
	match kind:
		"sow","harvest","water","irrigate":
			var p := plot_pos(data.plot)
			if kind in ["water","irrigate"]:
				_water(p)
			if kind == "harvest":
				_fly(data.crop,p+Vector3.UP*.61,p+Vector3(.36,1.13,1.26))
			_walk(worker,p+Vector3.BACK*1.53,p)
		"offer":
			var finish := ALTAR+Vector3.UP*2.06
			for n in mini(5,data.count):
				_fly(data.crop,ALTAR+Vector3((n-1.5)*.51,.84,1.46),finish,n*.078)
			_burst = 1.34
			_confetti(finish)
			_walk(worker,ALTAR+Vector3(1.9,0,1.34),ALTAR)
		"meal":
			for i in students.size():
				var dest := Vector3(1.25+i*.49,0,2.18 if i>1 else 3.14+i*.71)
				_walk(students.keys()[i],dest,Ledger.PLANS.kitchen.pos)
			_confetti(Ledger.PLANS.kitchen.pos+Vector3.UP*.91)
		"build":
			var plan: Dictionary = Ledger.PLANS[data.key]
			_walk(plan.anchor,Vector3(plan.pos.x,0,-2.52) if data.key!="kitchen" else Vector3(3.84,0,1.66),plan.pos)
			if data.key == "hall":
				for n in 7: _confetti(Vector3(-6+n*2.0,2,-2.51))
		"leader":
			students[worker].play_oneshot_anim("greet","cheer")


func _fly(crop: String, start: Vector3, finish: Vector3, delay := 0.0) -> void:
	var sample := models.spawn(self,"sample_"+crop,start,.82)
	var t := sample.create_tween()
	t.tween_interval(delay)
	t.tween_method(func(u: float) -> void:
		sample.position = start.lerp(finish,u) + Vector3.UP * (1.52*sin(u*PI))
		sample.rotation.y = u*4.0
		sample.scale = Vector3.ONE * (.82-.8*smoothstep(.71,1.0,u))
	,0.0,1.0,.77)
	t.tween_callback(sample.queue_free)


func _water(p: Vector3) -> void:
	var can := models.spawn(self,"watering_can",p+Vector3(-.58,1.78,0),1.36)
	var droplets := _particles(50,Vector3(.28,.15,.23),Vector3.DOWN*4.2,Vector3(.76,-1.67,0),.61,Color("#80e6ff"),.105)
	droplets.position = p+Vector3(.18,1.51,0)
	var tween := can.create_tween()
	tween.tween_property(can,"rotation:z",-1.04,.22)
	tween.tween_interval(.48)
	tween.tween_property(can,"rotation:z",0.0,.23)
	tween.tween_callback(can.queue_free)
	var flow := droplets.create_tween()
	flow.tween_interval(.76)
	flow.tween_callback(droplets.set_emitting.bind(false))
	flow.tween_interval(.64)
	flow.tween_callback(droplets.queue_free)


func _walk(id: String, dest: Vector3, look: Vector3) -> void:
	var student: ChibiAgent = students[id]
	_wander_timers[id] = 8.0
	student.walk_to_point_and_callback(dest,look,func(arrived: bool) -> void:
		if arrived: student.play_oneshot_anim("greet","react")
	, "valley_work")


func tick(delta: float, speed: float, can_roam: bool) -> void:
	_time += delta
	update_layout()
	_update_light()
	gem.rotate_y(delta*.85)
	gem.position.y = 2.45 + sin(_time*2)*.114
	ring.rotate_y(-delta*.65)
	ring.rotation.z = sin(_time*1.65)*.24
	_burst = maxf(0, _burst-delta)
	aura.light_energy = .74 + light_cycle.lamps * 1.3 + .14*sin(_time*2) + _burst*2.25
	gem.scale = Vector3.ONE * (1.0+.20*_burst)
	if is_instance_valid(blades): blades.rotate_z(-delta*.672)
	for aid: String in students:
		var agent: ChibiAgent = students[aid]
		agent.time_scale = speed
		if not can_roam or agent._is_moving: continue
		_wander_timers[aid] -= delta * speed
		if _wander_timers[aid] <= 0.0:
			_wander_timers[aid] = randf_range(7.0,16.0)
			var next: Vector3 = STOPS.pick_random()
			agent.move_to(next,ALTAR,"garden","wander")
	var smooth := 1.0-exp(-delta*8.6)
	_focus = _focus.lerp(_target,smooth)
	_distance = lerpf(_distance,_zoom,smooth)
	_position_camera()


func _position_camera() -> void:
	var dir := Vector3(sin(_yaw)*cos(_pitch),sin(_pitch),cos(_yaw)*cos(_pitch))
	camera.position = _focus + dir * 35.0
	camera.look_at(_focus,Vector3.UP)
	var size := get_viewport().get_visible_rect().size
	camera.size = _distance * maxf(1,1.57*size.y/maxf(1,size.x))


func focus(p: Vector3, size := 12.5) -> void:
	_target = Vector3(clampf(p.x,-8,8),.22,clampf(p.z,-5.6,5.7))
	_zoom = size


func overview() -> void:
	# Leave space for the journal above the mill and keep the bridge in view.
	if "hall" in state.built or "mill" in state.built or "barn" in state.built:
		focus(Vector3(-2.08,.22,-.55),MAX_ZOOM)
	else:
		focus(Vector3(-1.0,.22,-.05),17.8)


func pan(by: Vector2) -> void:
	var movement := Vector3(by.x,0,by.y).rotated(Vector3.UP,_yaw)
	focus(_target+movement,_zoom)


func zoom(amount: float) -> void:
	_zoom = clampf(_zoom+amount,6.7,MAX_ZOOM)


func hover(id: String) -> void:
	_marker.visible = id.begins_with("plot")
	_spot.visible = id == "altar" or sites.has(id)
	if _marker.visible: _marker.position = plot_pos(int(id.substr(4)))+Vector3.UP*.102
	if _spot.visible:
		_spot.position = (ALTAR if id == "altar" else Ledger.PLANS[id].pos) + Vector3.UP*.124
		_spot.scale = Vector3.ONE*(1.55 if id == "altar" else 1.37)


func pick(screen: Vector2) -> String:
	var ray := camera.project_ray_origin(screen)
	var dir := camera.project_ray_normal(screen)
	var ground: Vector3 = Plane(Vector3.UP,.22).intersects_ray(ray,dir)
	for id: String in students:
		var foot: Vector2 = camera.unproject_position(students[id].position)
		var head: Vector2 = camera.unproject_position(students[id].position + Vector3.UP*1.24)
		if Geometry2D.get_closest_point_to_segment(screen,foot,head).distance_to(screen) < maxf(12,foot.distance_to(head)*.36):
			return id
	for i in 9:
		var d := ground-plot_pos(i)
		if absf(d.x)<1.31 and absf(d.z)<1.28: return "plot%d"%i
	if ground.distance_to(ALTAR)<1.87 or AABB(ALTAR-Vector3(.85,0,.85),Vector3(1.7,3.26,1.7)).intersects_ray(ray,dir)!=null:
		return "altar"
	if absf(ground.x-BRIDGE.x)<2.4 and absf(ground.z)<1.4: return "bridge"
	for key: String in _site_bounds:
		var box: AABB = _site_bounds[key]
		if box.intersects_ray(ray,dir)!=null: return key
	return ""
