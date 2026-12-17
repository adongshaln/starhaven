class_name InteractableFurniture
extends Node3D

## Interactive diorama furniture piece supporting:
## - Multi-slot occupancy (e.g., 2-seater sofa side-by-side seating)
## - Soft sky-blue targeted base ring & subtle hover micro-glow ring
## - Cached-baseline physical micro-animations (fridge door, bed quilt/pillow,
##   desk chair slide, desk pencil / table mug pickup, per-slot sofa cushion sink)

const DESK_CHAIR_PULL_OFFSET_Z: float = 0.22
const DESK_CHAIR_SEATED_OFFSET_Z: float = 0.095
const HIGHLIGHT_RING_Y: float = 0.016
const MOVING_COLLISION_LAYER: int = 4


class FurnitureSlot:
	var interact_marker: Marker3D = null
	var anchor_marker: Marker3D = null
	var facing_yaw_deg: float = 0.0
	var occupant_id: String = ""


static var _shared_ring_tex: ImageTexture = null
static var _shared_bed_shadow_tex: ImageTexture = null

var furniture_id: String = ""
var display_name: String = ""
var supported_actions: PackedStringArray = PackedStringArray()
var glb_path: String = ""
var mesh_count: int = 0

var interaction_pose: String = "stand"  # "sleep_bed" | "sit_desk" | "open_fridge" | "sit_sofa"
var action_facing_yaw_deg: float = 0.0

var model_root: Node3D
var interact_point: Marker3D
var action_anchor: Marker3D
var collider_body: StaticBody3D

# Multi-slot occupancy table (slot 0 is always the primary setup slot)
var _slots: Array[FurnitureSlot] = []

# Ground highlight ring state (targeted sky-blue snap ring & hover micro-glow)
var _highlight_ring: MeshInstance3D = null
var _highlight_mat: StandardMaterial3D = null
var _ring_base_scale: Vector3 = Vector3.ONE
var _ring_tween: Tween = null
var _is_targeted: bool = false
var _is_hovered: bool = false
var _ring_pulse_time: float = 0.0

# Dynamic physical interaction parts discovered inside the furniture GLB
var _fridge_door_pivot: Node3D = null
var _fridge_shelf_pudding: Node3D = null
var _fridge_interior_light: OmniLight3D = null
var _monitor_mesh: MeshInstance3D = null
var _monitor_base_emission: float = 0.45
var _door_tween: Tween = null

# Bed dynamic parts + interactive shape-key quilt/pillow/mattress + contact shadow + cached baselines
var _quilt_interactive: MeshInstance3D = null
var _bs_quilt_open: int = -1
var _bs_quilt_tucked: int = -1
var _bed_quilt_state: String = "flat"  # "flat" | "open" | "tucked"
var _bed_breath_time: float = 0.0

var _pillow_main: MeshInstance3D = null
var _bs_pillow_indented: int = -1
var _mattress_mesh: MeshInstance3D = null
var _bs_mattress_indented: int = -1
var _bed_contact_shadow: MeshInstance3D = null
var _bed_contact_shadow_mat: StandardMaterial3D = null
var _bed_weight_tween: Tween = null
var _bed_shadow_tween: Tween = null
var _bed_body_lying: bool = false
var _bed_shadow_exposed: bool = false

var _quilt_main: Node3D = null
var _quilt_main_base_pos: Vector3 = Vector3.ZERO
var _quilt_main_base_scale: Vector3 = Vector3.ONE
var _quilt_fold: Node3D = null
var _quilt_fold_base_pos: Vector3 = Vector3.ZERO
var _quilt_fold_base_scale: Vector3 = Vector3.ONE
var _pillow_accent: Node3D = null
var _pillow_accent_base_pos: Vector3 = Vector3.ZERO
var _pillow_accent_base_rot: Vector3 = Vector3.ZERO
var _bed_tween: Tween = null

# Desk chair parts + pencil + cached baseline transforms
var _desk_chair_parts: Array[Node3D] = []
var _desk_chair_base_pos: Array[Vector3] = []
var _desk_chair_seat: MeshInstance3D
var _desk_pencil: Node3D = null
var _chair_tween: Tween = null

# Sofa cushions + coffee table mug + independent per-cushion tweens
var _seat_cushion_l: Node3D = null
var _cushion_l_base_pos: Vector3 = Vector3.ZERO
var _cushion_l_base_scale: Vector3 = Vector3.ONE
var _cushion_l_tween: Tween = null

var _seat_cushion_r: Node3D = null
var _cushion_r_base_pos: Vector3 = Vector3.ZERO
var _cushion_r_base_scale: Vector3 = Vector3.ONE
var _cushion_r_tween: Tween = null

var _table_mug: Node3D = null
var _table_mug_tea: Node3D = null


func _ready() -> void:
	set_process(_should_process())


func _should_process() -> bool:
	var ring_active: bool = (
		_highlight_ring != null
		and _highlight_ring.visible
		and (_is_targeted or _is_hovered)
	)
	var bed_breathing: bool = (
		_quilt_interactive != null
		and _bs_quilt_tucked >= 0
		and _bed_quilt_state == "tucked"
	)
	return ring_active or bed_breathing


func _process(delta: float) -> void:
	var active_work: bool = false

	if _highlight_ring != null and _highlight_ring.visible and (_is_targeted or _is_hovered):
		active_work = true
		_ring_pulse_time += delta
		if _is_targeted:
			var breath: float = 1.02 + sin(_ring_pulse_time * 3.2) * 0.022
			_highlight_ring.scale = Vector3(_ring_base_scale.x * breath, 1.0, _ring_base_scale.z * breath)
		elif _is_hovered:
			var micro: float = 0.985 + sin(_ring_pulse_time * 2.2) * 0.010
			_highlight_ring.scale = Vector3(_ring_base_scale.x * micro, 1.0, _ring_base_scale.z * micro)

	if _quilt_interactive != null and _bs_quilt_tucked >= 0 and _bed_quilt_state == "tucked":
		active_work = true
		var tween_busy: bool = (_bed_tween != null and _bed_tween.is_valid() and _bed_tween.is_running())
		if not tween_busy:
			_bed_breath_time += delta
			var breath_weight: float = 1.0 + sin(_bed_breath_time * 1.45) * 0.055
			_quilt_interactive.set_blend_shape_value(_bs_quilt_tucked, breath_weight)

	if not active_work:
		set_process(false)


func setup(
	p_id: String,
	p_display_name: String,
	p_glb_path: String,
	p_actions: PackedStringArray,
	p_colliders: Array,
	p_interact_local_pos: Vector3,
	p_action_anchor_local: Vector3,
	p_action_facing_yaw_deg: float,
	p_interaction_pose: String
) -> bool:
	furniture_id = p_id
	name = p_id
	display_name = p_display_name
	glb_path = p_glb_path
	supported_actions = p_actions
	action_facing_yaw_deg = p_action_facing_yaw_deg
	interaction_pose = p_interaction_pose

	var packed: PackedScene = load(p_glb_path) as PackedScene
	if packed == null:
		push_error("Failed to load furniture GLB: %s" % p_glb_path)
		return false

	var inst: Node = packed.instantiate()
	if not (inst is Node3D):
		push_error("Furniture scene root is not Node3D: %s" % p_glb_path)
		inst.free()
		return false

	model_root = inst as Node3D
	model_root.name = "Model"
	add_child(model_root)

	mesh_count = ToonMaterialHelper.apply_stylized_pbr_recursive(model_root, false, true)

	collider_body = StaticBody3D.new()
	collider_body.name = "NavObstacle"
	var colliders: Array = p_colliders
	if colliders.is_empty():
		var bounds: AABB = _visible_mesh_bounds(model_root, Transform3D.IDENTITY)
		if bounds.size.length_squared() > 0.000001:
			colliders = [{"size": bounds.size.max(Vector3.ONE * 0.025), "offset": bounds.get_center()}]
	for idx: int in range(colliders.size()):
		var c: Dictionary = colliders[idx] as Dictionary
		var shape_node: CollisionShape3D = CollisionShape3D.new()
		shape_node.name = "Col_%d" % idx
		var box: BoxShape3D = BoxShape3D.new()
		var col_size: Vector3 = c.get("size", Vector3.ONE) as Vector3
		var col_offset: Vector3 = c.get("offset", Vector3.ZERO) as Vector3
		box.size = col_size
		shape_node.shape = box
		shape_node.position = col_offset
		collider_body.add_child(shape_node)
	add_child(collider_body)

	interact_point = Marker3D.new()
	interact_point.name = "InteractPoint"
	interact_point.position = p_interact_local_pos
	add_child(interact_point)

	action_anchor = Marker3D.new()
	action_anchor.name = "ActionAnchor"
	action_anchor.position = p_action_anchor_local
	add_child(action_anchor)

	# Register primary slot 0
	_slots.clear()
	var primary_slot: FurnitureSlot = FurnitureSlot.new()
	primary_slot.interact_marker = interact_point
	primary_slot.anchor_marker = action_anchor
	primary_slot.facing_yaw_deg = p_action_facing_yaw_deg
	primary_slot.occupant_id = ""
	_slots.append(primary_slot)

	_setup_highlight_ring(colliders)
	_setup_dynamic_parts()
	return mesh_count > 0


func _visible_mesh_bounds(node: Node, parent_transform: Transform3D) -> AABB:
	var local: Transform3D = parent_transform
	if node is Node3D:
		if not node.visible:
			return AABB()
		local *= node.transform
	var bounds: AABB
	if node is MeshInstance3D and node.mesh != null:
		bounds = local * node.mesh.get_aabb()
	for child: Node in node.get_children():
		var child_bounds: AABB = _visible_mesh_bounds(child, local)
		if child_bounds.size.length_squared() > 0.000001:
			bounds = bounds.merge(child_bounds) if bounds.size.length_squared() > 0.000001 else child_bounds
	return bounds


# =============================================================================
# Multi-Slot Occupancy System
# =============================================================================
func configure_extra_slots(extra_slots: Array[Dictionary]) -> void:
	# Ensure slot 0 exists even if called out of order
	if _slots.is_empty():
		var fallback_slot: FurnitureSlot = FurnitureSlot.new()
		fallback_slot.interact_marker = interact_point
		fallback_slot.anchor_marker = action_anchor
		fallback_slot.facing_yaw_deg = action_facing_yaw_deg
		_slots.append(fallback_slot)

	# Clean up any previously configured extra slots (keep slot 0 intact)
	while _slots.size() > 1:
		var old_slot: FurnitureSlot = _slots.pop_back()
		if old_slot.interact_marker != null and is_instance_valid(old_slot.interact_marker):
			old_slot.interact_marker.queue_free()
		if old_slot.anchor_marker != null and is_instance_valid(old_slot.anchor_marker):
			old_slot.anchor_marker.queue_free()

	var base_interact: Vector3 = interact_point.position if interact_point != null else Vector3.ZERO
	var base_anchor: Vector3 = action_anchor.position if action_anchor != null else base_interact

	for i: int in range(extra_slots.size()):
		var cfg: Dictionary = extra_slots[i]
		var slot_num: int = i + 1

		var interact_local: Vector3 = _dict_vec3(
			cfg,
			"interact_local",
			_dict_vec3(cfg, "interact_pos", base_interact)
		)
		var anchor_local: Vector3 = _dict_vec3(
			cfg,
			"action_anchor_local",
			_dict_vec3(cfg, "anchor_local", _dict_vec3(cfg, "action_anchor", base_anchor))
		)
		var yaw_deg: float = _dict_float(
			cfg,
			"action_facing_yaw_deg",
			_dict_float(cfg, "facing_yaw_deg", _dict_float(cfg, "yaw_deg", action_facing_yaw_deg))
		)

		var i_marker: Marker3D = Marker3D.new()
		i_marker.name = "InteractPoint_Slot%d" % slot_num
		i_marker.position = interact_local
		add_child(i_marker)

		var a_marker: Marker3D = Marker3D.new()
		a_marker.name = "ActionAnchor_Slot%d" % slot_num
		a_marker.position = anchor_local
		add_child(a_marker)

		var slot: FurnitureSlot = FurnitureSlot.new()
		slot.interact_marker = i_marker
		slot.anchor_marker = a_marker
		slot.facing_yaw_deg = yaw_deg
		slot.occupant_id = ""
		_slots.append(slot)


func get_slot_count() -> int:
	return maxi(_slots.size(), 1)


func has_free_slot() -> bool:
	for slot: FurnitureSlot in _slots:
		if slot.occupant_id.is_empty():
			return true
	return false


func claim_slot(agent_id: String) -> int:
	if agent_id.is_empty():
		return -1
	# Idempotent: return existing slot if this agent already holds one
	for idx: int in range(_slots.size()):
		if _slots[idx].occupant_id == agent_id:
			return idx
	# Assign first free slot
	for idx: int in range(_slots.size()):
		if _slots[idx].occupant_id.is_empty():
			_slots[idx].occupant_id = agent_id
			return idx
	return -1


func release_slot(agent_id: String) -> void:
	if agent_id.is_empty():
		return
	for slot: FurnitureSlot in _slots:
		if slot.occupant_id == agent_id:
			slot.occupant_id = ""


func get_occupant_ids() -> Array[String]:
	var ids: Array[String] = []
	for slot: FurnitureSlot in _slots:
		if not slot.occupant_id.is_empty():
			ids.append(slot.occupant_id)
	return ids


func get_interact_global_position_for_slot(slot_idx: int = 0) -> Vector3:
	if slot_idx >= 0 and slot_idx < _slots.size():
		var marker: Marker3D = _slots[slot_idx].interact_marker
		if marker != null:
			if marker.is_inside_tree():
				return marker.global_position
			return transform * marker.position
	return get_interact_global_position()


func get_action_anchor_global_position_for_slot(slot_idx: int = 0) -> Vector3:
	if slot_idx >= 0 and slot_idx < _slots.size():
		var marker: Marker3D = _slots[slot_idx].anchor_marker
		if marker != null:
			if marker.is_inside_tree():
				return marker.global_position
			return transform * marker.position
	return get_action_anchor_global_position()


func get_action_world_yaw_rad_for_slot(slot_idx: int = 0) -> float:
	if slot_idx >= 0 and slot_idx < _slots.size():
		return rotation.y + deg_to_rad(_slots[slot_idx].facing_yaw_deg)
	return get_action_world_yaw_rad()


# =============================================================================
# Ground Highlight Rings (Targeted Sky-Blue Snap Ring & Hover Micro-Glow)
# =============================================================================
func _setup_highlight_ring(p_colliders: Array) -> void:
	var center_xz: Vector2 = Vector2.ZERO
	var half_x: float = 0.65
	var half_z: float = 0.65
	if not p_colliders.is_empty():
		var first_col: Dictionary = p_colliders[0] as Dictionary
		var sz: Vector3 = first_col.get("size", Vector3(1.2, 0.8, 1.2)) as Vector3
		var off: Vector3 = first_col.get("offset", Vector3.ZERO) as Vector3
		center_xz = Vector2(off.x, off.z)
		half_x = sz.x * 0.5 + 0.18
		half_z = sz.z * 0.5 + 0.18

	_ring_base_scale = Vector3(half_x, 1.0, half_z)

	_highlight_ring = MeshInstance3D.new()
	_highlight_ring.name = "HighlightRing"
	var quad: PlaneMesh = PlaneMesh.new()
	quad.size = Vector2(2.0, 2.0)
	_highlight_ring.mesh = quad
	_highlight_ring.position = Vector3(center_xz.x, HIGHLIGHT_RING_Y, center_xz.y)
	_highlight_ring.scale = _ring_base_scale
	_highlight_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_highlight_ring.visible = false

	_highlight_mat = StandardMaterial3D.new()
	_highlight_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_highlight_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_highlight_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_highlight_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_highlight_mat.albedo_texture = _get_shared_ring_texture()
	_highlight_mat.albedo_color = Color(0.42, 0.80, 1.0, 0.0)
	_highlight_ring.material_override = _highlight_mat
	add_child(_highlight_ring)


static func _get_shared_ring_texture() -> ImageTexture:
	if _shared_ring_tex != null:
		return _shared_ring_tex

	var sz: int = 128
	var img: Image = Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var half: float = float(sz - 1) * 0.5
	for y: int in range(sz):
		for x: int in range(sz):
			var dx: float = (float(x) - half) / half
			var dy: float = (float(y) - half) / half
			var r: float = sqrt(dx * dx + dy * dy)
			var edge_fade: float = clampf((0.99 - r) / 0.06, 0.0, 1.0)

			# Crisp luminous outer ring + soft halo + faint concentric inner accent + subtle fill
			var d_main: float = (r - 0.84) / 0.046
			var main_band: float = exp(-(d_main * d_main))
			var d_halo: float = (r - 0.84) / 0.130
			var halo_band: float = exp(-(d_halo * d_halo)) * 0.42
			var d_inner: float = (r - 0.72) / 0.025
			var inner_line: float = exp(-(d_inner * d_inner)) * 0.22
			var fill_mask: float = clampf((0.83 - r) / 0.08, 0.0, 1.0)
			var inner_fill: float = fill_mask * (0.08 + 0.11 * clampf((r - 0.20) / 0.62, 0.0, 1.0))

			var alpha: float = clampf((main_band + halo_band + inner_line + inner_fill) * edge_fade, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))

	_shared_ring_tex = ImageTexture.create_from_image(img)
	return _shared_ring_tex


static func _get_shared_bed_shadow_texture() -> ImageTexture:
	if _shared_bed_shadow_tex != null:
		return _shared_bed_shadow_tex

	var sz: int = 96
	var img: Image = Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var half: float = float(sz - 1) * 0.5
	for y: int in range(sz):
		for x: int in range(sz):
			var dx: float = (float(x) - half) / half
			var dy: float = (float(y) - half) / half
			var r: float = sqrt(dx * dx + dy * dy)
			var edge: float = clampf(1.0 - r, 0.0, 1.0)
			var smooth_edge: float = edge * edge * (3.0 - 2.0 * edge)
			var alpha: float = clampf(smooth_edge * exp(-r * r * 0.85), 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))

	_shared_bed_shadow_tex = ImageTexture.create_from_image(img)
	return _shared_bed_shadow_tex


func set_targeted(active: bool) -> void:
	if _is_targeted == active and (_highlight_ring == null or _highlight_ring.visible == (_is_targeted or _is_hovered)):
		return
	_is_targeted = active
	_refresh_highlight_ring()


func set_hovered(active: bool) -> void:
	if _is_hovered == active and (_highlight_ring == null or _highlight_ring.visible == (_is_targeted or _is_hovered)):
		return
	_is_hovered = active
	_refresh_highlight_ring()


func _refresh_highlight_ring() -> void:
	if _highlight_ring == null or _highlight_mat == null:
		return
	if _ring_tween != null and _ring_tween.is_valid():
		_ring_tween.kill()

	if _is_targeted:
		var target_col: Color = Color(0.42, 0.80, 1.0, 0.88)
		_highlight_ring.visible = true
		set_process(true)
		if is_inside_tree():
			_ring_tween = create_tween()
			_ring_tween.set_trans(Tween.TRANS_CUBIC)
			_ring_tween.set_ease(Tween.EASE_OUT)
			_ring_tween.tween_property(_highlight_mat, "albedo_color", target_col, 0.18)
		else:
			_highlight_mat.albedo_color = target_col
			_highlight_ring.scale = Vector3(_ring_base_scale.x * 1.02, 1.0, _ring_base_scale.z * 1.02)
	elif _is_hovered:
		var hover_col: Color = Color(0.68, 0.90, 1.0, 0.48)
		_highlight_ring.visible = true
		set_process(true)
		if is_inside_tree():
			_ring_tween = create_tween()
			_ring_tween.set_trans(Tween.TRANS_CUBIC)
			_ring_tween.set_ease(Tween.EASE_OUT)
			_ring_tween.tween_property(_highlight_mat, "albedo_color", hover_col, 0.16)
		else:
			_highlight_mat.albedo_color = hover_col
			_highlight_ring.scale = Vector3(_ring_base_scale.x * 0.985, 1.0, _ring_base_scale.z * 0.985)
	else:
		set_process(_should_process())
		var cur: Color = _highlight_mat.albedo_color
		var clear_col: Color = Color(cur.r, cur.g, cur.b, 0.0)
		if is_inside_tree() and _highlight_ring.visible:
			_ring_tween = create_tween()
			_ring_tween.set_trans(Tween.TRANS_CUBIC)
			_ring_tween.set_ease(Tween.EASE_OUT)
			_ring_tween.tween_property(_highlight_mat, "albedo_color", clear_col, 0.16)
			_ring_tween.finished.connect(func() -> void:
				if not _is_targeted and not _is_hovered and _highlight_ring != null:
					_highlight_ring.visible = false
			)
		else:
			_highlight_mat.albedo_color = clear_col
			_highlight_ring.visible = false


# =============================================================================
# Dynamic GLB Parts Discovery & Cached Baselines
# =============================================================================
func _setup_dynamic_parts() -> void:
	if model_root == null:
		return

	# Fridge dynamic parts
	_fridge_door_pivot = _find_node_by_name(model_root, "UpperDoorPivot") as Node3D
	_fridge_shelf_pudding = _find_node_by_name(model_root, "ShelfPuddingItem") as Node3D
	if _fridge_door_pivot != null:
		_add_moving_part_collider(_find_node_by_name(_fridge_door_pivot, "FridgeUpperDoor") as MeshInstance3D)
		_fridge_interior_light = OmniLight3D.new()
		_fridge_interior_light.name = "FridgeInteriorLight"
		_fridge_interior_light.position = Vector3(-0.34, 1.18, 0.08)
		_fridge_interior_light.light_color = Color(1.0, 0.97, 0.88, 1.0)
		_fridge_interior_light.light_energy = 0.0
		_fridge_interior_light.omni_range = 2.2
		_fridge_interior_light.shadow_enabled = false
		add_child(_fridge_interior_light)

	# Desk monitor, pencil & chair parts
	_monitor_mesh = _find_node_by_name(model_root, "MonDisplay") as MeshInstance3D
	if _monitor_mesh != null:
		var mon_mat: StandardMaterial3D = _monitor_mesh.get_active_material(0) as StandardMaterial3D
		if mon_mat != null and mon_mat.emission_enabled:
			_monitor_base_emission = mon_mat.emission_energy_multiplier

	_desk_pencil = _find_node_by_name(model_root, "Pencil1") as Node3D

	_desk_chair_parts.clear()
	_desk_chair_base_pos.clear()
	var chair_names: Array[String] = [
		"ChairSeat",
		"ChairBack",
		"ChairLeg_0",
		"ChairLeg_1",
		"ChairLeg_2",
		"ChairLeg_3",
		"ChairPostL",
		"ChairPostR",
	]
	for part_name: String in chair_names:
		var part_node: Node3D = _find_node_by_name(model_root, part_name) as Node3D
		if part_node != null:
			_desk_chair_parts.append(part_node)
			_desk_chair_base_pos.append(part_node.position)
			if part_name == "ChairSeat":
				_desk_chair_seat = part_node as MeshInstance3D
			if part_name == "ChairSeat" or part_name == "ChairBack":
				_add_moving_part_collider(part_node as MeshInstance3D)

	# Bed interactive shape-key quilt (primary) + deformable pillow/mattress + contact shadow + legacy fallback
	_quilt_interactive = _find_node_by_name(model_root, "QuiltInteractive") as MeshInstance3D
	_bs_quilt_open = -1
	_bs_quilt_tucked = -1
	_bed_quilt_state = "flat"
	_bed_breath_time = 0.0
	if _quilt_interactive != null:
		_bs_quilt_open = _quilt_interactive.find_blend_shape_by_name("QuiltOpen")
		_bs_quilt_tucked = _quilt_interactive.find_blend_shape_by_name("QuiltTucked")
		if _bs_quilt_open >= 0:
			_quilt_interactive.set_blend_shape_value(_bs_quilt_open, 0.0)
		if _bs_quilt_tucked >= 0:
			_quilt_interactive.set_blend_shape_value(_bs_quilt_tucked, 0.0)

	_pillow_main = _find_node_by_name(model_root, "PillowMain") as MeshInstance3D
	_bs_pillow_indented = -1
	if _pillow_main != null:
		_bs_pillow_indented = _pillow_main.find_blend_shape_by_name("PillowIndented")
		if _bs_pillow_indented >= 0:
			_pillow_main.set_blend_shape_value(_bs_pillow_indented, 0.0)

	_mattress_mesh = _find_node_by_name(model_root, "Mattress") as MeshInstance3D
	_bs_mattress_indented = -1
	if _mattress_mesh != null:
		_bs_mattress_indented = _mattress_mesh.find_blend_shape_by_name("MattressIndented")
		if _bs_mattress_indented >= 0:
			_mattress_mesh.set_blend_shape_value(_bs_mattress_indented, 0.0)

	_bed_body_lying = false
	_bed_shadow_exposed = false
	if furniture_id == "Bed_01" or _mattress_mesh != null:
		_bed_contact_shadow = MeshInstance3D.new()
		_bed_contact_shadow.name = "BedContactShadow"
		var shadow_quad: QuadMesh = QuadMesh.new()
		shadow_quad.size = Vector2(0.52, 0.88)
		_bed_contact_shadow.mesh = shadow_quad
		_bed_contact_shadow.position = Vector3(-0.04, 0.567, -0.14)
		_bed_contact_shadow.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		_bed_contact_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_bed_contact_shadow.visible = false

		_bed_contact_shadow_mat = StandardMaterial3D.new()
		_bed_contact_shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_bed_contact_shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_bed_contact_shadow_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		_bed_contact_shadow_mat.albedo_texture = _get_shared_bed_shadow_texture()
		_bed_contact_shadow_mat.albedo_color = Color(0.24, 0.20, 0.18, 0.0)
		_bed_contact_shadow.material_override = _bed_contact_shadow_mat
		add_child(_bed_contact_shadow)

	_quilt_main = _find_node_by_name(model_root, "QuiltMain") as Node3D
	if _quilt_main != null:
		_quilt_main_base_pos = _quilt_main.position
		_quilt_main_base_scale = _quilt_main.scale

	_quilt_fold = _find_node_by_name(model_root, "QuiltFold") as Node3D
	if _quilt_fold != null:
		_quilt_fold_base_pos = _quilt_fold.position
		_quilt_fold_base_scale = _quilt_fold.scale

	_pillow_accent = _find_node_by_name(model_root, "PillowAccent") as Node3D
	if _pillow_accent != null:
		_pillow_accent_base_pos = _pillow_accent.position
		_pillow_accent_base_rot = _pillow_accent.rotation

	# Sofa cushions & coffee table mug parts
	_seat_cushion_l = _find_node_by_name(model_root, "SeatCushionL") as Node3D
	if _seat_cushion_l != null:
		_cushion_l_base_pos = _seat_cushion_l.position
		_cushion_l_base_scale = _seat_cushion_l.scale

	_seat_cushion_r = _find_node_by_name(model_root, "SeatCushionR") as Node3D
	if _seat_cushion_r != null:
		_cushion_r_base_pos = _seat_cushion_r.position
		_cushion_r_base_scale = _seat_cushion_r.scale

	_table_mug = _find_node_by_name(model_root, "TableMug") as Node3D
	_table_mug_tea = _find_node_by_name(model_root, "TableMugTea") as Node3D


func _add_moving_part_collider(part: MeshInstance3D) -> void:
	if part == null or part.mesh == null:
		return
	var bounds: AABB = part.mesh.get_aabb()
	if minf(bounds.size.x, minf(bounds.size.y, bounds.size.z)) <= 0.001:
		return
	var body: AnimatableBody3D = AnimatableBody3D.new()
	body.name = "MovingCollider"
	body.collision_layer = MOVING_COLLISION_LAYER
	body.collision_mask = 0
	body.sync_to_physics = false
	var shape_node: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = bounds.size
	shape_node.shape = box
	shape_node.position = bounds.get_center()
	body.add_child(shape_node)
	part.add_child(body)


func _find_node_by_name(root: Node, target_name: String) -> Node:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n.name == target_name:
			return n
		for c: Node in n.get_children():
			stack.append(c)
	return null


# =============================================================================
# Fridge Dynamic Interactions
# =============================================================================
func open_fridge_door(duration: float = 0.45) -> void:
	if _fridge_door_pivot != null:
		_tween_fridge_door(-95.0, 1.75, duration)


func close_fridge_door(duration: float = 0.42) -> void:
	if _fridge_door_pivot != null:
		_tween_fridge_door(0.0, 0.0, duration)


func take_shelf_pudding() -> void:
	if _fridge_shelf_pudding != null:
		_fridge_shelf_pudding.visible = false


func restock_shelf_pudding() -> void:
	if _fridge_shelf_pudding != null:
		_fridge_shelf_pudding.visible = true


func get_shelf_pudding_global_pos() -> Vector3:
	if _fridge_shelf_pudding != null and _fridge_shelf_pudding.is_inside_tree():
		return _fridge_shelf_pudding.global_position
	return global_transform * Vector3(-0.28, 1.00, 0.14)


func _tween_fridge_door(target_angle_deg: float, light_energy: float, duration: float) -> void:
	if _door_tween != null and _door_tween.is_valid():
		_door_tween.kill()
	if not is_inside_tree() or duration <= 0.0:
		_fridge_door_pivot.rotation_degrees.y = target_angle_deg
		if _fridge_interior_light != null:
			_fridge_interior_light.light_energy = light_energy
		return
	_door_tween = create_tween()
	_door_tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_door_tween.set_parallel(true)
	_door_tween.set_trans(Tween.TRANS_CUBIC)
	_door_tween.set_ease(Tween.EASE_IN_OUT)
	_door_tween.tween_property(_fridge_door_pivot, "rotation_degrees:y", target_angle_deg, duration)
	if _fridge_interior_light != null:
		_door_tween.tween_property(_fridge_interior_light, "light_energy", light_energy, duration)


# =============================================================================
# Bed, Desk & Sofa Dynamic Details (Drift-Free Baseline Tweens)
# =============================================================================
func get_quilt_interactive() -> MeshInstance3D:
	return _quilt_interactive


func get_pillow_main() -> MeshInstance3D:
	return _pillow_main


func get_mattress_mesh() -> MeshInstance3D:
	return _mattress_mesh


func get_bed_contact_shadow() -> MeshInstance3D:
	return _bed_contact_shadow


func get_bed_quilt_state() -> String:
	return _bed_quilt_state


func set_bed_body_weight(lying: bool, exposed_shadow: bool = false, duration: float = 0.42) -> void:
	var prev_lying: bool = _bed_body_lying
	_bed_body_lying = lying
	_bed_shadow_exposed = lying and exposed_shadow

	var apply_weight: Callable = func(w: float) -> void:
		if _pillow_main != null and is_instance_valid(_pillow_main) and _bs_pillow_indented >= 0:
			_pillow_main.set_blend_shape_value(_bs_pillow_indented, w)
		if _mattress_mesh != null and is_instance_valid(_mattress_mesh) and _bs_mattress_indented >= 0:
			_mattress_mesh.set_blend_shape_value(_bs_mattress_indented, w)

	var has_deformables: bool = (_bs_pillow_indented >= 0 or _bs_mattress_indented >= 0)
	if has_deformables:
		var cur_w: float = 0.0
		if _mattress_mesh != null and is_instance_valid(_mattress_mesh) and _bs_mattress_indented >= 0:
			cur_w = _mattress_mesh.get_blend_shape_value(_bs_mattress_indented)
		elif _pillow_main != null and is_instance_valid(_pillow_main) and _bs_pillow_indented >= 0:
			cur_w = _pillow_main.get_blend_shape_value(_bs_pillow_indented)

		if not is_inside_tree() or duration <= 0.0:
			if _bed_weight_tween != null and _bed_weight_tween.is_valid():
				_bed_weight_tween.kill()
				_bed_weight_tween = null
			apply_weight.call(1.0 if lying else 0.0)
		elif lying:
			if not prev_lying:
				if _bed_weight_tween != null and _bed_weight_tween.is_valid():
					_bed_weight_tween.kill()
				var dur_scale: float = clampf(duration / 0.42, 0.35, 2.5)
				var t_press: float = 0.18 * dur_scale
				var t_rebound: float = 0.26 * dur_scale
				_bed_weight_tween = create_tween()
				_bed_weight_tween.tween_method(apply_weight, cur_w, 1.18, t_press).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
				_bed_weight_tween.tween_method(apply_weight, 1.18, 1.0, t_rebound).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			elif (_bed_weight_tween == null or not _bed_weight_tween.is_valid() or not _bed_weight_tween.is_running()) and absf(cur_w - 1.0) > 0.005:
				_bed_weight_tween = create_tween()
				_bed_weight_tween.tween_method(apply_weight, cur_w, 1.0, duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		else:
			if _bed_weight_tween != null and _bed_weight_tween.is_valid():
				_bed_weight_tween.kill()
			_bed_weight_tween = create_tween()
			_bed_weight_tween.tween_method(apply_weight, cur_w, 0.0, duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	if _bed_contact_shadow != null and _bed_contact_shadow_mat != null:
		if _bed_shadow_tween != null and _bed_shadow_tween.is_valid():
			_bed_shadow_tween.kill()
			_bed_shadow_tween = null

		var target_alpha: float = 0.22 if _bed_shadow_exposed else 0.0
		if not is_inside_tree() or duration <= 0.0:
			_bed_contact_shadow_mat.albedo_color.a = target_alpha
			_bed_contact_shadow.visible = (target_alpha > 0.001)
		elif _bed_shadow_exposed:
			_bed_contact_shadow.visible = true
			var fade_in_dur: float = clampf(duration * 0.75, 0.14, 0.40)
			_bed_shadow_tween = create_tween()
			_bed_shadow_tween.set_trans(Tween.TRANS_CUBIC)
			_bed_shadow_tween.set_ease(Tween.EASE_OUT)
			_bed_shadow_tween.tween_property(_bed_contact_shadow_mat, "albedo_color:a", target_alpha, fade_in_dur)
		else:
			if _bed_contact_shadow.visible:
				var fade_out_dur: float = clampf(duration * 0.75, 0.14, 0.40)
				_bed_shadow_tween = create_tween()
				_bed_shadow_tween.set_trans(Tween.TRANS_CUBIC)
				_bed_shadow_tween.set_ease(Tween.EASE_OUT)
				_bed_shadow_tween.tween_property(_bed_contact_shadow_mat, "albedo_color:a", 0.0, fade_out_dur)
				_bed_shadow_tween.finished.connect(func() -> void:
					if not _bed_shadow_exposed and _bed_contact_shadow != null and is_instance_valid(_bed_contact_shadow):
						_bed_contact_shadow.visible = false
				)
			else:
				_bed_contact_shadow_mat.albedo_color.a = 0.0


func set_bed_quilt_state(state: String, duration: float = 0.48) -> void:
	var norm_state: String = state.strip_edges().to_lower()
	if norm_state != "flat" and norm_state != "open" and norm_state != "tucked":
		norm_state = "flat"
	_bed_quilt_state = norm_state
	if norm_state == "tucked":
		_bed_breath_time = 0.0

	if _bed_tween != null and _bed_tween.is_valid():
		_bed_tween.kill()
		_bed_tween = null

	var pillow_aside: bool = (norm_state == "open" or norm_state == "tucked")
	var pa_pos: Vector3 = _pillow_accent_base_pos + (Vector3(0.055, 0.015, 0.020) if pillow_aside else Vector3.ZERO)
	var pa_rot: Vector3 = _pillow_accent_base_rot + (
		Vector3(0.0, deg_to_rad(-10.0), deg_to_rad(-6.0)) if pillow_aside else Vector3.ZERO
	)

	# Primary path: unified deformable QuiltInteractive mesh with QuiltOpen & QuiltTucked blend shapes
	if _quilt_interactive != null and (_bs_quilt_open >= 0 or _bs_quilt_tucked >= 0):
		var target_open: float = 1.0 if norm_state == "open" else 0.0
		var target_tucked: float = 1.0 if norm_state == "tucked" else 0.0

		if not is_inside_tree() or duration <= 0.0:
			if _bs_quilt_open >= 0:
				_quilt_interactive.set_blend_shape_value(_bs_quilt_open, target_open)
			if _bs_quilt_tucked >= 0:
				_quilt_interactive.set_blend_shape_value(_bs_quilt_tucked, target_tucked)
			if _pillow_accent != null:
				_pillow_accent.position = pa_pos
				_pillow_accent.rotation = pa_rot
			set_process(_should_process())
			return

		_bed_tween = create_tween()
		_bed_tween.set_parallel(true)
		_bed_tween.set_trans(Tween.TRANS_CUBIC)
		_bed_tween.set_ease(Tween.EASE_IN_OUT)
		if _bs_quilt_open >= 0:
			var start_open: float = _quilt_interactive.get_blend_shape_value(_bs_quilt_open)
			_bed_tween.tween_method(func(v: float) -> void:
				if _quilt_interactive != null and is_instance_valid(_quilt_interactive):
					_quilt_interactive.set_blend_shape_value(_bs_quilt_open, v)
			, start_open, target_open, duration)
		if _bs_quilt_tucked >= 0:
			var start_tucked: float = _quilt_interactive.get_blend_shape_value(_bs_quilt_tucked)
			_bed_tween.tween_method(func(v: float) -> void:
				if _quilt_interactive != null and is_instance_valid(_quilt_interactive):
					_quilt_interactive.set_blend_shape_value(_bs_quilt_tucked, v)
			, start_tucked, target_tucked, duration)
		if _pillow_accent != null:
			_bed_tween.tween_property(_pillow_accent, "position", pa_pos, duration)
			_bed_tween.tween_property(_pillow_accent, "rotation", pa_rot, duration)
		set_process(_should_process())
		return

	# Legacy compatibility fallback for third-party bed GLBs using rigid QuiltMain / QuiltFold
	if _quilt_main == null and _quilt_fold == null and _pillow_accent == null:
		set_process(_should_process())
		return

	var occupied: bool = (norm_state == "tucked")
	var qm_pos: Vector3 = _quilt_main_base_pos + (Vector3(0.0, 0.042, 0.0) if occupied else Vector3.ZERO)
	var qm_scale: Vector3 = (
		Vector3(_quilt_main_base_scale.x * 1.02, _quilt_main_base_scale.y * 1.26, _quilt_main_base_scale.z * 1.01)
		if occupied
		else _quilt_main_base_scale
	)
	var qf_pos: Vector3 = _quilt_fold_base_pos + (Vector3(0.0, 0.040, 0.010) if occupied else Vector3.ZERO)
	var qf_scale: Vector3 = (
		Vector3(_quilt_fold_base_scale.x * 1.01, _quilt_fold_base_scale.y * 1.16, _quilt_fold_base_scale.z * 1.02)
		if occupied
		else _quilt_fold_base_scale
	)

	if not is_inside_tree() or duration <= 0.0:
		if _quilt_main != null:
			_quilt_main.position = qm_pos
			_quilt_main.scale = qm_scale
		if _quilt_fold != null:
			_quilt_fold.position = qf_pos
			_quilt_fold.scale = qf_scale
		if _pillow_accent != null:
			_pillow_accent.position = pa_pos
			_pillow_accent.rotation = pa_rot
		set_process(_should_process())
		return

	_bed_tween = create_tween()
	_bed_tween.set_parallel(true)
	_bed_tween.set_trans(Tween.TRANS_CUBIC)
	_bed_tween.set_ease(Tween.EASE_IN_OUT)
	if _quilt_main != null:
		_bed_tween.tween_property(_quilt_main, "position", qm_pos, duration)
		_bed_tween.tween_property(_quilt_main, "scale", qm_scale, duration)
	if _quilt_fold != null:
		_bed_tween.tween_property(_quilt_fold, "position", qf_pos, duration)
		_bed_tween.tween_property(_quilt_fold, "scale", qf_scale, duration)
	if _pillow_accent != null:
		_bed_tween.tween_property(_pillow_accent, "position", pa_pos, duration)
		_bed_tween.tween_property(_pillow_accent, "rotation", pa_rot, duration)
	set_process(_should_process())


func animate_bed_cover(occupied: bool, duration: float = 0.40) -> void:
	set_bed_quilt_state("tucked" if occupied else "flat", duration)


func slide_desk_chair(pulled_out: bool, duration: float = 0.32) -> void:
	slide_desk_chair_to(DESK_CHAIR_PULL_OFFSET_Z if pulled_out else 0.0, duration)


func slide_desk_chair_to(offset_z: float, duration: float = 0.32) -> void:
	if _desk_chair_parts.is_empty():
		return
	if _chair_tween != null and _chair_tween.is_valid():
		_chair_tween.kill()

	var offset: Vector3 = Vector3(0.0, 0.0, offset_z)

	if not is_inside_tree() or duration <= 0.0:
		for i: int in range(_desk_chair_parts.size()):
			var part: Node3D = _desk_chair_parts[i]
			if is_instance_valid(part):
				part.position = _desk_chair_base_pos[i] + offset
		return

	_chair_tween = create_tween()
	_chair_tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_chair_tween.set_parallel(true)
	_chair_tween.set_trans(Tween.TRANS_CUBIC)
	_chair_tween.set_ease(Tween.EASE_IN_OUT)
	for i: int in range(_desk_chair_parts.size()):
		var part: Node3D = _desk_chair_parts[i]
		if is_instance_valid(part):
			var target_pos: Vector3 = _desk_chair_base_pos[i] + offset
			_chair_tween.tween_property(part, "position", target_pos, duration)


func take_desk_pencil() -> void:
	if _desk_pencil != null:
		_desk_pencil.visible = false


func return_desk_pencil() -> void:
	if _desk_pencil != null:
		_desk_pencil.visible = true


func get_seat_surface(slot_idx: int) -> MeshInstance3D:
	if is_instance_valid(_desk_chair_seat):
		return _desk_chair_seat
	if slot_idx == 0:
		return _seat_cushion_l as MeshInstance3D
	if slot_idx == 1:
		return _seat_cushion_r as MeshInstance3D
	return null


func take_table_mug() -> void:
	if _table_mug != null:
		_table_mug.visible = false
	if _table_mug_tea != null:
		_table_mug_tea.visible = false


func return_table_mug() -> void:
	if _table_mug != null:
		_table_mug.visible = true
	if _table_mug_tea != null:
		_table_mug_tea.visible = true


func compress_sofa_cushion(occupied: bool, slot_idx: int = 0, duration: float = 0.30) -> void:
	var cushion: Node3D = null
	var base_pos: Vector3 = Vector3.ZERO
	var base_scale: Vector3 = Vector3.ONE

	if slot_idx == 0:
		cushion = _seat_cushion_l
		base_pos = _cushion_l_base_pos
		base_scale = _cushion_l_base_scale
		if _cushion_l_tween != null and _cushion_l_tween.is_valid():
			_cushion_l_tween.kill()
	elif slot_idx == 1:
		cushion = _seat_cushion_r
		base_pos = _cushion_r_base_pos
		base_scale = _cushion_r_base_scale
		if _cushion_r_tween != null and _cushion_r_tween.is_valid():
			_cushion_r_tween.kill()
	else:
		return

	if cushion == null:
		return

	# Keep cushion underside planted on SofaDeck while top sinks ~3.8cm under weight
	var target_pos: Vector3 = base_pos + (Vector3(0.0, -0.019, 0.0) if occupied else Vector3.ZERO)
	var target_scale: Vector3 = (
		Vector3(base_scale.x * 1.03, base_scale.y * 0.80, base_scale.z * 1.03)
		if occupied
		else base_scale
	)

	if not is_inside_tree() or duration <= 0.0:
		cushion.position = target_pos
		cushion.scale = target_scale
		return

	var tw: Tween = create_tween()
	tw.set_parallel(true)
	tw.set_trans(Tween.TRANS_CUBIC)
	tw.set_ease(Tween.EASE_OUT)
	tw.tween_property(cushion, "position", target_pos, duration)
	tw.tween_property(cushion, "scale", target_scale, duration)

	if slot_idx == 0:
		_cushion_l_tween = tw
	else:
		_cushion_r_tween = tw


# =============================================================================
# Interaction Lifecycle Effects & Legacy Slot-0 Compatibility
# =============================================================================
func begin_interaction_effect(action_name: String) -> void:
	if furniture_id == "Desk_01" and _monitor_mesh != null:
		var mat: StandardMaterial3D = _monitor_mesh.get_active_material(0) as StandardMaterial3D
		if mat != null:
			mat.emission_enabled = true
			mat.emission = Color("#A8DCFF") if action_name == "study" else Color("#C4F0E0")
			mat.emission_energy_multiplier = 1.35


func end_interaction_effect() -> void:
	if furniture_id == "Fridge_01":
		close_fridge_door(0.35)
		restock_shelf_pudding()
	elif furniture_id == "Desk_01":
		if _monitor_mesh != null:
			var mat: StandardMaterial3D = _monitor_mesh.get_active_material(0) as StandardMaterial3D
			if mat != null:
				mat.emission_energy_multiplier = _monitor_base_emission
		return_desk_pencil()
		slide_desk_chair(false, 0.32)
	elif furniture_id == "Bed_01":
		set_bed_body_weight(false, false, 0.36)
		set_bed_quilt_state("flat", 0.40)
	elif furniture_id == "Sofa_01":
		# The mug belongs to the left-seat interaction, regardless of the right seat.
		if _slots.is_empty() or _slots[0].occupant_id.is_empty():
			return_table_mug()
		for idx: int in range(_slots.size()):
			if _slots[idx].occupant_id.is_empty():
				compress_sofa_cushion(false, idx, 0.30)


func get_interact_global_position() -> Vector3:
	if interact_point != null:
		if interact_point.is_inside_tree():
			return interact_point.global_position
		return transform * interact_point.position
	return global_position if is_inside_tree() else position


func get_action_anchor_global_position() -> Vector3:
	if action_anchor != null:
		if action_anchor.is_inside_tree():
			return action_anchor.global_position
		return transform * action_anchor.position
	return get_interact_global_position()


func get_action_world_yaw_rad() -> float:
	return rotation.y + deg_to_rad(action_facing_yaw_deg)


func get_face_target_position() -> Vector3:
	return global_position if is_inside_tree() else position


func supports_action(action_name: String) -> bool:
	return supported_actions.has(action_name)


# =============================================================================
# Safe Typed Dictionary Readers (No Variant `:=` Inference)
# =============================================================================
func _dict_vec3(dict: Dictionary, key: String, fallback: Vector3) -> Vector3:
	if dict.has(key):
		var raw: Variant = dict[key]
		if raw is Vector3:
			return raw as Vector3
	return fallback


func _dict_float(dict: Dictionary, key: String, fallback: float) -> float:
	if dict.has(key):
		var raw: Variant = dict[key]
		if raw is float or raw is int:
			return float(raw)
	return fallback
