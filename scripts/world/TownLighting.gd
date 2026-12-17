extends RefCounted

## Continuous solar cycle shared by the street and the open faces of lobbies.
## The room keeps its window-facing light rig. Camera environments prevent its
## last exposure or weather update from leaking into the other two views.
var day: float
var gold: float
var night: float
var cloud: float
var wet: float
var lamps: float
var key_color: Color
var key_power: float
var angle: Vector3


func sample(hour: float, weather: String, env: Environment, lobby: bool = false) -> void:
	var phase := (hour - 12.0) * TAU / 24.0
	var height := cos(phase)
	day = smoothstep(-0.29, 0.36, height)
	gold = 1.0 - smoothstep(0.04, 0.50, absf(height))
	night = 1.0 - smoothstep(-0.32, 0.39, height)
	wet = 1.0 if weather == "rainy" else 0.0
	cloud = 1.0 if wet > 0.0 else (0.55 if weather == "cloudy" else 0.0)
	lamps = maxf(night, wet * 0.51)
	# Daylight swings left to right. A higher, cooler light takes over at night.
	angle = Vector3(-17.0 - maxf(height, 0.0) * 42.0 - maxf(-height, 0.0) * 22.0,
			62.0 * sin(phase) - 12.0, 0.0)
	var tint := Color("#ffe1b1").lerp(Color("#fff6e3"), smoothstep(0.38, 0.97, height))
	if weather == "sakura":
		tint = tint.lerp(Color("#ffd3d5"), 0.26)
	key_color = Color("#89aaff").lerp(tint, day).lerp(Color("#ff9954"), gold * 0.91)
	key_color = key_color.lerp(Color("#b4c9e5"), cloud * 0.69)
	key_power = (lerpf(0.29, 1.14, day) + 0.24 * gold) * (1.0 - 0.64 * cloud)
	if env == null:
		return
	var sky := Color("#1c2754").lerp(Color("#a8d7ea"), day)
	sky = sky.lerp(Color("#ffb07e"), gold * 0.66)
	env.background_color = sky.lerp(Color("#738ba9"), cloud * day * 0.78)
	var ambient := Color("#889bde").lerp(Color("#e1edff"), day)
	ambient = ambient.lerp(Color("#c9a5ce"), gold * 0.56)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = ambient.lerp(Color("#afc2dd"), cloud * 0.52)
	env.ambient_light_energy = lerpf(0.25, 0.49, day) + 0.065 * cloud
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.glow_intensity = 0.14 + 0.49 * lamps
	env.glow_bloom = 0.012
	env.glow_hdr_threshold = 0.96
	env.tonemap_exposure = 0.97 + night * 0.12
	env.tonemap_white = 2.3
	env.ssao_intensity = 1.7
	env.ssao_radius = 0.78
	if lobby:
		env.background_color = Color("#263456").lerp(Color("#e3d5c9"), day).lerp(sky, 0.27)
		env.ambient_light_energy += 0.08
		env.tonemap_exposure *= 0.94


## Shared radial light footprints. Only the sun needs a realtime shadow map.
static func make_spill_material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float strength = 0.0;
uniform float wet = 0.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float falloff = pow(max(0.0, 1.0 - dot(p,p)), 3.5);
	float reflected = pow(max(0.0, 1.0 - abs(p.x)), 13.0) * wet;
	ALBEDO = vec3(1.0, 0.46, 0.115) * (0.52 + 0.44 * reflected);
	ALPHA = strength * falloff;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	return mat


static func pool(parent: Node3D, mat: ShaderMaterial, center: Vector3, size: Vector2, on_wall := false) -> void:
	var spot := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = size
	spot.mesh = plane
	spot.material_override = mat
	spot.position = center
	spot.name = "LightSpill"
	if on_wall:
		spot.rotation.x = PI * 0.5
	spot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(spot)
