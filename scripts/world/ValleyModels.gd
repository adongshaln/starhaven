extends RefCounted

const BASE := "res://assets/library/valley/"
# PackedScenes are immutable sources. Each view keeps its own materials,
# animation and transforms, while editor resources survive a scene change.
static var _packed:Dictionary={}
var glass := StandardMaterial3D.new()
var light := StandardMaterial3D.new()
var gem := ShaderMaterial.new()
var _wet_soil: Dictionary = {}
var _materials: Dictionary = {}


func _init() -> void:
	glass.albedo_color = Color("#589797")
	glass.emission_enabled = true
	glass.emission = Color("#ffae49")
	glass.roughness = 0.24
	light.albedo_color = Color("#ffe7b0")
	light.emission_enabled = true
	light.emission = Color("#ffbb64")
	# Preserve the painted spires and facet normals while the crystal turns.
	var crystal := Shader.new()
	crystal.code = """
shader_type spatial;
void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	float facet = smoothstep(-0.65, 0.85, dot(NORMAL, normalize(vec3(-0.8, 0.5, 0.2))));
	ALBEDO = COLOR.rgb * mix(0.56, 1.18, facet);
	ROUGHNESS = 0.18;
	METALLIC = 0.27;
	EMISSION = COLOR.rgb * (0.28 + 0.81 * facet) + vec3(0.38, 1.0, 0.91) * rim;
}
"""
	gem.shader = crystal
	update(0.0)


func update(night: float) -> void:
	light.emission_energy_multiplier = 0.38 + 2.25 * night
	glass.emission_energy_multiplier = 0.04 + 1.22 * night


func add_blades(mill: Node3D) -> Node3D:
	var sails := spawn(mill,"blades",Vector3(0,2.99,1.59))
	sails.rotation.z = PI * 0.25
	return sails


static func bounds(model: Node3D) -> AABB:
	var box := AABB()
	var parts := model.find_children("*","MeshInstance3D",true,false)
	if model is MeshInstance3D: parts.append(model)
	for part: MeshInstance3D in parts:
		if part.name=="LightSpill": continue
		var extents := part.global_transform * part.get_aabb()
		box = box.merge(extents) if box.has_volume() else extents
	return box


func asset_path(id: String) -> String:
	return BASE + id + ".glb"


func spawn(parent: Node, id: String, pos := Vector3.ZERO, scale := 1.0) -> Node3D:
	var path:=asset_path(id)
	if path not in _packed:_packed[path]=load(path)
	var packed:PackedScene=_packed[path]
	var node: Node3D = packed.instantiate()
	node.position = pos
	node.scale = Vector3.ONE * scale
	var meshes: Array[Node] = node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		meshes.append(node)
	for part: MeshInstance3D in meshes:
		for surface in part.mesh.get_surface_count():
			var mat := part.get_active_material(surface) as StandardMaterial3D
			match mat.resource_name:
				"Pigment":
					if id == "heartstone":
						part.set_surface_override_material(surface, gem)
						continue
					if not _materials.has(id):
						var paint: StandardMaterial3D = mat.duplicate()
						paint.vertex_color_use_as_albedo = true
						paint.metallic_specular = 0.20
						paint.roughness = 0.87
						_materials[id] = paint
					part.set_surface_override_material(surface, _materials[id])
				"TownGlass": part.set_surface_override_material(surface, glass)
				"Lantern": part.set_surface_override_material(surface, light)
				"WetLoam":
					# The legacy frame uses a flat tint. The open field carries
					# its full pigment in COLOR_0. Never share these overrides.
					if id not in ["watered","field_wet"]: continue
					if not _wet_soil.has(id):
						var soil:StandardMaterial3D = mat.duplicate()
						soil.vertex_color_use_as_albedo = id=="field_wet"
						soil.roughness = .54
						soil.metallic_specular = .22
						_wet_soil[id] = soil
					part.set_surface_override_material(surface, _wet_soil[id])
	parent.add_child(node)
	return node
