extends Node3D
## A moving source and a shallow mist cone share the same optical axis.
## The lamp is switched by the same cloud/sun blend as the town's windows.
var power:=.0
var beam:SpotLight3D
var halo:ShaderMaterial

func build(parent:Node3D) -> void:
	name="Watch"
	parent.add_child(self)
	position.y=3.41
	rotation.x=-.237
	beam=SpotLight3D.new()
	beam.light_energy=0.
	beam.spot_range=13.8
	beam.spot_angle=14.
	beam.spot_attenuation=.861
	beam.light_color=Color("#FFDB89")
	beam.light_cull_mask=3
	beam.position.z=-.332
	add_child(beam)
	var haze:=MeshInstance3D.new()
	var taper:=CylinderMesh.new()
	taper.height=8.98
	taper.top_radius=.138
	taper.bottom_radius=1.52
	taper.radial_segments=28
	taper.rings=5
	taper.cap_top=false
	taper.cap_bottom=false
	haze.mesh=taper
	haze.position.z=-4.84
	haze.rotation.x=PI*.5
	haze.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shader:=Shader.new()
	shader.code="""
shader_type spatial;
render_mode blend_add, cull_back, unshaded, depth_draw_never;
uniform float power : hint_range(0.,1.);
void fragment() {
	float facing=abs(dot(NORMAL,VIEW));
	float envelope=(1.0-UV.y)*(1.0-UV.y);
	ALBEDO=vec3(1.0,.74,.34);
	ALPHA=power*.207*envelope*smoothstep(0.0,.75,facing);
}
"""
	halo=ShaderMaterial.new()
	halo.shader=shader
	haze.material_override=halo
	add_child(haze)
	set_power(0.)

func set_power(amount:float) -> void:
	power=amount
	visible=amount>.037
	beam.light_energy=4.861*amount
	halo.set_shader_parameter("power",amount)

func _process(dt:float) -> void:
	if is_visible_in_tree():rotation.y=wrapf(rotation.y+.639*dt,-PI,PI)
