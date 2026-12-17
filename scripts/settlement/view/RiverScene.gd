extends Node3D

const Models = preload("res://scripts/world/ValleyModels.gd")
const LightCycle = preload("res://scripts/world/TownLighting.gd")
const Sim = preload("res://scripts/sim/LifeSimEngine.gd")
const ALTAR := Vector3(0.56,0,0.15)
const HOME := Vector3(-0.42,0.22,0.12)
var sim: Sim
var models := Models.new()
var light_cycle := LightCycle.new()
var camera: Camera3D
var sun: DirectionalLight3D
var gem: Node3D
var ring: Node3D
var aura: OmniLight3D
var blades: Node3D
var spill: ShaderMaterial
var _time := 0.0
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
var sites: Dictionary = {}
var _site_bounds: Dictionary = {}
var students: Dictionary = {}
var _wander_timers: Dictionary = {}
var region: NavigationRegion3D
var _burst := 0.0
var _pending_build := ""
var _last_time_sample := -100.0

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

func _confetti(pos: Vector3) -> void:
	var sparkle := _particles(90,Vector3(.94,.13,.91),Vector3.DOWN*3.7,Vector3.UP*3.6,1.5,Color("#ffcc48"),.145)
	sparkle.position = pos
	sparkle.one_shot = true
	sparkle.explosiveness = .96
	sparkle.finished.connect(sparkle.queue_free)
	sparkle.restart()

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
