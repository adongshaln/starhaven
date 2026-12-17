class_name ToonMaterialHelper
extends RefCounted

## Blue Archive Cel-Shaded Character & Miniature Dollhouse Material Helper
## - Characters (is_character = true): clean luminous anime face without SSAO smudges,
##   cel-shaded diffuse/specular bands, color-matched fine backface ink outlines per part,
##   and strict protection for Mouth_* / EyeMouth (ALPHA_SCISSOR), sheer _Alpha veils
##   (TRANSPARENCY_ALPHA), and Halos (preserving ChibiHaloController sleep-fade clones).
## - Furniture / Diorama (is_character = false): warm soft matte tactile micro-PBR.


static func apply_stylized_pbr_recursive(
	root: Node,
	is_character: bool = false,
	cast_shadows: bool = true
) -> int:
	if root == null:
		return 0
	var mesh_count: int = 0
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D:
			var mi: MeshInstance3D = node as MeshInstance3D
			if mi.mesh != null:
				mesh_count += 1
				mi.cast_shadow = (
					GeometryInstance3D.SHADOW_CASTING_SETTING_ON
					if cast_shadows
					else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				)
				_refine_mesh_materials(mi, is_character)
		for child: Node in node.get_children():
			stack.append(child)
	return mesh_count


static func _refine_mesh_materials(mi: MeshInstance3D, is_character: bool) -> void:
	var mesh: Mesh = mi.mesh
	if mesh == null:
		return

	var mesh_lower: String = mi.name.to_lower()
	var surface_count: int = mesh.get_surface_count()

	if is_character and (mesh_lower.contains("mouth") or mesh_lower.contains("halo")):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	for idx: int in range(surface_count):
		var src_mat: Material = mi.get_active_material(idx)
		if src_mat == null:
			continue
		if src_mat is ShaderMaterial:
			continue
		if not (src_mat is StandardMaterial3D):
			continue

		var mat: StandardMaterial3D = (src_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
		mat.next_pass = null

		if is_character:
			_apply_ba_character_surface(mi, mesh, idx, surface_count, mesh_lower, mat)
		else:
			_apply_miniature_furniture_surface(mat)

		mi.set_surface_override_material(idx, mat)


static func _apply_ba_character_surface(
	mi: MeshInstance3D,
	mesh: Mesh,
	surface_idx: int,
	surface_count: int,
	mesh_lower: String,
	mat: StandardMaterial3D
) -> void:
	var mat_lower: String = mat.resource_name.to_lower()
	var surf_lower: String = mesh.surface_get_name(surface_idx).to_lower()
	var key: String = mat_lower
	if key.is_empty():
		key = surf_lower if not surf_lower.is_empty() else mesh_lower

	# 1. Mouth & Facial Overlay Layers (mouth / eyemouth / eyebrow)
	var is_mouth_or_overlay: bool = (
		mesh_lower.contains("mouth")
		or key.contains("mouth")
		or key.contains("eyemouth")
		or key.contains("eyebrow")
	)
	if is_mouth_or_overlay:
		# Prevent floating Mouth_* cards from casting speck shadows onto cheeks
		# while keeping multi-surface Body meshes (which hold an EyeMouth surface) shadow-casting.
		var is_dedicated_mouth_mesh: bool = (
			mesh_lower.contains("mouth")
			or (surface_count == 1 and (key.contains("mouth") or key.contains("eyemouth")))
			or (key.contains("mouth") and not key.contains("eyemouth") and not mesh_lower.contains("body"))
		)
		if is_dedicated_mouth_mesh:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

		if mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
			mat.alpha_scissor_threshold = 0.42
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		mat.roughness = 1.0
		mat.metallic = 0.0
		mat.metallic_specular = 0.0
		_apply_soft_emission(mat, 0.28)
		mat.next_pass = null
		return

	# 2. Translucent Gauze / Sheer Veils & Halo Layers (alpha / halo / TRANSPARENCY_ALPHA)
	var is_halo: bool = mesh_lower.contains("halo") or key.contains("halo")
	var is_translucent: bool = (
		is_halo
		or key.contains("alpha")
		or mesh_lower.contains("alpha")
		or mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA
	)
	if is_translucent:
		if is_halo and (mesh_lower.contains("halo") or surface_count == 1):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Preserve original transparency mode (e.g. TRANSPARENCY_ALPHA for veils,
		# and clean awake state for ChibiHaloController sleep-fade clones)
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		mat.roughness = 0.90 if is_halo else 0.88
		mat.metallic = 0.0
		mat.metallic_specular = 0.0
		_apply_soft_emission(mat, 0.30 if is_halo else 0.16)
		mat.next_pass = null
		return

	# 3. Character Face Skin Layer (face & not eyemouth)
	var is_face: bool = key.contains("face") and not key.contains("eyemouth")
	if is_face:
		mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		mat.roughness = 0.95
		mat.metallic = 0.0
		mat.metallic_specular = 0.0
		_apply_soft_emission(mat, 0.30)
		mat.next_pass = _create_outline_pass(Color("#6E4B47"), 0.0011)
		return

	# 4. Character Hair & Opaque Outfit/Body Layers
	var is_hair: bool = key.contains("hair") or (mat_lower.is_empty() and mesh_lower.contains("hair"))
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	mat.specular_mode = BaseMaterial3D.SPECULAR_TOON
	mat.roughness = 0.82
	mat.metallic = 0.0
	mat.metallic_specular = 0.12
	_apply_soft_emission(mat, 0.16)
	if mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
		if is_hair:
			mat.next_pass = _create_outline_pass(Color("#39465E"), 0.0015)
		else:
			mat.next_pass = _create_outline_pass(Color("#2B3346"), 0.0018)
	else:
		mat.next_pass = null


static func _apply_soft_emission(mat: StandardMaterial3D, energy: float) -> void:
	mat.emission_enabled = true
	if mat.albedo_texture != null:
		mat.emission_texture = mat.albedo_texture
		mat.emission = Color.WHITE
		mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	else:
		mat.emission_texture = null
		mat.emission = Color(mat.albedo_color.r, mat.albedo_color.g, mat.albedo_color.b, 1.0)
		mat.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
	mat.emission_energy_multiplier = energy


static func _create_outline_pass(outline_color: Color, grow_amount: float) -> StandardMaterial3D:
	var outline: StandardMaterial3D = StandardMaterial3D.new()
	outline.cull_mode = BaseMaterial3D.CULL_FRONT
	outline.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	outline.albedo_color = outline_color
	outline.grow = true
	outline.grow_amount = grow_amount
	return outline


static func _apply_miniature_furniture_surface(mat: StandardMaterial3D) -> void:
	# Soft matte tactile miniature finish (keep gentle satin metal only on hardware)
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
	mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	if mat.metallic > 0.35:
		mat.roughness = clampf(mat.roughness, 0.30, 0.48)
	elif mat.emission_enabled and mat.emission_energy_multiplier > 0.2:
		mat.roughness = clampf(mat.roughness, 0.45, 0.85)
	else:
		mat.roughness = clampf(mat.roughness, 0.78, 0.92)
		mat.metallic_specular = 0.22
