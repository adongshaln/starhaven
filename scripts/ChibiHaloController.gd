class_name ChibiHaloController
extends Node3D

## Character-agnostic Halo controller for 3D miniature chibi models.
## Automatically discovers any non-FX/non-weapon *halo* MeshInstance3D, preserves
## baked vertex offsets by strictly pivoting all rotations/pulses around
## mesh.get_aabb().get_center() (pos_comp = pivot - basis_rot * pivot), drives
## smooth 2nd-order damped spring following from ChibiMotionRig.live_head_world,
## handles sleep fade-out/extinguish with independent StandardMaterial3D clones,
## and gracefully no-ops on non-halo characters.

const _MotionRigType = preload("res://scripts/ChibiMotionRig.gd")

const HAPPY_PULSE_DURATION_SEC: float = 0.58
const SLEEP_FADE_OUT_SPEED: float = 1.35
const SLEEP_FADE_IN_SPEED: float = 1.75
const SLEEP_FLOAT_LIFT_M: float = 0.068
const TELEPORT_SNAP_DIST_M: float = 0.75
const MAX_SPRING_LAG_M: float = 0.13
const MAX_SKEL_HEAD_DELTA_M: float = 0.38


class HaloSurfaceRecord:
	var surface_idx: int = 0
	var mat: StandardMaterial3D = null
	var orig_transparency: BaseMaterial3D.Transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	var orig_depth_draw: BaseMaterial3D.DepthDrawMode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
	var orig_alpha: float = 1.0
	var orig_emission_enabled: bool = false
	var orig_emission: Color = Color.BLACK
	var orig_emission_energy: float = 1.0


# =============================================================================
# Public API Property
# =============================================================================
var has_halo_mesh: bool = false

# =============================================================================
# Internal References & State
# =============================================================================
var _halo_mesh: MeshInstance3D = null
var _halo_parent: Node3D = null
var _motion_rig: _MotionRigType = null
var _surface_records: Array[HaloSurfaceRecord] = []
var _orig_cast_shadow: GeometryInstance3D.ShadowCastingSetting = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

var _base_local_transform: Transform3D = Transform3D.IDENTITY
var _local_aabb_center: Vector3 = Vector3.ZERO

var _head_ref_initialized: bool = false
var _base_head_in_parent: Vector3 = Vector3.ZERO
var _spring_initialized: bool = false
var _spring_center_world: Vector3 = Vector3.ZERO
var _spring_vel_world: Vector3 = Vector3.ZERO

var _is_sleeping: bool = false
var _alpha: float = 1.0
var _hover_time: float = 0.0
var _happy_pulse_timer: float = 0.0
var _last_applied_alpha: float = -1.0
var _last_applied_pulse: float = -1.0


func _ready() -> void:
	# Run after ChibiAgent / movement updates so head anchors are fresh
	process_priority = 20


# =============================================================================
# Public API Methods
# =============================================================================
func setup(model_root: Node3D, motion_rig: _MotionRigType, enabled: bool = true) -> bool:
	_clear_state()
	_motion_rig = motion_rig

	if model_root == null or not is_instance_valid(model_root):
		has_halo_mesh = false
		return false

	var found_mesh: MeshInstance3D = _find_halo_mesh(model_root)
	if found_mesh == null:
		has_halo_mesh = false
		return false

	if not enabled:
		found_mesh.visible = false
		has_halo_mesh = false
		return false

	var parent_node: Node = found_mesh.get_parent()
	if not (parent_node is Node3D):
		has_halo_mesh = false
		return false

	_halo_mesh = found_mesh
	_halo_parent = parent_node as Node3D
	_orig_cast_shadow = _halo_mesh.cast_shadow
	_base_local_transform = _halo_mesh.transform
	_local_aabb_center = _halo_mesh.get_aabb().get_center()
	_halo_mesh.visible = true
	has_halo_mesh = true

	_clone_surface_materials()
	_try_capture_initial_references()
	_apply_material_state(0.0, true)
	return true


func set_sleeping(sleeping: bool) -> void:
	_is_sleeping = sleeping
	if _is_sleeping:
		_happy_pulse_timer = 0.0


func pulse_happy() -> void:
	if not has_halo_mesh or _is_sleeping:
		return
	_happy_pulse_timer = HAPPY_PULSE_DURATION_SEC


func reset_immediately() -> void:
	if not has_halo_mesh or not is_instance_valid(_halo_mesh) or not is_instance_valid(_halo_parent):
		return

	_happy_pulse_timer = 0.0
	_spring_vel_world = Vector3.ZERO
	_alpha = 0.0 if _is_sleeping else 1.0

	if _halo_parent.is_inside_tree():
		_try_capture_initial_references()
		var target_center: Vector3 = _compute_target_center_world()
		_spring_center_world = target_center
		_spring_initialized = true
		_apply_halo_transform(target_center, Vector3.ZERO, 0.0)
	else:
		_halo_mesh.transform = _base_local_transform
		_spring_initialized = false

	_apply_material_state(0.0, true)


# =============================================================================
# Per-Frame Update
# =============================================================================
func _process(delta: float) -> void:
	if not has_halo_mesh:
		return
	if not is_instance_valid(_halo_mesh) or not is_instance_valid(_halo_parent):
		has_halo_mesh = false
		return
	if not _halo_parent.is_inside_tree():
		return

	var dt: float = clampf(delta, 0.001, 0.05)
	_hover_time += dt

	# Ensure material clones stay bound even if another helper updated overrides after setup()
	_verify_cloned_materials()

	# Lazily capture head reference once SkeletonModifier3D has published live_head_world
	if not _head_ref_initialized:
		_try_capture_initial_references()

	# Smoothly transition sleep fade alpha (1.0 awake -> 0.0 asleep)
	var target_alpha: float = 0.0 if _is_sleeping else 1.0
	var fade_speed: float = SLEEP_FADE_OUT_SPEED if _is_sleeping else SLEEP_FADE_IN_SPEED
	_alpha = move_toward(_alpha, target_alpha, fade_speed * dt)

	# Advance happy pulse envelope
	var pulse_env: float = 0.0
	if _happy_pulse_timer > 0.0:
		_happy_pulse_timer = maxf(0.0, _happy_pulse_timer - dt)
		var progress: float = 1.0 - (_happy_pulse_timer / HAPPY_PULSE_DURATION_SEC)
		pulse_env = sin(clampf(progress, 0.0, 1.0) * PI)

	_apply_material_state(pulse_env, false)

	# Skip transform math if fully invisible while asleep (keep spring synced for clean wake-up)
	var target_center_w: Vector3 = _compute_target_center_world()
	if not _spring_initialized:
		_spring_center_world = target_center_w
		_spring_vel_world = Vector3.ZERO
		_spring_initialized = true
	else:
		var disp_to_target: Vector3 = target_center_w - _spring_center_world
		if disp_to_target.length() > TELEPORT_SNAP_DIST_M:
			_spring_center_world = target_center_w
			_spring_vel_world = Vector3.ZERO
		else:
			var substeps: int = 2 if dt > 0.022 else 1
			var sub_dt: float = dt / float(substeps)
			var stiffness: float = 115.0
			var damping: float = 14.5
			for _s: int in range(substeps):
				var accel: Vector3 = (target_center_w - _spring_center_world) * stiffness - _spring_vel_world * damping
				_spring_vel_world += accel * sub_dt
				_spring_center_world += _spring_vel_world * sub_dt

			var lag_vec: Vector3 = _spring_center_world - target_center_w
			if lag_vec.length() > MAX_SPRING_LAG_M:
				_spring_center_world = target_center_w + lag_vec.normalized() * MAX_SPRING_LAG_M
				_spring_vel_world *= 0.5

	if _alpha <= 0.005:
		return

	var spring_lag_w: Vector3 = _spring_center_world - target_center_w
	_apply_halo_transform(_spring_center_world, spring_lag_w, pulse_env)


# =============================================================================
# Pivot-Compensated Transform Calculation (Protects Baked-Offset Geometry!)
# =============================================================================
func _compute_target_center_world() -> Vector3:
	var rigid_center_w: Vector3 = _halo_parent.global_transform * (_base_local_transform * _local_aabb_center)
	if _head_ref_initialized and _motion_rig != null and is_instance_valid(_motion_rig) and _motion_rig.has_live_head:
		var head_w: Vector3 = _motion_rig.get_synced_head_world()
		var curr_head_in_parent: Vector3 = _halo_parent.global_transform.affine_inverse() * head_w
		var skel_delta_w: Vector3 = _halo_parent.global_transform.basis * (curr_head_in_parent - _base_head_in_parent)
		if skel_delta_w.length() > MAX_SKEL_HEAD_DELTA_M:
			skel_delta_w = skel_delta_w.normalized() * MAX_SKEL_HEAD_DELTA_M
		return rigid_center_w + skel_delta_w
	return rigid_center_w


func _apply_halo_transform(center_world: Vector3, spring_lag_world: Vector3, pulse_env: float) -> void:
	var rigid_center_w: Vector3 = _halo_parent.global_transform * (_base_local_transform * _local_aabb_center)
	var up_w: Vector3 = Vector3.UP
	if _motion_rig != null and is_instance_valid(_motion_rig) and _motion_rig.has_live_head:
		var head_up: Vector3 = _motion_rig.live_head_up_world
		if head_up.length_squared() > 0.25:
			up_w = head_up.normalized()

	# 1. Gentle floating bob + sleep dissolve upward drift + happy hop
	var hover_y: float = sin(_hover_time * 2.15) * 0.011 * _alpha
	var sleep_lift: float = SLEEP_FLOAT_LIFT_M * (1.0 - _alpha)
	var happy_hop: float = 0.032 * pulse_env
	var total_world_offset: Vector3 = (center_world - rigid_center_w) + up_w * (hover_y + happy_hop) + Vector3.UP * sleep_lift

	# 2. Gentle world-space levitation sway + spring-lag inertial tilt
	var sway_x: float = sin(_hover_time * 1.45) * deg_to_rad(2.2)
	var sway_z: float = cos(_hover_time * 1.15) * deg_to_rad(2.2)
	var r_world: Basis = Basis.from_euler(Vector3(sway_x, 0.0, sway_z))

	var lag_horiz: Vector3 = spring_lag_world - up_w * spring_lag_world.dot(up_w)
	var lag_len: float = lag_horiz.length()
	if lag_len > 0.002:
		var tilt_axis: Vector3 = up_w.cross(lag_horiz)
		if tilt_axis.length_squared() > 0.00001:
			var tilt_angle: float = clampf(lag_len * 1.45, 0.0, deg_to_rad(11.0))
			r_world = Basis(tilt_axis.normalized(), tilt_angle) * r_world

	# 3. Convert world rotation into halo mesh local orthonormal frame & pivot strictly at _local_aabb_center!
	var base_world_basis: Basis = (_halo_parent.global_transform * _base_local_transform).basis.orthonormalized()
	var r_mesh_local: Basis = (base_world_basis.inverse() * r_world * base_world_basis).orthonormalized()

	var pulse_scale: float = 1.0 + 0.075 * pulse_env
	var basis_rot: Basis = r_mesh_local.scaled(Vector3.ONE * pulse_scale)
	var pos_comp: Vector3 = _local_aabb_center - basis_rot * _local_aabb_center

	var final_xf: Transform3D = _base_local_transform * Transform3D(basis_rot, pos_comp)
	var parent_inv_basis: Basis = _halo_parent.global_transform.basis.inverse()
	final_xf.origin += parent_inv_basis * total_world_offset
	_halo_mesh.transform = final_xf


# =============================================================================
# Material Cloning & Sleep Transparency / Emission Control
# =============================================================================
func _clone_surface_materials() -> void:
	_surface_records.clear()
	if _halo_mesh == null or _halo_mesh.mesh == null:
		return

	var surf_count: int = _halo_mesh.mesh.get_surface_count()
	for idx: int in range(surf_count):
		var active_mat: Material = _halo_mesh.get_active_material(idx)
		var cloned: StandardMaterial3D = null
		if active_mat is StandardMaterial3D:
			cloned = (active_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
		elif active_mat == null:
			cloned = StandardMaterial3D.new()
		else:
			# Non-StandardMaterial3D (e.g. ShaderMaterial): skip overriding
			continue

		var rec: HaloSurfaceRecord = HaloSurfaceRecord.new()
		rec.surface_idx = idx
		rec.mat = cloned
		rec.orig_transparency = cloned.transparency
		rec.orig_depth_draw = cloned.depth_draw_mode
		rec.orig_alpha = cloned.albedo_color.a
		rec.orig_emission_enabled = cloned.emission_enabled
		rec.orig_emission = cloned.emission
		rec.orig_emission_energy = cloned.emission_energy_multiplier

		_halo_mesh.set_surface_override_material(idx, cloned)
		_surface_records.append(rec)


func _verify_cloned_materials() -> void:
	if _halo_mesh == null or _halo_mesh.mesh == null:
		return
	for rec: HaloSurfaceRecord in _surface_records:
		var current_override: Material = _halo_mesh.get_surface_override_material(rec.surface_idx)
		if current_override != rec.mat and current_override is StandardMaterial3D:
			# Another helper replaced the override after setup(); adopt and re-clone cleanly
			var adopted: StandardMaterial3D = (current_override as StandardMaterial3D).duplicate() as StandardMaterial3D
			rec.mat = adopted
			rec.orig_transparency = adopted.transparency
			rec.orig_depth_draw = adopted.depth_draw_mode
			rec.orig_alpha = adopted.albedo_color.a
			rec.orig_emission_enabled = adopted.emission_enabled
			rec.orig_emission = adopted.emission
			rec.orig_emission_energy = adopted.emission_energy_multiplier
			_halo_mesh.set_surface_override_material(rec.surface_idx, adopted)
			_last_applied_alpha = -1.0


func _apply_material_state(pulse_env: float, force: bool) -> void:
	if _halo_mesh == null or not is_instance_valid(_halo_mesh):
		return
	if not force and absf(_alpha - _last_applied_alpha) < 0.002 and absf(pulse_env - _last_applied_pulse) < 0.002:
		return

	_last_applied_alpha = _alpha
	_last_applied_pulse = pulse_env

	if _alpha <= 0.005:
		_halo_mesh.visible = false
		_halo_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for rec: HaloSurfaceRecord in _surface_records:
			if rec.mat == null:
				continue
			rec.mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			var c_zero: Color = rec.mat.albedo_color
			c_zero.a = 0.0
			rec.mat.albedo_color = c_zero
			rec.mat.emission_energy_multiplier = 0.0
		return

	_halo_mesh.visible = true
	var is_fading: bool = (_alpha < 0.995)
	if is_fading:
		_halo_mesh.cast_shadow = (
			_orig_cast_shadow
			if _alpha >= 0.45
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		)
	else:
		_halo_mesh.cast_shadow = _orig_cast_shadow

	for rec: HaloSurfaceRecord in _surface_records:
		if rec.mat == null:
			continue
		if is_fading:
			rec.mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			rec.mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			var c_fade: Color = rec.mat.albedo_color
			c_fade.a = rec.orig_alpha * _alpha
			rec.mat.albedo_color = c_fade
			rec.mat.emission_enabled = rec.orig_emission_enabled
			rec.mat.emission = rec.orig_emission
			rec.mat.emission_energy_multiplier = rec.orig_emission_energy * _alpha
		else:
			# Fully awake: restore crisp opaque rendering mode
			rec.mat.transparency = rec.orig_transparency
			rec.mat.depth_draw_mode = rec.orig_depth_draw
			var c_full: Color = rec.mat.albedo_color
			c_full.a = rec.orig_alpha
			rec.mat.albedo_color = c_full

			if pulse_env > 0.01:
				rec.mat.emission_enabled = true
				if rec.orig_emission_enabled:
					rec.mat.emission = rec.orig_emission
					rec.mat.emission_energy_multiplier = rec.orig_emission_energy + 0.55 * pulse_env
				else:
					# Soft luminous glow in the halo's own texture/albedo hue without washing out to white
					rec.mat.emission_texture = rec.mat.albedo_texture
					rec.mat.emission = Color(
						rec.mat.albedo_color.r,
						rec.mat.albedo_color.g,
						rec.mat.albedo_color.b,
						1.0
					)
					rec.mat.emission_energy_multiplier = 0.42 * pulse_env
			else:
				rec.mat.emission_enabled = rec.orig_emission_enabled
				rec.mat.emission = rec.orig_emission
				rec.mat.emission_energy_multiplier = rec.orig_emission_energy


# =============================================================================
# Helpers
# =============================================================================
func _try_capture_initial_references() -> void:
	if _halo_parent == null or not is_instance_valid(_halo_parent) or not _halo_parent.is_inside_tree():
		return
	if _motion_rig != null and is_instance_valid(_motion_rig) and _motion_rig.has_live_head:
		var head_w: Vector3 = _motion_rig.get_synced_head_world()
		_base_head_in_parent = _halo_parent.global_transform.affine_inverse() * head_w
		_head_ref_initialized = true
	if not _spring_initialized:
		_spring_center_world = _compute_target_center_world()
		_spring_vel_world = Vector3.ZERO
		_spring_initialized = true


func _find_halo_mesh(root_node: Node) -> MeshInstance3D:
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D:
			var mi: MeshInstance3D = node as MeshInstance3D
			var lower: String = mi.name.to_lower()
			var excluded: bool = lower.contains("fx") or lower.contains("ex") or lower.contains("weapon")
			if lower.contains("halo") and not excluded and mi.mesh != null:
				return mi
		for child: Node in node.get_children():
			stack.append(child)
	return null


func _clear_state() -> void:
	has_halo_mesh = false
	_halo_mesh = null
	_halo_parent = null
	_motion_rig = null
	_surface_records.clear()
	_base_local_transform = Transform3D.IDENTITY
	_local_aabb_center = Vector3.ZERO
	_head_ref_initialized = false
	_base_head_in_parent = Vector3.ZERO
	_spring_initialized = false
	_spring_center_world = Vector3.ZERO
	_spring_vel_world = Vector3.ZERO
	_is_sleeping = false
	_alpha = 1.0
	_hover_time = 0.0
	_happy_pulse_timer = 0.0
	_last_applied_alpha = -1.0
	_last_applied_pulse = -1.0
