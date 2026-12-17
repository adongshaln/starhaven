class_name ChibiMotionRig
extends SkeletonModifier3D

## Character-agnostic procedural motion rig (Godot 4.7 SkeletonModifier3D).
## Provides:
##  1. Multi-convention bone discovery (Bip001 / Humanoid / VRM / Mixamo)
##  2. UpperArm + Forearm elbow-articulated pose solver (24 pose modes)
##  3. Adaptive 2nd-order damped spring chains for hair/ahoge/tails/ears/wings/ribbons/skirts
##  4. Natural randomized blinking, sleep/drowse eyelids, safe iris vertical squash, eyebrow emotions
##  5. Smooth Neck(30%) + Head(70%) gaze tracking with yaw/pitch limits
##  6. Live world-space hand & head anchors for prop holding and halo following

const TELEPORT_THRESHOLD_M: float = 0.60
const BLINK_DURATION_SEC: float = 0.14
const DOUBLE_BLINK_GAP_SEC: float = 0.075
const DOUBLE_BLINK_CHANCE: float = 0.15
const LOOK_YAW_MAX_DEG: float = 38.0
const LOOK_PITCH_MIN_DEG: float = -18.0
const LOOK_PITCH_MAX_DEG: float = 22.0
const DANGLE_MAX_DEG: float = 14.0


class SpringBone:
	var bone_idx: int = -1
	var is_head_group: bool = true
	var is_skirt_garment: bool = false
	var is_skirt_front: bool = false
	var is_skirt_side: bool = false
	var is_skirt_back: bool = false
	var is_wing: bool = false
	var is_back_ribbon: bool = false
	var is_pelvis_accessory: bool = false
	var is_upward: bool = false
	var is_front_bang: bool = false
	var chain_depth: int = 0
	var max_chain_depth: int = 0
	var rest_out_deg: float = 0.0
	var stiffness: float = 115.0
	var damping: float = 13.5
	var max_angle_rad: float = 0.22
	var vel_gain: float = 0.14
	var phase_offset: float = 0.0
	var radial_xz: Vector2 = Vector2.ZERO
	var angle: Vector2 = Vector2.ZERO
	var velocity: Vector2 = Vector2.ZERO
	var contact_samples: Array[GarmentContact] = []


class GarmentContact:
	var joints: PackedInt32Array = []
	var bind_points: PackedVector3Array = []
	var weights: PackedFloat32Array = []
	var controlled_weight: float = 0.0


# =============================================================================
# Public API Properties (Strict Interface Contract)
# =============================================================================
var owner_chibi: Node3D = null
var pose_mode: String = "stand"
var anim_time: float = 0.0
var emotion_state: String = "normal"
var drag_velocity: Vector3 = Vector3.ZERO
var seat_surface: MeshInstance3D

# Ground-speed-locked natural walk gait driver properties
var walk_cycle_phase: float = 0.0
var walk_speed_norm: float = 0.0
var walk_turn_bank: float = 0.0
var walk_holding_umbrella: bool = false

var has_live_hands: bool = false
var live_left_hand_world: Vector3 = Vector3.ZERO
var live_right_hand_world: Vector3 = Vector3.ZERO
var live_mid_hands_world: Vector3 = Vector3.ZERO

var has_live_head: bool = false
var live_head_world: Vector3 = Vector3.ZERO
var live_head_up_world: Vector3 = Vector3.UP

var discovered_spring_bone_count: int = 0

# =============================================================================
# Cached Core Bone Indices
# =============================================================================
var _cached_skel_id: int = 0
var _bones_cached: bool = false
var _seat_samples_cached: bool = false

var _idx_pelvis: int = -1
var _idx_spine: int = -1
var _idx_spine1: int = -1
var _idx_neck: int = -1
var _idx_head: int = -1
var _idx_l_thigh: int = -1
var _idx_r_thigh: int = -1
var _idx_l_hip_helper: int = -1
var _idx_r_hip_helper: int = -1
var _idx_l_calf: int = -1
var _idx_r_calf: int = -1
var _idx_l_foot: int = -1
var _idx_r_foot: int = -1
var _idx_l_clavicle: int = -1
var _idx_r_clavicle: int = -1
var _idx_l_uarm: int = -1
var _idx_r_uarm: int = -1
var _idx_l_farm: int = -1
var _idx_r_farm: int = -1
var _idx_l_hand: int = -1
var _idx_r_hand: int = -1

# Optional facial bones (always guarded by >= 0)
var _idx_eyelid_up_l: int = -1
var _idx_eyelid_up_r: int = -1
var _idx_eyelid_dn_l: int = -1
var _idx_eyelid_dn_r: int = -1
var _idx_iris_l: int = -1
var _idx_iris_r: int = -1
var _idx_brow_l1: int = -1
var _idx_brow_l2: int = -1
var _idx_brow_r1: int = -1
var _idx_brow_r2: int = -1

# Character-agnostic reference vectors measured once at bone cache time
var _head_local_up: Vector3 = Vector3.UP
var _head_local_fwd: Vector3 = Vector3.FORWARD
var _live_head_skel_origin: Vector3 = Vector3.ZERO
var _live_left_hand_local: Vector3 = Vector3.ZERO
var _live_right_hand_local: Vector3 = Vector3.ZERO
var _live_body_bottom: Vector3 = Vector3.ZERO
var _live_body_top: Vector3 = Vector3.ZERO
var _has_live_body: bool = false
var _eye_open_span: float = 0.049
var _iris_l_up_axis: int = -1
var _iris_r_up_axis: int = -1
var _rest_shoulder_h: float = 0.595
var _rest_head_h: float = 0.674

# =============================================================================
# Smooth Pose Blending State
# =============================================================================
var _sit_blend: float = 0.0
var _lie_blend: float = 0.0
var _back_skirt_pos_offset_active: bool = false
var _back_skirt_scale_active: bool = false
var _wing_ribbon_scale_active: bool = false
var _leg_rest_blend: float = 0.0
var _l_arm_rest_blend: float = 0.0
var _r_arm_rest_blend: float = 0.0
var _calf_extra_l_deg: float = 0.0
var _calf_extra_r_deg: float = 0.0
var _lie_thigh_l_deg: float = 0.0
var _lie_thigh_r_deg: float = 0.0
var _lie_thigh_roll_l_deg: float = 0.0
var _lie_thigh_roll_r_deg: float = 0.0
var _lie_calf_l_deg: float = 0.0
var _lie_calf_r_deg: float = 0.0
var _spine_fwd_deg: float = 0.0
var _spine_roll_deg: float = 0.0
var _head_pitch_deg: float = 0.0
var _head_roll_deg: float = 0.0
var _head_yaw_deg: float = 0.0

var _l_uarm_pitch_deg: float = 0.0
var _r_uarm_pitch_deg: float = 0.0
var _l_uarm_in_deg: float = 0.0
var _r_uarm_in_deg: float = 0.0
var _l_uarm_out_deg: float = 0.0
var _r_uarm_out_deg: float = 0.0

var _l_farm_bend_deg: float = 0.0
var _r_farm_bend_deg: float = 0.0
var _l_farm_in_deg: float = 0.0
var _r_farm_in_deg: float = 0.0
var _l_farm_roll_deg: float = 0.0
var _r_farm_roll_deg: float = 0.0

# Held-dangle pendulum state (strictly clamped to +/-14 deg)
var _dangle_blend: float = 0.0
var _dangle_pitch_deg: float = 0.0
var _dangle_roll_deg: float = 0.0
var _dangle_pitch_vel: float = 0.0
var _dangle_roll_vel: float = 0.0

# Drowse helper value shared between posture and eyelids
var _drowse_droop: float = 0.0

# Smoothed additive walk gait augmentation state
var _walk_blend: float = 0.0
var _walk_bank_smooth: float = 0.0
var _walk_umbrella_blend: float = 0.0

# =============================================================================
# Gaze Tracking State
# =============================================================================
var _has_look_target: bool = false
var _look_target_world: Vector3 = Vector3.ZERO
var _look_requested_weight: float = 0.0
var _cur_look_weight: float = 0.0
var _cur_look_yaw_deg: float = 0.0
var _cur_look_pitch_deg: float = 0.0

# =============================================================================
# Blink & Eyebrow Expression State
# =============================================================================
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _blink_cooldown: float = 3.4
var _blink_active: bool = false
var _blink_elapsed: float = 0.0
var _blink_double_pending: bool = false
var _blink_gap_timer: float = 0.0
var _blink_close: float = 0.0
var _cur_base_eye_close: float = 0.0
var _cur_happy_cheek: float = 0.0

var _cur_brow_l1: float = 0.0
var _cur_brow_l2: float = 0.0
var _cur_brow_r1: float = 0.0
var _cur_brow_r2: float = 0.0

# =============================================================================
# Adaptive Spring Chain State
# =============================================================================
var _spring_bones: Array[SpringBone] = []
var _springs_initialized: bool = false
var _prev_head_world: Vector3 = Vector3.ZERO
var _prev_pelvis_world: Vector3 = Vector3.ZERO
var _prev_head_fwd_world: Vector3 = Vector3.FORWARD
var _skirt_spring_weight: float = 1.0


func _init() -> void:
	_rng.randomize()
	_blink_cooldown = _rng.randf_range(2.8, 5.6)


# =============================================================================
# Public Methods
# =============================================================================
func set_look_target(world_pos: Vector3, weight: float = 1.0) -> void:
	_look_target_world = world_pos
	_look_requested_weight = clampf(weight, 0.0, 1.0)
	_has_look_target = (_look_requested_weight > 0.001)


func clear_look_target() -> void:
	_has_look_target = false
	_look_requested_weight = 0.0


func trigger_blink(double_blink: bool = false) -> void:
	_blink_active = true
	_blink_elapsed = 0.0
	_blink_gap_timer = 0.0
	_blink_double_pending = double_blink
	_blink_cooldown = _rng.randf_range(2.8, 5.6)


func reset_springs() -> void:
	_springs_initialized = false
	_dangle_pitch_deg = 0.0
	_dangle_roll_deg = 0.0
	_dangle_pitch_vel = 0.0
	_dangle_roll_vel = 0.0
	for sb: SpringBone in _spring_bones:
		sb.angle = Vector2.ZERO
		sb.velocity = Vector2.ZERO


# =============================================================================
# Core SkeletonModifier3D Loop
# =============================================================================
func _process_modification_with_delta(delta: float) -> void:
	var skel: Skeleton3D = get_skeleton()
	if skel == null or not is_instance_valid(owner_chibi) or not skel.is_inside_tree():
		return

	if not _bones_cached or skel.get_instance_id() != _cached_skel_id:
		_cache_bones(skel)

	var dt: float = clampf(delta, 0.001, 0.05)
	var body_ref: Node3D = owner_chibi
	var bob_node: Variant = owner_chibi.get("visual_bob_root")
	if bob_node is Node3D and is_instance_valid(bob_node):
		body_ref = bob_node as Node3D
	var skel_inv: Basis = skel.global_transform.basis.orthonormalized().inverse()
	var chibi_basis: Basis = body_ref.global_transform.basis.orthonormalized()
	var axis_x: Vector3 = (skel_inv * chibi_basis.x).normalized()  # Character left (+X)
	var axis_y: Vector3 = (skel_inv * chibi_basis.y).normalized()  # Character up (+Y)
	var axis_z: Vector3 = (skel_inv * chibi_basis.z).normalized()  # Character forward (+Z)

	# 1. Update pose targets, held-dangle pendulum, and smooth blends
	_update_pose_blends(dt, chibi_basis)

	# 1b. Square contrapposto Cafe_Idle pelvis yaw in constrained poses (e.g. sleep/sit/props)
	_square_pelvis_yaw(skel, axis_x, axis_y, axis_z)
	_apply_walk_pelvis_pose(skel, axis_y, axis_z)

	# 2. Apply lower-body legs (Thigh -> Calf -> Foot -> Hip Helpers) and seated/lying skirt/dress/wing/ribbon anti-clipping
	_apply_leg_poses(skel, axis_x, axis_z)
	_apply_seated_skirt_poses(skel, axis_x, axis_z)
	_apply_seated_wings_and_ribbons(skel, axis_x, axis_z)
	_apply_lying_skirt_poses(skel, axis_x, axis_z)

	# 3. Apply torso spine (Spine -> Spine1)
	_apply_spine_poses(skel, axis_x, axis_y, axis_z)

	# 4. Apply arms & articulated forearms (UpperArm -> Forearm)
	_apply_arm_poses(skel, axis_x, axis_y, axis_z)

	# 5. Update & apply Neck(30%) + Head(70%) pose and gaze tracking
	_update_and_apply_head_and_gaze(skel, dt, chibi_basis, axis_x, axis_y, axis_z)

	# 6. Apply eyelids (random blink / sleep / drowse), safe iris squash & eyebrow emotion
	_update_and_apply_face(skel, dt)

	# 7. Integrate & apply adaptive spring bone chains (hair/ears/tails/wings/skirts)
	_update_and_apply_springs(skel, dt, chibi_basis, axis_x, axis_z)
	_keep_garment_above_seat(skel)

	# 8. Export live world-space hand & head coordinates for props & halo
	_export_live_anchors(skel)


# =============================================================================
# Bone Discovery & Adaptive Spring Chain Scanning
# =============================================================================
func _cache_bones(skel: Skeleton3D) -> void:
	_cached_skel_id = skel.get_instance_id()
	_bones_cached = true
	_seat_samples_cached = false
	_springs_initialized = false

	_idx_pelvis = _find_bone_aliases(skel, [
		"Bip001 Pelvis", "Hips", "J_Bip_C_Hips", "mixamorig:Hips", "Pelvis", "pelvis", "hips"
	], ["pelvis"], ["weapon", "shield"])
	if _idx_pelvis < 0:
		_idx_pelvis = _find_bone_aliases(skel, [], ["hips"], ["weapon", "shield"])

	_idx_spine = _find_bone_aliases(skel, [
		"Bip001 Spine", "Spine", "J_Bip_C_Spine", "mixamorig:Spine", "spine"
	], ["spine"], ["spine1", "spine2", "upper", "weapon"])

	_idx_spine1 = _find_bone_aliases(skel, [
		"Bip001 Spine1", "Chest", "UpperChest", "Spine1", "Spine2",
		"J_Bip_C_Chest", "J_Bip_C_UpperChest", "mixamorig:Spine1", "mixamorig:Spine2"
	], ["chest"], ["weapon"])

	_idx_neck = _find_bone_aliases(skel, [
		"Bip001 Neck", "Neck", "J_Bip_C_Neck", "mixamorig:Neck", "neck"
	], ["neck"], ["weapon", "hair", "ribbon", "scarf"])

	_idx_head = _find_bone_aliases(skel, [
		"Bip001 Head", "Head", "J_Bip_C_Head", "mixamorig:Head", "head"
	], ["head"], ["top", "end", "hair", "weapon", "cam"])

	_idx_l_thigh = _find_bone_aliases(skel, [
		"Bip001 L Thigh", "LeftUpperLeg", "J_Bip_L_UpperLeg", "mixamorig:LeftUpLeg",
		"LeftThigh", "L_Thigh", "Thigh_L", "thigh_l"
	], ["thigh", "l"], ["r_", "right", "twist"])

	_idx_r_thigh = _find_bone_aliases(skel, [
		"Bip001 R Thigh", "RightUpperLeg", "J_Bip_R_UpperLeg", "mixamorig:RightUpLeg",
		"RightThigh", "R_Thigh", "Thigh_R", "thigh_r"
	], ["thigh", "r"], ["l_", "left", "twist"])

	_idx_l_calf = _find_bone_aliases(skel, [
		"Bip001 L Calf", "LeftLowerLeg", "J_Bip_L_LowerLeg", "mixamorig:LeftLeg",
		"LeftCalf", "L_Calf", "Calf_L", "LeftShin", "shin_l"
	], ["calf", "l"], ["r_", "right", "twist"])

	_idx_r_calf = _find_bone_aliases(skel, [
		"Bip001 R Calf", "RightLowerLeg", "J_Bip_R_LowerLeg", "mixamorig:RightLeg",
		"RightCalf", "R_Calf", "Calf_R", "RightShin", "shin_r"
	], ["calf", "r"], ["l_", "left", "twist"])

	_idx_l_foot = _find_bone_aliases(skel, [
		"Bip001 L Foot", "LeftFoot", "J_Bip_L_Foot", "mixamorig:LeftFoot", "L_Foot"
	], ["foot", "left"], ["toe", "twist"])
	_idx_r_foot = _find_bone_aliases(skel, [
		"Bip001 R Foot", "RightFoot", "J_Bip_R_Foot", "mixamorig:RightFoot", "R_Foot"
	], ["foot", "right"], ["toe", "twist"])

	# Universal hip helper bone discovery (e.g. Bip001_B_L Hip / Bip001_B_R Hip under Thighs)
	_idx_l_hip_helper = -1
	_idx_r_hip_helper = -1
	_back_skirt_pos_offset_active = false
	_back_skirt_scale_active = false
	_wing_ribbon_scale_active = false
	var total_bones: int = skel.get_bone_count()
	for i: int in range(total_bones):
		var par_idx: int = skel.get_bone_parent(i)
		if par_idx < 0:
			continue
		var lower_name: String = skel.get_bone_name(i).to_lower()
		if not lower_name.contains("hip"):
			continue
		if _idx_l_thigh >= 0 and par_idx == _idx_l_thigh and _idx_l_hip_helper < 0:
			_idx_l_hip_helper = i
		elif _idx_r_thigh >= 0 and par_idx == _idx_r_thigh and _idx_r_hip_helper < 0:
			_idx_r_hip_helper = i

	_idx_l_clavicle = _find_bone_aliases(skel, [
		"Bip001 L Clavicle", "LeftShoulder", "J_Bip_L_Shoulder", "mixamorig:LeftShoulder",
		"L_Clavicle", "Clavicle_L", "clavicle_l"
	], ["clavicle", "l"], ["r_", "right", "twist"])

	_idx_r_clavicle = _find_bone_aliases(skel, [
		"Bip001 R Clavicle", "RightShoulder", "J_Bip_R_Shoulder", "mixamorig:RightShoulder",
		"R_Clavicle", "Clavicle_R", "clavicle_r"
	], ["clavicle", "r"], ["l_", "left", "twist"])

	_idx_l_uarm = _find_bone_aliases(skel, [
		"Bip001 L UpperArm", "LeftUpperArm", "J_Bip_L_UpperArm", "mixamorig:LeftArm",
		"L_UpperArm", "UpperArm_L", "upperarm_l"
	], ["upperarm", "l"], ["r_", "right", "twist"])

	_idx_r_uarm = _find_bone_aliases(skel, [
		"Bip001 R UpperArm", "RightUpperArm", "J_Bip_R_UpperArm", "mixamorig:RightArm",
		"R_UpperArm", "UpperArm_R", "upperarm_r"
	], ["upperarm", "r"], ["l_", "left", "twist"])

	_idx_l_farm = _find_bone_aliases(skel, [
		"Bip001 L Forearm", "LeftLowerArm", "J_Bip_L_LowerArm", "mixamorig:LeftForeArm",
		"LeftForearm", "L_Forearm", "Forearm_L", "forearm_l"
	], ["forearm", "l"], ["r_", "right", "twist"])

	_idx_r_farm = _find_bone_aliases(skel, [
		"Bip001 R Forearm", "RightLowerArm", "J_Bip_R_LowerArm", "mixamorig:RightForeArm",
		"RightForearm", "R_Forearm", "Forearm_R", "forearm_r"
	], ["forearm", "r"], ["l_", "left", "twist"])

	_idx_l_hand = _find_bone_aliases(skel, [
		"Bip001 L Hand", "LeftHand", "J_Bip_L_Hand", "mixamorig:LeftHand",
		"L_Hand", "Hand_L", "hand_l"
	], ["hand", "l"], ["r_", "right", "weapon"])

	_idx_r_hand = _find_bone_aliases(skel, [
		"Bip001 R Hand", "RightHand", "J_Bip_R_Hand", "mixamorig:RightHand",
		"R_Hand", "Hand_R", "hand_r"
	], ["hand", "r"], ["l_", "left", "weapon"])

	# Optional eyelid, iris, and eyebrow bones
	_idx_eyelid_up_l = _find_bone_aliases(skel, [
		"Bip001 eye_L", "eye_L", "eyelid_up_L", "UpperEyelid_L", "Eyelid_L"
	], [], [])
	_idx_eyelid_up_r = _find_bone_aliases(skel, [
		"Bip001 eye_R", "eye_R", "eyelid_up_R", "UpperEyelid_R", "Eyelid_R"
	], [], [])
	_idx_eyelid_dn_l = _find_bone_aliases(skel, [
		"Bip001 bone_eye_D_L", "bone_eye_D_L", "eyelid_down_L", "LowerEyelid_L"
	], [], [])
	_idx_eyelid_dn_r = _find_bone_aliases(skel, [
		"Bip001 bone_eye_D_R", "bone_eye_D_R", "eyelid_down_R", "LowerEyelid_R"
	], [], [])

	_idx_iris_l = _find_bone_aliases(skel, [
		"Bip001 Xtra_eyeL", "J_Adj_L_FaceEye", "LeftEye", "Eye_L", "eye_ball_L"
	], [], [])
	if _idx_iris_l == _idx_eyelid_up_l:
		_idx_iris_l = -1

	_idx_iris_r = _find_bone_aliases(skel, [
		"Bip001 Xtra_eyeR", "J_Adj_R_FaceEye", "RightEye", "Eye_R", "eye_ball_R"
	], [], [])
	if _idx_iris_r == _idx_eyelid_up_r:
		_idx_iris_r = -1

	_idx_brow_l1 = _find_bone_aliases(skel, [
		"Bip001 Xtra_eyeblowL1", "Bip001 Xtra_eyebrowL1", "eyebrow_L1", "Eyebrow_Inner_L"
	], [], [])
	_idx_brow_l2 = _find_bone_aliases(skel, [
		"Bip001 Xtra_eyeblowL2", "Bip001 Xtra_eyebrowL2", "eyebrow_L2", "Eyebrow_Outer_L"
	], [], [])
	_idx_brow_r1 = _find_bone_aliases(skel, [
		"Bip001 Xtra_eyeblowR1", "Bip001 Xtra_eyebrowR1", "eyebrow_R1", "Eyebrow_Inner_R"
	], [], [])
	_idx_brow_r2 = _find_bone_aliases(skel, [
		"Bip001 Xtra_eyeblowR2", "Bip001 Xtra_eyebrowR2", "eyebrow_R2", "Eyebrow_Outer_R"
	], [], [])

	_calibrate_head_and_eye_axes(skel)
	_scan_spring_bones(skel)


func _calibrate_head_and_eye_axes(skel: Skeleton3D) -> void:
	_head_local_up = Vector3.UP
	_head_local_fwd = Vector3.FORWARD
	_eye_open_span = 0.049
	_iris_l_up_axis = -1
	_iris_r_up_axis = -1

	if _idx_head < 0 or not is_instance_valid(owner_chibi):
		return

	var chibi_basis: Basis = owner_chibi.global_transform.basis.orthonormalized()
	var head_rest_world: Basis = (skel.global_transform * skel.get_bone_global_rest(_idx_head)).basis.orthonormalized()
	_head_local_up = (head_rest_world.inverse() * chibi_basis.y).normalized()
	_head_local_fwd = (head_rest_world.inverse() * chibi_basis.z).normalized()

	var head_up_skel: Vector3 = (skel.get_bone_global_rest(_idx_head).basis.orthonormalized() * _head_local_up).normalized()

	# Measure rest vertical opening between upper & lower eyelid for character-agnostic travel scaling
	if _idx_eyelid_up_l >= 0 and _idx_eyelid_dn_l >= 0:
		var up_p: int = skel.get_bone_parent(_idx_eyelid_up_l)
		var dn_p: int = skel.get_bone_parent(_idx_eyelid_dn_l)
		if up_p >= 0 and up_p == dn_p:
			var p_basis: Basis = skel.get_bone_global_rest(up_p).basis.orthonormalized()
			var up_in_par: Vector3 = (p_basis.inverse() * head_up_skel).normalized()
			var rest_u: Vector3 = skel.get_bone_rest(_idx_eyelid_up_l).origin
			var rest_d: Vector3 = skel.get_bone_rest(_idx_eyelid_dn_l).origin
			var measured_span: float = absf((rest_u - rest_d).dot(up_in_par))
			if measured_span > 0.005 and measured_span < 0.25:
				_eye_open_span = measured_span

	# Detect single dominant vertical local axis of each iris bone (for safe vertical squash only)
	_iris_l_up_axis = _detect_dominant_local_axis(skel, _idx_iris_l, head_up_skel)
	_iris_r_up_axis = _detect_dominant_local_axis(skel, _idx_iris_r, head_up_skel)

	# Measure character-agnostic standing rest shoulder & head height above sole in body_ref space
	_rest_shoulder_h = 0.595
	_rest_head_h = 0.674
	var body_ref: Node3D = owner_chibi
	var bob_node: Variant = owner_chibi.get("visual_bob_root")
	if bob_node is Node3D and is_instance_valid(bob_node):
		body_ref = bob_node as Node3D
	var inv_ref: Transform3D = body_ref.global_transform.affine_inverse()
	if _idx_head >= 0:
		var h_y: float = (inv_ref * (skel.global_transform * skel.get_bone_global_rest(_idx_head).origin)).y
		if h_y > 0.25 and h_y < 1.50:
			_rest_head_h = h_y
	if _idx_l_uarm >= 0 and _idx_r_uarm >= 0:
		var lu_y: float = (inv_ref * (skel.global_transform * skel.get_bone_global_rest(_idx_l_uarm).origin)).y
		var ru_y: float = (inv_ref * (skel.global_transform * skel.get_bone_global_rest(_idx_r_uarm).origin)).y
		var avg_sh: float = (lu_y + ru_y) * 0.5
		if avg_sh > 0.20 and avg_sh < 1.30:
			_rest_shoulder_h = avg_sh


func _detect_dominant_local_axis(skel: Skeleton3D, bone_idx: int, dir_skel: Vector3) -> int:
	if bone_idx < 0:
		return -1
	var b_basis: Basis = skel.get_bone_global_rest(bone_idx).basis.orthonormalized()
	var local_dir: Vector3 = (b_basis.inverse() * dir_skel).normalized()
	var ax: float = absf(local_dir.x)
	var ay: float = absf(local_dir.y)
	var az: float = absf(local_dir.z)
	if ax >= ay and ax >= az and ax > 0.75:
		return 0
	if ay >= ax and ay >= az and ay > 0.75:
		return 1
	if az >= ax and az >= ay and az > 0.75:
		return 2
	return -1


func _scan_spring_bones(skel: Skeleton3D) -> void:
	_spring_bones.clear()
	discovered_spring_bone_count = 0

	var bone_count: int = skel.get_bone_count()
	if bone_count <= 0:
		return

	var core_set: Dictionary = {}
	var core_indices: Array[int] = [
		_idx_pelvis, _idx_spine, _idx_spine1, _idx_neck, _idx_head,
		_idx_l_thigh, _idx_r_thigh, _idx_l_hip_helper, _idx_r_hip_helper,
		_idx_l_calf, _idx_r_calf,
		_idx_l_clavicle, _idx_r_clavicle,
		_idx_l_uarm, _idx_r_uarm, _idx_l_farm, _idx_r_farm,
		_idx_l_hand, _idx_r_hand,
		_idx_eyelid_up_l, _idx_eyelid_up_r, _idx_eyelid_dn_l, _idx_eyelid_dn_r,
		_idx_iris_l, _idx_iris_r,
		_idx_brow_l1, _idx_brow_l2, _idx_brow_r1, _idx_brow_r2
	]
	for idx: int in core_indices:
		if idx >= 0:
			core_set[idx] = true

	var chibi_basis: Basis = owner_chibi.global_transform.basis.orthonormalized() if is_instance_valid(owner_chibi) else Basis.IDENTITY
	# Derive squared rest-frame basis from L/R thigh rest positions so contrapposto idle yaw never skews radial_xz
	var rest_ref_basis: Basis = chibi_basis
	if _idx_l_thigh >= 0 and _idx_r_thigh >= 0:
		var l_th_w: Vector3 = skel.global_transform * skel.get_bone_global_rest(_idx_l_thigh).origin
		var r_th_w: Vector3 = skel.global_transform * skel.get_bone_global_rest(_idx_r_thigh).origin
		var up_w: Vector3 = chibi_basis.y.normalized()
		var hip_x: Vector3 = l_th_w - r_th_w
		hip_x -= up_w * hip_x.dot(up_w)
		if hip_x.length_squared() > 0.0001:
			var rx: Vector3 = hip_x.normalized()
			var rz: Vector3 = rx.cross(up_w).normalized()
			rest_ref_basis = Basis(rx, up_w, rz)
	var head_rest_w: Vector3 = (
		skel.global_transform * skel.get_bone_global_rest(_idx_head).origin
		if _idx_head >= 0
		else skel.global_position
	)
	var pelvis_rest_w: Vector3 = (
		skel.global_transform * skel.get_bone_global_rest(_idx_pelvis).origin
		if _idx_pelvis >= 0
		else skel.global_position
	)

	# Build first-child lookup for upward/downward direction detection
	var first_child: Dictionary = {}
	for i: int in range(bone_count):
		var par: int = skel.get_bone_parent(i)
		if par >= 0 and not first_child.has(par):
			first_child[par] = i

	var discovered_map: Dictionary = {}
	for i: int in range(bone_count):
		if core_set.has(i):
			continue
		var lower: String = skel.get_bone_name(i).to_lower()
		if _is_excluded_spring_name(lower):
			continue

		var is_head_kw: bool = _matches_head_spring_keyword(lower)
		var is_skirt_kw: bool = _matches_skirt_spring_keyword(lower)
		if not is_head_kw and not is_skirt_kw:
			continue

		var under_head: bool = _is_descendant_of(skel, i, _idx_head) or _is_descendant_of(skel, i, _idx_neck)
		var under_upper_body: bool = (
			(_idx_spine >= 0 and _is_descendant_of(skel, i, _idx_spine))
			or (_idx_spine1 >= 0 and _is_descendant_of(skel, i, _idx_spine1))
			or under_head
		)
		# Guard generic "ear" against stray non-head bones unless explicitly tagged
		if lower.contains("ear") and not (lower.contains("hair") or lower.contains("tail") or lower.contains("ahoge") or lower.contains("wing") or lower.contains("ribbon") or lower.contains("scarf")):
			if not under_head and not lower.contains("_ear") and not lower.contains("ear_"):
				continue

		var sb: SpringBone = SpringBone.new()
		sb.bone_idx = i
		sb.is_skirt_garment = is_skirt_kw and (not under_upper_body) and (not lower.contains("frill"))
		sb.is_head_group = (not sb.is_skirt_garment) and (under_head or lower.contains("hair") or lower.contains("ahoge") or lower.contains("ear"))
		sb.is_wing = lower.contains("wing")
		sb.is_back_ribbon = (
			(not sb.is_head_group)
			and (not sb.is_skirt_garment)
			and (not sb.is_wing)
			and (lower.contains("ribbon") or lower.contains("bow") or lower.contains("sash"))
		)
		sb.is_pelvis_accessory = (not sb.is_head_group) and (not sb.is_skirt_garment)
		sb.is_front_bang = sb.is_head_group and (lower.contains("_f_") or lower.contains("front") or lower.contains("bang"))

		# Detect whether bone grows upward (ahoge / animal ears) vs hangs downward (twin-tails / skirts)
		var self_w: Vector3 = skel.global_transform * skel.get_bone_global_rest(i).origin
		var dir_y: float = -1.0
		if first_child.has(i):
			var c_idx: int = int(first_child[i])
			var child_w: Vector3 = skel.global_transform * skel.get_bone_global_rest(c_idx).origin
			dir_y = (child_w - self_w).dot(chibi_basis.y)
		else:
			var p_idx: int = skel.get_bone_parent(i)
			if p_idx >= 0:
				var par_w: Vector3 = skel.global_transform * skel.get_bone_global_rest(p_idx).origin
				dir_y = (self_w - par_w).dot(chibi_basis.y)
		sb.is_upward = (dir_y > 0.01) or lower.contains("ahoge") or lower.contains("hair_t") or (lower.contains("ear") and not lower.contains("earring") and sb.is_head_group)

		# Radial direction in squared rest character XZ plane from anchor center (used for skirt classification & bounce flare)
		var anchor_w: Vector3 = head_rest_w if sb.is_head_group else pelvis_rest_w
		var rel_local: Vector3 = rest_ref_basis.inverse() * (self_w - anchor_w)
		var rad2: Vector2 = Vector2(rel_local.x, rel_local.z)
		sb.radial_xz = rad2.normalized() if rad2.length() > 0.015 else Vector2(0.0, -1.0)

		# Full-direction skirt classification (Front / Side / Back) with radial XZ fallback
		if sb.is_skirt_garment:
			sb.is_skirt_front = (
				lower.contains("dress_f")
				or lower.contains("skirtf")
				or lower.contains("skirt_f")
				or lower.contains("front")
			)
			sb.is_skirt_back = (not sb.is_skirt_front) and (
				lower.contains("dress_b")
				or lower.contains("skirtb")
				or lower.contains("skirt_b")
				or lower.contains("back")
			)
			if not sb.is_skirt_front and not sb.is_skirt_back:
				if (
					lower.contains("dress_s")
					or lower.contains("skirt_s")
					or lower.contains("skirts")
					or lower.contains("skirtl")
					or lower.contains("skirtr")
					or lower.contains("skirt_l")
					or lower.contains("skirt_r")
					or lower.contains("side")
					or absf(sb.radial_xz.x) >= absf(sb.radial_xz.y)
				):
					sb.is_skirt_side = true
				elif sb.radial_xz.y >= 0.0:
					sb.is_skirt_front = true
				else:
					sb.is_skirt_back = true

		discovered_map[i] = true
		_spring_bones.append(sb)

	# Pass 2: compute exact chain_depth, chain root ancestor & back-skirt rest outward flare angle
	var chain_root_of: Dictionary = {}
	var chain_max_depth: Dictionary = {}
	var chain_rest_out_deg: Dictionary = {}
	for sb: SpringBone in _spring_bones:
		var depth: int = 0
		var root_idx: int = sb.bone_idx
		var walk_par: int = skel.get_bone_parent(sb.bone_idx)
		var safety: int = 0
		while walk_par >= 0 and discovered_map.has(walk_par) and safety < 32:
			depth += 1
			root_idx = walk_par
			walk_par = skel.get_bone_parent(walk_par)
			safety += 1
		sb.chain_depth = depth
		sb.phase_offset = float(sb.bone_idx) * 0.73 + float(depth) * 0.45
		chain_root_of[sb.bone_idx] = root_idx
		var prev_max: int = int(chain_max_depth.get(root_idx, 0))
		if depth > prev_max:
			chain_max_depth[root_idx] = depth

		if sb.is_skirt_garment and sb.is_skirt_back and depth == 0 and first_child.has(sb.bone_idx):
			var c_idx_b: int = int(first_child[sb.bone_idx])
			var self_wb: Vector3 = skel.global_transform * skel.get_bone_global_rest(sb.bone_idx).origin
			var child_wb: Vector3 = skel.global_transform * skel.get_bone_global_rest(c_idx_b).origin
			var v_local: Vector3 = rest_ref_basis.inverse() * (child_wb - self_wb)
			sb.rest_out_deg = clampf(rad_to_deg(atan2(-v_local.z, maxf(-v_local.y, 0.01))), 0.0, 40.0)
			chain_rest_out_deg[sb.bone_idx] = sb.rest_out_deg

		# Tune spring stiffness, damping, gain & angle clamps by group and true chain depth
		var b_lower: String = skel.get_bone_name(sb.bone_idx).to_lower()
		if sb.is_skirt_garment:
			sb.stiffness = maxf(95.0, 158.0 - float(depth) * 15.0)
			sb.damping = maxf(13.5, 18.5 - float(depth) * 1.1)
			sb.max_angle_rad = deg_to_rad(7.5 if depth == 0 else 6.0)
			sb.vel_gain = 0.095 if depth == 0 else 0.085
		elif b_lower.contains("frill"):
			sb.stiffness = 152.0
			sb.damping = 17.5
			sb.max_angle_rad = deg_to_rad(5.5)
			sb.vel_gain = 0.065
		elif sb.is_upward:
			sb.stiffness = maxf(95.0, 148.0 - float(depth) * 20.0)
			sb.damping = maxf(8.5, 10.8 - float(depth) * 0.8)
			sb.max_angle_rad = deg_to_rad(16.0 if depth == 0 else 13.0)
			sb.vel_gain = 0.165
		elif sb.is_front_bang:
			sb.stiffness = 155.0
			sb.damping = 16.0
			sb.max_angle_rad = deg_to_rad(6.5)
			sb.vel_gain = 0.075
		else:
			sb.stiffness = maxf(68.0, 126.0 - float(depth) * 18.0)
			sb.damping = maxf(9.2, 14.2 - float(depth) * 1.4)
			sb.max_angle_rad = deg_to_rad(13.0 if depth == 0 else (10.5 if depth == 1 else 8.5))
			sb.vel_gain = 0.135 if depth == 0 else 0.120

	# Backfill max_chain_depth & rest_out_deg per chain so seated cloth solver distinguishes long/fluffy dresses vs short skirts
	for sb: SpringBone in _spring_bones:
		var r_idx: int = int(chain_root_of.get(sb.bone_idx, sb.bone_idx))
		sb.max_chain_depth = int(chain_max_depth.get(r_idx, sb.chain_depth))
		if chain_rest_out_deg.has(r_idx):
			sb.rest_out_deg = float(chain_rest_out_deg[r_idx])

	# Sort parent-before-child by chain_depth so global poses propagate cleanly down every skirt/hair chain
	_spring_bones.sort_custom(func(a: SpringBone, b: SpringBone) -> bool:
		if a.chain_depth != b.chain_depth:
			return a.chain_depth < b.chain_depth
		return a.bone_idx < b.bone_idx
	)

	discovered_spring_bone_count = _spring_bones.size()


func _is_excluded_spring_name(lower: String) -> bool:
	var forbidden: PackedStringArray = [
		"weapon", "gun", "shield", "magazine", "buttstock", "fx", "camera", "point",
		"eye", "brow", "blow", "mouth", "jaw", "tongue",
		"hand", "finger", "thumb", "foot", "toe", "thigh", "calf", "shin",
		"arm", "elbow", "clavicle", "shoulder", "twist", "pelvis", "hips", "spine",
		"chest", "neck", "head", "root",
		"gear", "wear", "heart", "tear", "detail", "swing"
	]
	for tok: String in forbidden:
		if lower.contains(tok):
			return true
	return false


func _matches_head_spring_keyword(lower: String) -> bool:
	var keywords: PackedStringArray = ["hair", "tail", "ahoge", "ear", "wing", "ribbon", "bow", "sash", "scarf"]
	for kw: String in keywords:
		if lower.contains(kw):
			return true
	return false


func _matches_skirt_spring_keyword(lower: String) -> bool:
	var keywords: PackedStringArray = ["skirt", "coat", "dress", "apron"]
	for kw: String in keywords:
		if lower.contains(kw):
			return true
	return false


func _is_descendant_of(skel: Skeleton3D, bone_idx: int, ancestor_idx: int) -> bool:
	if ancestor_idx < 0 or bone_idx < 0:
		return false
	var cur: int = skel.get_bone_parent(bone_idx)
	var safety: int = 0
	while cur >= 0 and safety < 64:
		if cur == ancestor_idx:
			return true
		cur = skel.get_bone_parent(cur)
		safety += 1
	return false


func _find_bone_aliases(
	skel: Skeleton3D,
	exact_aliases: PackedStringArray,
	fuzzy_include: PackedStringArray,
	fuzzy_exclude: PackedStringArray
) -> int:
	# Pass 1: exact name lookup (fastest)
	for alias: String in exact_aliases:
		var idx: int = skel.find_bone(alias)
		if idx >= 0:
			return idx

	# Pass 2: case-insensitive exact match
	var count: int = skel.get_bone_count()
	for alias: String in exact_aliases:
		var alias_low: String = alias.to_lower()
		for i: int in range(count):
			if skel.get_bone_name(i).to_lower() == alias_low:
				return i

	# Pass 3: conservative fuzzy token match
	if fuzzy_include.is_empty():
		return -1
	for i: int in range(count):
		var lower: String = skel.get_bone_name(i).to_lower()
		var excluded: bool = false
		for ex: String in fuzzy_exclude:
			if lower.contains(ex):
				excluded = true
				break
		if excluded:
			continue
		var matched_all: bool = true
		for inc: String in fuzzy_include:
			if inc.length() == 1:
				var sep_ok: bool = (
					lower.contains(" " + inc + " ")
					or lower.contains("_" + inc + "_")
					or lower.ends_with("_" + inc)
					or lower.ends_with(" " + inc)
					or lower.begins_with(inc + "_")
					or lower.begins_with(inc + " ")
				)
				if not sep_ok:
					matched_all = false
					break
			elif not lower.contains(inc):
				matched_all = false
				break
		if matched_all:
			return i
	return -1


# =============================================================================
# Step 1: Pose Mode Solver (16 Modes + Forearm Elbows + Held-Dangle Pendulum)
# =============================================================================
func _update_pose_blends(dt: float, chibi_basis: Basis) -> void:
	var rate: float = clampf(dt * 9.0, 0.0, 1.0)
	var t: float = anim_time

	var want_sit: float = 0.0
	var want_lie: float = 0.0
	var want_leg_rest: float = 0.0
	var want_l_arm_rest: float = 0.0
	var want_r_arm_rest: float = 0.0
	var want_calf_l: float = 0.0
	var want_calf_r: float = 0.0
	var want_lie_thigh_l: float = 0.0
	var want_lie_thigh_r: float = 0.0
	var want_lie_thigh_roll_l: float = 0.0
	var want_lie_thigh_roll_r: float = 0.0
	var want_lie_calf_l: float = 0.0
	var want_lie_calf_r: float = 0.0
	var want_spine_fwd: float = 0.0
	var want_spine_roll: float = 0.0
	var want_head_pitch: float = 0.0
	var want_head_roll: float = 0.0
	var want_head_yaw: float = 0.0

	var want_l_uarm_pitch: float = 0.0
	var want_r_uarm_pitch: float = 0.0
	var want_l_uarm_in: float = 0.0
	var want_r_uarm_in: float = 0.0
	var want_l_uarm_out: float = 0.0
	var want_r_uarm_out: float = 0.0

	var want_l_farm_bend: float = 0.0
	var want_r_farm_bend: float = 0.0
	var want_l_farm_in: float = 0.0
	var want_r_farm_in: float = 0.0
	var want_l_farm_roll: float = 0.0
	var want_r_farm_roll: float = 0.0

	var want_dangle: float = 0.0
	_drowse_droop = 0.0

	# Universal stature compensation so petite proportions clear fixed desk top & pillow hollow cleanly
	var petite_desk_lift_deg: float = clampf((0.595 - _rest_shoulder_h) * 320.0, 0.0, 16.0)
	var petite_bed_spine_deg: float = clampf((0.670 - _rest_head_h) * 160.0, 0.0, 7.0)

	match pose_mode:
		"water_bed":
			# Both shoulders share the load as the can tilts. The handle follows
			# the right palm and the wrist rolls around the spout axis.
			var pour:=smoothstep(-.55,.76,sin(t*2.36))
			want_r_arm_rest=.96
			want_l_arm_rest=.88
			want_spine_fwd=6.+8.*pour
			want_spine_roll=2.+2.4*pour
			want_head_pitch=7.+3.*pour
			want_head_yaw=7.+4.*cos(t*1.18)
			want_r_uarm_pitch=-35.-21.*pour
			want_r_uarm_in=5.+5.*sin(t*1.18)
			want_r_farm_bend=-36.+9.*pour
			want_r_farm_roll=-6.+18.*pour
			want_l_uarm_pitch=-26.-18.*pour
			want_l_uarm_in=-23.
			want_l_farm_in=-22.
			want_l_farm_bend=-46.
		"sow_bed","pick_bed":
			var lean:=.5+.5*cos(t*2.24)
			var reach:=.5+.5*cos(t*2.24-.362)
			want_l_arm_rest=.92
			want_r_arm_rest=.96
			want_spine_fwd=11.+lean*15.
			want_spine_roll=-2.+5.*sin(t*1.12)
			want_head_pitch=8.+lean*11.
			want_head_yaw=5.*sin(t*2.24)
			want_l_uarm_pitch=-28.+7.*lean
			want_l_uarm_in=-18.
			want_l_farm_bend=-58.+9.*lean
			want_l_farm_in=-12.
			want_r_uarm_pitch=-28.-31.*reach
			want_r_uarm_in=23.-21.*reach
			want_r_farm_in=19.-16.*reach
			want_r_farm_bend=-61.+48.*reach
			want_r_farm_roll=sin(t*2.24)*12.
		"carry_load":
			want_l_arm_rest=.98
			want_r_arm_rest=.98
			want_spine_fwd=2.+2.*sin(t*2.)
			want_head_pitch=5.
			want_l_uarm_pitch=-27.
			want_r_uarm_pitch=-27.
			want_l_uarm_in=-6.
			want_r_uarm_in=6.
			want_l_farm_bend=-54.
			want_r_farm_bend=-54.
			want_l_farm_in=-4.
			want_r_farm_in=4.
		"sit_sofa":
			want_sit = 1.0
			want_leg_rest = 0.90
			want_l_arm_rest = 0.88
			want_r_arm_rest = 0.88
			want_calf_l = sin(t * 2.5) * 6.5
			want_calf_r = sin(t * 2.5 + PI) * 6.5
			want_spine_fwd = -8.0
			want_l_uarm_pitch = -18.0
			want_r_uarm_pitch = -18.0
			want_l_farm_bend = -22.0
			want_r_farm_bend = -22.0
			want_l_farm_in = -10.0
			want_r_farm_in = 10.0

		"play_phone":
			want_sit = 1.0
			want_leg_rest = 0.90
			want_l_arm_rest = 0.90
			want_r_arm_rest = 0.90
			var phone_bob: float = sin(t * 2.4)
			want_l_uarm_pitch = -42.0 + phone_bob * 1.8
			want_r_uarm_pitch = -42.0 + phone_bob * 1.8
			want_l_uarm_in = -16.0
			want_r_uarm_in = 16.0
			want_l_farm_bend = -34.0 + phone_bob * 1.4
			want_r_farm_bend = -34.0 + phone_bob * 1.4
			want_l_farm_in = -14.0
			want_r_farm_in = 14.0
			want_spine_fwd = 5.0
			want_head_pitch = 15.0

		"sit_desk":
			want_sit = 1.0
			want_leg_rest = 0.90
			want_l_arm_rest = 0.94
			want_r_arm_rest = 0.94
			want_l_uarm_pitch = -85.0 - petite_desk_lift_deg + sin(t * 7.0) * 2.0
			want_r_uarm_pitch = -86.0 - petite_desk_lift_deg + cos(t * 7.0) * 2.0
			want_l_uarm_in = -10.0
			want_r_uarm_in = 10.0
			want_l_farm_bend = -6.0 + sin(t * 7.0 + 0.6) * 2.0
			want_r_farm_bend = -6.0 + cos(t * 7.0 + 0.6) * 2.0
			want_l_farm_in = -14.0
			want_r_farm_in = 14.0
			want_spine_fwd = 8.0 - petite_desk_lift_deg * 0.20
			want_head_pitch = 10.0

		"fridge_open":
			want_r_arm_rest = 0.88
			want_r_uarm_pitch = -58.0
			want_r_uarm_in = 6.0
			want_r_farm_bend = -24.0
			want_r_farm_in = 4.0
			want_spine_fwd = 6.0

		"fridge_reach":
			want_l_arm_rest = 0.88
			want_r_arm_rest = 0.88
			want_l_uarm_pitch = -78.0
			want_r_uarm_pitch = -78.0
			want_l_uarm_in = -12.0
			want_r_uarm_in = 12.0
			want_l_farm_bend = -20.0
			want_r_farm_bend = -20.0
			want_l_farm_in = -6.0
			want_r_farm_in = 6.0
			want_spine_fwd = 14.0
			want_head_pitch = -6.0

		"fridge_close":
			want_l_arm_rest = 0.88
			want_r_arm_rest = 0.88
			want_l_uarm_pitch = -34.0
			want_l_uarm_in = -16.0
			want_l_farm_bend = -36.0
			want_l_farm_in = -14.0
			want_r_uarm_pitch = -54.0
			want_r_farm_bend = -22.0
			want_spine_fwd = 5.0

		"eat_pudding":
			want_l_arm_rest = 0.90
			want_r_arm_rest = 0.90
			want_l_uarm_pitch = -34.0
			want_l_uarm_in = -16.0
			want_l_farm_bend = -36.0
			want_l_farm_in = -14.0
			var scoop: float = (sin(t * 3.8) + 1.0) * 0.5
			want_r_uarm_pitch = lerpf(-34.0, -56.0, scoop)
			want_r_uarm_in = lerpf(16.0, 22.0, scoop)
			want_r_farm_bend = lerpf(-28.0, -54.0, scoop)
			want_r_farm_in = lerpf(12.0, 20.0, scoop)
			want_head_pitch = lerpf(10.0, -4.0, scoop)

		"bed_peel_quilt":
			want_r_arm_rest = 0.90
			want_r_uarm_pitch = -52.0
			want_r_uarm_in = 10.0
			want_r_farm_bend = -22.0
			want_spine_fwd = 10.0
			want_head_pitch = 14.0

		"bed_pull_quilt":
			want_lie = 1.0
			want_leg_rest = 0.94
			want_l_arm_rest = 0.94
			want_r_arm_rest = 0.94
			want_lie_thigh_l = -13.0
			want_lie_thigh_r = -7.0
			want_lie_thigh_roll_l = 3.5
			want_lie_thigh_roll_r = -3.5
			want_lie_calf_l = 20.0
			want_lie_calf_r = 12.0
			want_spine_fwd = 5.0 + petite_bed_spine_deg
			want_head_pitch = 9.0
			want_l_uarm_pitch = -36.0
			want_r_uarm_pitch = -36.0
			want_l_uarm_in = -18.0
			want_r_uarm_in = 18.0
			want_l_farm_bend = -42.0
			want_r_farm_bend = -42.0
			want_l_farm_in = -14.0
			want_r_farm_in = 14.0

		"sleep_bed":
			want_lie = 1.0
			want_leg_rest = 0.94
			want_l_arm_rest = 0.94
			want_r_arm_rest = 0.94
			want_lie_thigh_l = -13.0
			want_lie_thigh_r = -7.0
			want_lie_thigh_roll_l = 3.5
			want_lie_thigh_roll_r = -3.5
			want_lie_calf_l = 20.0
			want_lie_calf_r = 12.0
			want_spine_fwd = 5.0 + petite_bed_spine_deg
			want_head_pitch = 9.0
			want_head_roll = 5.5 + sin(t * 0.55) * 1.5
			want_l_uarm_pitch = 8.0
			want_r_uarm_pitch = 8.0
			want_l_uarm_out = 5.0
			want_r_uarm_out = -5.0
			want_l_farm_bend = -3.0
			want_r_farm_bend = -3.0
			want_l_farm_in = -5.0
			want_r_farm_in = 5.0

		"sofa_drink_tea":
			want_sit = 1.0
			want_leg_rest = 0.90
			want_l_arm_rest = 0.88
			want_r_arm_rest = 0.90
			want_calf_l = sin(t * 2.1) * 5.0
			want_calf_r = sin(t * 2.1 + PI) * 5.0
			var sip_raw: float = (sin(t * 1.45 - PI * 0.5) + 1.0) * 0.5
			var sip: float = pow(sip_raw, 1.55)
			want_l_uarm_pitch = lerpf(-28.0, -42.0, sip * 0.65)
			want_l_uarm_in = -16.0
			want_l_farm_bend = lerpf(-34.0, -48.0, sip * 0.65)
			want_l_farm_in = -14.0
			want_r_uarm_pitch = lerpf(-32.0, -54.0, sip)
			want_r_uarm_in = lerpf(18.0, 24.0, sip)
			want_r_farm_bend = lerpf(-38.0, -64.0, sip)
			want_r_farm_in = lerpf(14.0, 22.0, sip)
			want_spine_fwd = lerpf(-4.0, 3.0, sip)
			want_head_pitch = lerpf(6.0, -3.0, sip)
			want_head_roll = sin(t * 0.9) * 2.5

		"desk_write":
			want_sit = 1.0
			want_leg_rest = 0.90
			want_l_arm_rest = 0.94
			want_r_arm_rest = 0.94
			want_spine_fwd = 10.0 - petite_desk_lift_deg * 0.25
			want_head_pitch = 15.0
			want_head_roll = -4.0 + sin(t * 1.6) * 1.5
			# Left forearm rests steadily above desktop/notebook
			want_l_uarm_pitch = -84.0 - petite_desk_lift_deg
			want_l_uarm_in = -16.0
			want_l_farm_bend = -4.0
			want_l_farm_in = -24.0
			# Right arm + elbow execute fine high-frequency writing strokes above desk mat
			var stroke_fast: float = sin(t * 14.0)
			var stroke_cos: float = cos(t * 14.0)
			var line_sweep: float = sin(t * 2.2)
			want_r_uarm_pitch = -85.0 - petite_desk_lift_deg + stroke_fast * 1.4
			want_r_uarm_in = 14.0 + line_sweep * 3.5
			want_r_farm_bend = -6.0 + stroke_cos * 2.5
			want_r_farm_in = 22.0 + stroke_fast * 2.8 + line_sweep * 3.0

		"desk_drowse":
			want_sit = 1.0
			want_leg_rest = 0.90
			want_l_arm_rest = 0.94
			want_r_arm_rest = 0.94
			# Asymmetric bobbing nod-off: gradual sleepy steps down, brisk wake-up lift
			var cycle: float = fposmod(t * 0.32, 1.0)
			var droop: float = 0.0
			if cycle < 0.78:
				var u: float = cycle / 0.78
				droop = clampf(u * u + sin(u * PI * 3.0) * 0.06, 0.0, 1.0)
			elif cycle < 0.90:
				var r: float = (cycle - 0.78) / 0.12
				var smooth_r: float = r * r * (3.0 - 2.0 * r)
				droop = lerpf(1.0, 0.05, smooth_r)
			else:
				var s: float = (cycle - 0.90) / 0.10
				droop = lerpf(0.05, 0.0, s)
			_drowse_droop = droop
			want_spine_fwd = lerpf(8.0, 22.0, droop)
			want_head_pitch = lerpf(6.0, 30.0, droop)
			want_head_roll = sin(t * 0.75) * 5.0 * droop
			want_l_uarm_pitch = -86.0
			want_l_uarm_in = -16.0
			want_l_farm_bend = -20.0
			want_l_farm_in = -24.0
			want_r_uarm_pitch = -86.0
			want_r_uarm_in = 16.0
			want_r_farm_bend = -20.0
			want_r_farm_in = 24.0

		"sit_bed_edge":
			want_sit = 1.0
			want_leg_rest = 0.90
			want_l_arm_rest = 0.88
			want_r_arm_rest = 0.88
			want_calf_l = sin(t * 1.6) * 2.4
			want_calf_r = sin(t * 1.6 + PI) * 2.4
			want_spine_fwd = 2.0 + sin(t * 1.4) * 1.2
			want_head_pitch = 2.0 + sin(t * 1.1) * 1.5
			want_l_uarm_pitch = -24.0
			want_r_uarm_pitch = -24.0
			want_l_uarm_out = 6.0
			want_r_uarm_out = -6.0
			want_l_farm_bend = -18.0
			want_r_farm_bend = -18.0
			want_l_farm_in = -6.0
			want_r_farm_in = 6.0

		"stretch_wake":
			want_sit = 1.0
			want_leg_rest = 0.90
			want_l_arm_rest = 0.90
			want_r_arm_rest = 0.90
			var swell: float = 0.74 + 0.26 * sin(t * 2.2)
			# After -138 deg X pitch arms point upward (+Y), so -Z spreads Left arm outward (+X) and +Z spreads Right arm outward (-X)
			want_l_uarm_pitch = -138.0 * swell
			want_r_uarm_pitch = -138.0 * swell
			want_l_uarm_out = -36.0 * swell
			want_r_uarm_out = 36.0 * swell
			want_l_farm_bend = -12.0 * swell
			want_r_farm_bend = -12.0 * swell
			want_spine_fwd = -11.0 * swell
			want_head_pitch = -14.0 * swell
			want_calf_l = -10.0 * swell
			want_calf_r = -10.0 * swell

		"window_gaze":
			want_l_arm_rest = 0.85
			want_r_arm_rest = 0.85
			want_spine_fwd = -2.0
			want_head_pitch = -10.0 + sin(t * 0.9) * 1.5
			want_head_roll = sin(t * 0.65) * 2.0
			# Hands gently clasped behind back, clearing hips/skirt
			want_l_uarm_pitch = 22.0
			want_r_uarm_pitch = 22.0
			want_l_uarm_out = 10.0
			want_r_uarm_out = -10.0
			want_l_farm_bend = 12.0
			want_r_farm_bend = 12.0
			want_l_farm_roll = -18.0
			want_r_farm_roll = 18.0

		"held_dangle":
			want_dangle = 1.0
			var kick: float = sin(t * 4.8)
			want_l_uarm_out = 22.0 + kick * 5.0
			want_r_uarm_out = -22.0 - kick * 5.0
			want_l_uarm_pitch = -14.0
			want_r_uarm_pitch = -14.0
			want_l_farm_bend = -28.0
			want_r_farm_bend = -28.0
			want_calf_l = 14.0 + kick * 6.0
			want_calf_r = 14.0 - kick * 6.0
			want_head_pitch = 4.0

		"play_piano":
			want_sit = 1.0
			want_leg_rest = 0.90
			want_l_arm_rest = 0.94
			want_r_arm_rest = 0.94
			var melody_l: float = sin(t * 5.2)
			var melody_r: float = sin(t * 5.2 + 1.85)
			var phrase_sway: float = sin(t * 1.65)
			want_spine_fwd = 7.0 + phrase_sway * 2.5
			want_spine_roll = phrase_sway * 5.5
			want_head_pitch = 10.0 + sin(t * 2.6) * 2.5
			want_head_roll = phrase_sway * 4.5
			want_head_yaw = phrase_sway * 5.0
			want_calf_l = 4.0
			want_calf_r = 4.0 + (sin(t * 2.2) + 1.0) * 3.5
			want_l_uarm_pitch = -58.0 - petite_desk_lift_deg * 0.6 + melody_l * 4.5
			want_r_uarm_pitch = -58.0 - petite_desk_lift_deg * 0.6 + melody_r * 4.5
			want_l_uarm_in = -8.0 + phrase_sway * 3.5
			want_r_uarm_in = 8.0 + phrase_sway * 3.5
			want_l_farm_bend = -32.0 + melody_l * 9.5
			want_r_farm_bend = -32.0 + melody_r * 9.5
			want_l_farm_in = -8.0 + sin(t * 2.6) * 4.0
			want_r_farm_in = 8.0 + cos(t * 2.6) * 4.0

		"play_guitar":
			want_l_arm_rest = 0.92
			want_r_arm_rest = 0.92
			var strum: float = sin(t * 8.4)
			var groove: float = sin(t * 4.2)
			want_spine_fwd = 4.0 + groove * 2.5
			want_spine_roll = sin(t * 2.1) * 4.5
			want_head_pitch = 5.0 + groove * 5.5
			want_head_roll = sin(t * 2.1) * 4.0
			want_head_yaw = 8.0 + sin(t * 1.4) * 4.0
			want_l_uarm_pitch = -44.0 + sin(t * 2.4) * 3.0
			want_l_uarm_out = 18.0
			want_l_uarm_in = -10.0 + sin(t * 2.1) * 4.5
			want_l_farm_bend = -42.0 + sin(t * 3.2) * 4.0
			want_l_farm_in = -12.0
			want_r_uarm_pitch = -28.0 + strum * 4.0
			want_r_uarm_in = 22.0
			want_r_farm_bend = -52.0 + strum * 12.0
			want_r_farm_in = 26.0 + strum * 4.0

		"paint_art":
			want_l_arm_rest = 0.92
			want_r_arm_rest = 0.94
			var dab: float = sin(t * 5.6)
			var sweep: float = sin(t * 1.9)
			var arc: float = cos(t * 2.8)
			want_spine_fwd = 4.0 + sweep * 1.8
			want_spine_roll = -3.0 + sweep * 2.5
			want_head_pitch = -4.0 + arc * 3.0
			want_head_roll = -5.0 + sweep * 3.5
			want_head_yaw = sweep * 4.5
			want_l_uarm_pitch = -30.0
			want_l_uarm_out = 10.0
			want_l_uarm_in = -14.0
			want_l_farm_bend = -56.0
			want_l_farm_in = -16.0
			want_r_uarm_pitch = -86.0 + arc * 7.5
			want_r_uarm_in = 10.0 + sweep * 8.0
			want_r_farm_bend = -28.0 + dab * 8.5
			want_r_farm_in = 14.0 + sweep * 6.5

		"tune_bike":
			want_l_arm_rest = 0.92
			want_r_arm_rest = 0.92
			var turn_w: float = sin(t * 4.8)
			var check_l: float = cos(t * 3.2)
			want_spine_fwd = 18.0 + sin(t * 2.4) * 2.5
			want_spine_roll = sin(t * 1.6) * 3.0
			want_head_pitch = 16.0 + sin(t * 2.0) * 3.0
			want_head_yaw = sin(t * 1.5) * 7.5
			want_l_uarm_pitch = -62.0 + check_l * 5.0
			want_l_uarm_in = -12.0
			want_l_farm_bend = -26.0 + check_l * 7.0
			want_l_farm_in = -10.0
			want_r_uarm_pitch = -66.0 + turn_w * 5.5
			want_r_uarm_in = 14.0 + turn_w * 4.0
			want_r_farm_bend = -34.0 + turn_w * 11.0
			want_r_farm_in = 14.0
			want_r_farm_roll = turn_w * 18.0

		"groom_vanity":
			want_sit = 1.0
			want_leg_rest = 0.90
			want_l_arm_rest = 0.90
			want_r_arm_rest = 0.94
			var brush: float = sin(t * 2.8)
			var admire: float = sin(t * 1.35)
			want_calf_l = 6.0
			want_calf_r = -4.0 + sin(t * 1.8) * 3.0
			want_spine_fwd = 2.0
			want_spine_roll = admire * 3.5
			want_head_pitch = -2.0 + sin(t * 1.9) * 2.5
			want_head_yaw = admire * 13.0
			want_head_roll = admire * 7.5
			want_l_uarm_pitch = -26.0
			want_l_uarm_in = -16.0
			want_l_farm_bend = -32.0
			want_l_farm_in = -14.0
			want_r_uarm_pitch = -96.0 + brush * 5.0
			want_r_uarm_out = -22.0
			want_r_uarm_in = 14.0
			want_r_farm_bend = -72.0 + brush * 9.0
			want_r_farm_in = 24.0

		"browse_shelf":
			want_l_arm_rest = 0.90
			want_r_arm_rest = 0.90
			var scan: float = sin(t * 1.45)
			var pick_wave: float = clampf(sin(t * 1.9) * 1.25, 0.0, 1.0)
			want_spine_fwd = 3.0 + pick_wave * 3.0
			want_head_pitch = -9.0 + sin(t * 1.9) * 4.0
			want_head_yaw = scan * 15.0
			want_head_roll = scan * 3.5
			want_l_uarm_pitch = -14.0
			want_l_uarm_out = 12.0
			want_l_farm_bend = -28.0 + sin(t * 2.2) * 3.0
			want_r_uarm_pitch = lerpf(-22.0, -68.0, pick_wave)
			want_r_uarm_in = lerpf(8.0, 14.0, pick_wave)
			want_r_farm_bend = lerpf(-34.0, -24.0, pick_wave)
			want_r_farm_in = lerpf(12.0, 8.0, pick_wave)

		"shop_checkout":
			want_l_arm_rest = 0.90
			want_r_arm_rest = 0.90
			var nod: float = maxf(0.0, sin(t * 2.4))
			var hand_pass: float = (sin(t * 2.0) + 1.0) * 0.5
			want_spine_fwd = 6.0 + nod * 5.0
			want_head_pitch = 4.0 + nod * 10.0
			want_head_roll = sin(t * 1.3) * 3.0
			want_l_uarm_pitch = lerpf(-36.0, -52.0, hand_pass)
			want_r_uarm_pitch = lerpf(-40.0, -58.0, hand_pass)
			want_l_uarm_in = -14.0
			want_r_uarm_in = 14.0
			want_l_farm_bend = lerpf(-36.0, -24.0, hand_pass)
			want_r_farm_bend = lerpf(-34.0, -22.0, hand_pass)
			want_l_farm_in = -12.0
			want_r_farm_in = 12.0

		"stretch_exercise":
			want_l_arm_rest = 0.94
			want_r_arm_rest = 0.94
			var lift: float = 0.5 + 0.5 * sin(t * 1.85)
			var side_sway: float = sin(t * 1.25)
			want_spine_fwd = lerpf(2.0, -8.0, lift)
			want_spine_roll = side_sway * 14.0
			want_head_pitch = lerpf(3.0, -10.0, lift)
			want_head_roll = side_sway * 8.0
			want_l_uarm_pitch = lerpf(-48.0, -148.0, lift)
			want_r_uarm_pitch = lerpf(-48.0, -148.0, lift)
			want_l_uarm_out = lerpf(28.0, -28.0, lift) + side_sway * 6.0
			want_r_uarm_out = lerpf(-28.0, 28.0, lift) + side_sway * 6.0
			want_l_farm_bend = lerpf(-32.0, -10.0, lift)
			want_r_farm_bend = lerpf(-32.0, -10.0, lift)
			want_calf_l = maxf(0.0, side_sway) * 8.0
			want_calf_r = maxf(0.0, -side_sway) * 8.0

		"walk":
			# Additive walk augmentation layers on top of Cafe_Walk (never zeroing legs to T-pose).
			# When holding an umbrella, lock right arm into a steady grip while left arm swings freely.
			if walk_holding_umbrella:
				want_r_arm_rest = 0.86
				want_r_uarm_pitch = -46.0
				want_r_uarm_out = -6.0
				want_r_uarm_in = 8.0
				want_r_farm_bend = -56.0
				want_r_farm_in = 6.0

		_:
			# "stand" or any unknown pose defaults cleanly to base animation
			pass

	# Update smoothed additive walk gait blend (fast clean decay when exiting "walk")
	var is_walk_mode: bool = (pose_mode == "walk")
	var want_walk: float = clampf(walk_speed_norm, 0.0, 1.15) if is_walk_mode else 0.0
	var walk_rate: float = clampf(dt * (11.0 if is_walk_mode else 16.0), 0.0, 1.0)
	_walk_blend = lerpf(_walk_blend, want_walk, walk_rate)
	if not is_walk_mode and _walk_blend < 0.002:
		_walk_blend = 0.0

	var want_bank: float = clampf(walk_turn_bank, -1.0, 1.0) if is_walk_mode else 0.0
	var bank_rate: float = clampf(dt * (10.0 if is_walk_mode else 16.0), 0.0, 1.0)
	_walk_bank_smooth = lerpf(_walk_bank_smooth, want_bank, bank_rate)
	if not is_walk_mode and absf(_walk_bank_smooth) < 0.001:
		_walk_bank_smooth = 0.0

	var want_walk_umb: float = 1.0 if (is_walk_mode and walk_holding_umbrella) else 0.0
	var umb_rate: float = clampf(dt * 12.0, 0.0, 1.0)
	_walk_umbrella_blend = lerpf(_walk_umbrella_blend, want_walk_umb, umb_rate)
	if want_walk_umb <= 0.0 and _walk_umbrella_blend < 0.002:
		_walk_umbrella_blend = 0.0

	# Update held-dangle pendulum physics (2nd-order damped oscillator clamped to +/-14 deg)
	_dangle_blend = lerpf(_dangle_blend, want_dangle, rate)
	if _dangle_blend > 0.005:
		var local_vel: Vector3 = chibi_basis.inverse() * drag_velocity
		var target_p: float = clampf(local_vel.z * 5.2, -DANGLE_MAX_DEG, DANGLE_MAX_DEG) * want_dangle
		var target_r: float = clampf(-local_vel.x * 5.2, -DANGLE_MAX_DEG, DANGLE_MAX_DEG) * want_dangle
		var pend_k: float = 54.0
		var pend_c: float = 9.2
		_dangle_pitch_vel += ((target_p - _dangle_pitch_deg) * pend_k - _dangle_pitch_vel * pend_c) * dt
		_dangle_roll_vel += ((target_r - _dangle_roll_deg) * pend_k - _dangle_roll_vel * pend_c) * dt
		_dangle_pitch_deg = clampf(_dangle_pitch_deg + _dangle_pitch_vel * dt, -DANGLE_MAX_DEG, DANGLE_MAX_DEG)
		_dangle_roll_deg = clampf(_dangle_roll_deg + _dangle_roll_vel * dt, -DANGLE_MAX_DEG, DANGLE_MAX_DEG)
	else:
		_dangle_pitch_deg = lerpf(_dangle_pitch_deg, 0.0, rate)
		_dangle_roll_deg = lerpf(_dangle_roll_deg, 0.0, rate)
		_dangle_pitch_vel = 0.0
		_dangle_roll_vel = 0.0

	_sit_blend = lerpf(_sit_blend, want_sit, rate)
	_lie_blend = lerpf(_lie_blend, want_lie, rate)
	_leg_rest_blend = lerpf(_leg_rest_blend, want_leg_rest, rate)
	_l_arm_rest_blend = lerpf(_l_arm_rest_blend, want_l_arm_rest, rate)
	_r_arm_rest_blend = lerpf(_r_arm_rest_blend, want_r_arm_rest, rate)
	_calf_extra_l_deg = lerpf(_calf_extra_l_deg, want_calf_l, rate)
	_calf_extra_r_deg = lerpf(_calf_extra_r_deg, want_calf_r, rate)
	_lie_thigh_l_deg = lerpf(_lie_thigh_l_deg, want_lie_thigh_l, rate)
	_lie_thigh_r_deg = lerpf(_lie_thigh_r_deg, want_lie_thigh_r, rate)
	_lie_thigh_roll_l_deg = lerpf(_lie_thigh_roll_l_deg, want_lie_thigh_roll_l, rate)
	_lie_thigh_roll_r_deg = lerpf(_lie_thigh_roll_r_deg, want_lie_thigh_roll_r, rate)
	_lie_calf_l_deg = lerpf(_lie_calf_l_deg, want_lie_calf_l, rate)
	_lie_calf_r_deg = lerpf(_lie_calf_r_deg, want_lie_calf_r, rate)
	_spine_fwd_deg = lerpf(_spine_fwd_deg, want_spine_fwd, rate)
	_spine_roll_deg = lerpf(_spine_roll_deg, want_spine_roll, rate)
	_head_pitch_deg = lerpf(_head_pitch_deg, want_head_pitch, rate)
	_head_roll_deg = lerpf(_head_roll_deg, want_head_roll, rate)
	_head_yaw_deg = lerpf(_head_yaw_deg, want_head_yaw, rate)

	_l_uarm_pitch_deg = lerpf(_l_uarm_pitch_deg, want_l_uarm_pitch, rate)
	_r_uarm_pitch_deg = lerpf(_r_uarm_pitch_deg, want_r_uarm_pitch, rate)
	_l_uarm_in_deg = lerpf(_l_uarm_in_deg, want_l_uarm_in, rate)
	_r_uarm_in_deg = lerpf(_r_uarm_in_deg, want_r_uarm_in, rate)
	_l_uarm_out_deg = lerpf(_l_uarm_out_deg, want_l_uarm_out, rate)
	_r_uarm_out_deg = lerpf(_r_uarm_out_deg, want_r_uarm_out, rate)

	_l_farm_bend_deg = lerpf(_l_farm_bend_deg, want_l_farm_bend, rate)
	_r_farm_bend_deg = lerpf(_r_farm_bend_deg, want_r_farm_bend, rate)
	_l_farm_in_deg = lerpf(_l_farm_in_deg, want_l_farm_in, rate)
	_r_farm_in_deg = lerpf(_r_farm_in_deg, want_r_farm_in, rate)
	_l_farm_roll_deg = lerpf(_l_farm_roll_deg, want_l_farm_roll, rate)
	_r_farm_roll_deg = lerpf(_r_farm_roll_deg, want_r_farm_roll, rate)


# =============================================================================
# Step 1b~4: Pelvis Yaw Squaring, Leg, Skirt, Spine, and Arm+Forearm Rotations
# =============================================================================
func get_walk_blend() -> float:
	return _walk_blend


func _get_effective_walk_weight() -> float:
	return _walk_blend * (1.0 - clampf(maxf(_sit_blend, _lie_blend), 0.0, 1.0))


func _get_torso_square_weight() -> float:
	return maxf(_leg_rest_blend, minf(_l_arm_rest_blend, _r_arm_rest_blend))


func _apply_walk_pelvis_pose(skel: Skeleton3D, axis_y: Vector3, axis_z: Vector3) -> void:
	var w: float = _get_effective_walk_weight()
	if _idx_pelvis < 0 or w <= 0.005:
		return
	var s: float = sin(walk_cycle_phase)
	# Subtle pelvis twist (left hip forward -> negative yaw around +Y) & lateral hip list
	var pelvis_yaw_deg: float = -s * 5.5 * w
	var pelvis_roll_deg: float = -s * 3.2 * w
	if absf(pelvis_yaw_deg) > 0.15:
		_apply_axis_delta(skel, _idx_pelvis, axis_y, deg_to_rad(pelvis_yaw_deg))
	if absf(pelvis_roll_deg) > 0.15:
		_apply_axis_delta(skel, _idx_pelvis, axis_z, deg_to_rad(pelvis_roll_deg))


func _square_pelvis_yaw(skel: Skeleton3D, axis_x: Vector3, axis_y: Vector3, axis_z: Vector3) -> void:
	if _idx_pelvis < 0 or _idx_l_thigh < 0 or _idx_r_thigh < 0:
		return
	var square_w: float = _get_torso_square_weight()
	if square_w <= 0.005:
		return
	var hip_vec: Vector3 = (
		skel.get_bone_global_pose(_idx_l_thigh).origin
		- skel.get_bone_global_pose(_idx_r_thigh).origin
	)
	var hx: float = hip_vec.dot(axis_x)
	var hz: float = hip_vec.dot(axis_z)
	if hx * hx + hz * hz < 0.0001:
		return
	var yaw_err_rad: float = clampf(atan2(hz, hx), -deg_to_rad(75.0), deg_to_rad(75.0))
	var applied_rad: float = yaw_err_rad * clampf(square_w, 0.0, 1.0)
	if absf(applied_rad) >= 0.002:
		_apply_axis_delta(skel, _idx_pelvis, axis_y, applied_rad)


func _apply_leg_poses(skel: Skeleton3D, axis_x: Vector3, axis_z: Vector3) -> void:
	# Normalize Cafe_Idle leg asymmetry toward bind rest pose before layering seated/sleep angles
	var leg_rest_w: float = maxf(_leg_rest_blend, 0.90 * _sit_blend)
	if leg_rest_w > 0.005:
		_slerp_bone_to_rest(skel, _idx_l_thigh, leg_rest_w)
		_slerp_bone_to_rest(skel, _idx_r_thigh, leg_rest_w)
		_slerp_bone_to_rest(skel, _idx_l_calf, leg_rest_w)
		_slerp_bone_to_rest(skel, _idx_r_calf, leg_rest_w)

	var thigh_pitch_l: float = -72.0 * _sit_blend
	var thigh_pitch_r: float = -72.0 * _sit_blend
	var thigh_roll_l: float = 0.0
	var thigh_roll_r: float = 0.0

	if _dangle_blend > 0.005:
		var kick_thigh: float = sin(anim_time * 4.8) * 5.0 * _dangle_blend
		thigh_pitch_l += clampf(_dangle_pitch_deg * _dangle_blend + kick_thigh, -DANGLE_MAX_DEG, DANGLE_MAX_DEG)
		thigh_pitch_r += clampf(_dangle_pitch_deg * _dangle_blend - kick_thigh, -DANGLE_MAX_DEG, DANGLE_MAX_DEG)
		var d_roll: float = clampf(_dangle_roll_deg * _dangle_blend, -DANGLE_MAX_DEG, DANGLE_MAX_DEG)
		thigh_roll_l += d_roll
		thigh_roll_r += d_roll

	var calf_pitch_l: float = 72.0 * _sit_blend + _calf_extra_l_deg
	var calf_pitch_r: float = 72.0 * _sit_blend + _calf_extra_r_deg
	var foot_pitch_l: float = 0.0
	var foot_pitch_r: float = 0.0

	if _lie_blend > 0.01:
		thigh_pitch_l += _lie_thigh_l_deg * _lie_blend
		thigh_pitch_r += _lie_thigh_r_deg * _lie_blend
		thigh_roll_l += _lie_thigh_roll_l_deg * _lie_blend
		thigh_roll_r += _lie_thigh_roll_r_deg * _lie_blend
		calf_pitch_l += _lie_calf_l_deg * _lie_blend
		calf_pitch_r += _lie_calf_r_deg * _lie_blend

	# Additive natural walk gait layer (strictly on top of Cafe_Walk — never zeros legs to T-pose!)
	var walk_w: float = _get_effective_walk_weight()
	if walk_w > 0.005:
		var s: float = sin(walk_cycle_phase)
		# Opposite thigh swing around character-left (+X): negative swings forward (+Z), positive swings backward (-Z)
		thigh_pitch_l += -s * 17.5 * walk_w
		thigh_pitch_r += s * 17.5 * walk_w
		# Swing-phase knee flexion around +X (positive bends calf naturally backward)
		var knee_l_wave: float = maxf(0.0, sin(walk_cycle_phase + 0.65))
		var knee_r_wave: float = maxf(0.0, -sin(walk_cycle_phase + 0.65))
		calf_pitch_l += knee_l_wave * 27.0 * walk_w
		calf_pitch_r += knee_r_wave * 27.0 * walk_w
		# Subtle ankle push-off (plantarflexion +X at late stance) & toe clearance (dorsiflexion -X at swing)
		foot_pitch_l += (maxf(0.0, -sin(walk_cycle_phase - 0.35)) * 11.0 - maxf(0.0, sin(walk_cycle_phase - 0.25)) * 6.0) * walk_w
		foot_pitch_r += (maxf(0.0, sin(walk_cycle_phase - 0.35)) * 11.0 - maxf(0.0, -sin(walk_cycle_phase - 0.25)) * 6.0) * walk_w

	if absf(thigh_pitch_l) > 0.2:
		_apply_axis_delta(skel, _idx_l_thigh, axis_x, deg_to_rad(thigh_pitch_l))
	if absf(thigh_roll_l) > 0.2:
		_apply_axis_delta(skel, _idx_l_thigh, axis_z, deg_to_rad(thigh_roll_l))
	if absf(thigh_pitch_r) > 0.2:
		_apply_axis_delta(skel, _idx_r_thigh, axis_x, deg_to_rad(thigh_pitch_r))
	if absf(thigh_roll_r) > 0.2:
		_apply_axis_delta(skel, _idx_r_thigh, axis_z, deg_to_rad(thigh_roll_r))

	if absf(calf_pitch_l) > 0.2:
		_apply_axis_delta(skel, _idx_l_calf, axis_x, deg_to_rad(calf_pitch_l))
	if absf(calf_pitch_r) > 0.2:
		_apply_axis_delta(skel, _idx_r_calf, axis_x, deg_to_rad(calf_pitch_r))

	if _idx_l_foot >= 0 and absf(foot_pitch_l) > 0.2:
		_apply_axis_delta(skel, _idx_l_foot, axis_x, deg_to_rad(foot_pitch_l))
	if _idx_r_foot >= 0 and absf(foot_pitch_r) > 0.2:
		_apply_axis_delta(skel, _idx_r_foot, axis_x, deg_to_rad(foot_pitch_r))

	if pose_mode in ["sit_sofa", "sofa_drink_tea", "play_phone"]:
		_align_sofa_legs(skel, axis_x, axis_z)

	# Universal hip helper bone counter-rotation & subtle cushion compression (prevents rear dress clipping)
	for hip_idx: int in [_idx_l_hip_helper, _idx_r_hip_helper]:
		if hip_idx < 0:
			continue
		var rest_scale: Vector3 = skel.get_bone_rest(hip_idx).basis.get_scale()
		var hip_rest_w: float = maxf(0.92 * _sit_blend, 0.94 * _lie_blend)
		if hip_rest_w > 0.005:
			_slerp_bone_to_rest(skel, hip_idx, hip_rest_w)
		if _sit_blend > 0.01:
			_apply_axis_delta(skel, hip_idx, axis_x, deg_to_rad(50.0 * _sit_blend))
			skel.set_bone_pose_scale(hip_idx, rest_scale * lerpf(1.0, 0.86, _sit_blend))
		else:
			skel.set_bone_pose_scale(hip_idx, rest_scale)


func _align_sofa_legs(skel: Skeleton3D, axis_x: Vector3, axis_z: Vector3) -> void:
	var up: Vector3 = axis_z.cross(axis_x).normalized()
	var knee_forward: Vector3 = axis_z - up * 0.27
	_aim_leg_segment(skel, _idx_l_thigh, _idx_l_calf, knee_forward + axis_x * 0.10)
	_aim_leg_segment(skel, _idx_r_thigh, _idx_r_calf, knee_forward - axis_x * 0.10)
	_aim_leg_segment(skel, _idx_l_calf, _idx_l_foot, -up + axis_z * (0.12 + deg_to_rad(_calf_extra_l_deg)))
	_aim_leg_segment(skel, _idx_r_calf, _idx_r_foot, -up + axis_z * (0.12 + deg_to_rad(_calf_extra_r_deg)))


func _aim_leg_segment(skel: Skeleton3D, root_idx: int, end_idx: int, aim: Vector3) -> void:
	if root_idx < 0 or end_idx < 0 or _sit_blend < 0.01:
		return
	var initial: Vector3 = skel.get_bone_global_pose(end_idx).origin - skel.get_bone_global_pose(root_idx).origin
	if initial.length_squared() < 0.000001:
		return
	var direction: Vector3 = initial.normalized()
	var target: Vector3 = aim.normalized()
	var axis: Vector3 = direction.cross(target)
	if axis.length_squared() > 0.000001:
		var angle: float = acos(clampf(direction.dot(target), -1.0, 1.0))
		_apply_axis_delta(skel, root_idx, axis.normalized(), minf(angle, deg_to_rad(65.0)) * _sit_blend)


func _keep_garment_above_seat(skel: Skeleton3D) -> void:
	if _sit_blend < 0.05 or not is_instance_valid(seat_surface) or seat_surface.mesh == null:
		return
	if not _seat_samples_cached:
		_cache_garment_contact_samples(skel)
	var bounds: AABB = seat_surface.get_aabb()
	var seat_to_skeleton: Transform3D = skel.global_transform.affine_inverse() * seat_surface.global_transform
	var skeleton_to_seat: Transform3D = seat_to_skeleton.affine_inverse()
	var joint_transforms: Dictionary = {}
	for spring: SpringBone in _spring_bones:
		if spring.contact_samples.is_empty():
			continue
		var bone: int = spring.bone_idx
		var lift: float = 0.0
		for sample: GarmentContact in spring.contact_samples:
			var p: Vector3 = Vector3.ZERO
			for influence: int in sample.joints.size():
				var joint: int = sample.joints[influence]
				if not joint_transforms.has(joint):
					joint_transforms[joint] = skeleton_to_seat * skel.get_bone_global_pose(joint)
				var joint_transform: Transform3D = joint_transforms[joint]
				p += (joint_transform * sample.bind_points[influence]) * sample.weights[influence]
			if p.x > bounds.position.x + 0.009 and p.x < bounds.end.x - 0.009 and p.z > bounds.position.z + 0.009 and p.z < bounds.end.z - 0.009 and p.y > bounds.position.y - 0.08:
				lift = maxf(lift, (bounds.end.y + 0.012 - p.y) / sample.controlled_weight)
		if lift <= 0.001:
			continue
		var parent: int = skel.get_bone_parent(bone)
		if parent >= 0:
			var up_in_parent: Vector3 = skel.get_bone_global_pose(parent).basis.inverse() * seat_to_skeleton.basis.y
			skel.set_bone_pose_position(bone, skel.get_bone_pose_position(bone) + up_in_parent * minf(lift, 0.115) * _sit_blend)
			joint_transforms.clear()


func _cache_garment_contact_samples(skel: Skeleton3D) -> void:
	_seat_samples_cached = true
	var garment_bones: Dictionary = {}
	for spring: SpringBone in _spring_bones:
		if spring.is_skirt_garment and spring.chain_depth > 0:
			garment_bones[spring.bone_idx] = spring
	var model: Node = owner_chibi.get("model_instance") as Node
	if garment_bones.is_empty() or model == null:
		return
	# Keep one measured vertex per cell in the dominant bone's bind space.
	for child: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = child as MeshInstance3D
		if mesh.skin == null or mesh.mesh == null or not mesh.is_visible_in_tree():
			continue
		var relevant_binds: Dictionary = {}
		var joint_for_bind: PackedInt32Array = []
		for bind: int in mesh.skin.get_bind_count():
			var index: int = mesh.skin.get_bind_bone(bind)
			if index < 0:
				index = skel.find_bone(mesh.skin.get_bind_name(bind))
			joint_for_bind.append(index)
			if garment_bones.has(index):
				relevant_binds[bind] = garment_bones[index]
		if relevant_binds.is_empty():
			continue
		var visited: Dictionary = {}
		for surface: int in mesh.mesh.get_surface_count():
			var arrays: Array = mesh.mesh.surface_get_arrays(surface)
			if not arrays[Mesh.ARRAY_BONES] is PackedInt32Array or not arrays[Mesh.ARRAY_WEIGHTS] is PackedFloat32Array:
				continue
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var binds: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			if vertices.is_empty() or binds.is_empty():
				continue
			var stride: int = floori(float(binds.size()) / float(vertices.size()))
			for vertex: int in vertices.size():
				var first: int = vertex * stride
				var primary: int = first
				for component: int in range(first + 1, first + stride):
					if weights[component] > weights[primary]:
						primary = component
				var bind: int = binds[primary]
				if relevant_binds.has(bind):
					var spring: SpringBone = relevant_binds[bind]
					var sample: Vector3 = mesh.skin.get_bind_pose(bind) * vertices[vertex]
					var cell: Vector3i = Vector3i((sample / 0.008).round())
					var key: Vector4i = Vector4i(bind, cell.x, cell.y, cell.z)
					if not visited.has(key):
						visited[key] = true
						var contact: GarmentContact = GarmentContact.new()
						contact.controlled_weight = maxf(weights[primary], 0.15)
						for component: int in range(first, first + stride):
							var component_bind: int = binds[component]
							if weights[component] > 0.0 and joint_for_bind[component_bind] >= 0:
								contact.joints.append(joint_for_bind[component_bind])
								contact.bind_points.append(mesh.skin.get_bind_pose(component_bind) * vertices[vertex])
								contact.weights.append(weights[component])
						spring.contact_samples.append(contact)


func _apply_seated_skirt_poses(skel: Skeleton3D, axis_x: Vector3, axis_z: Vector3) -> void:
	if _spring_bones.is_empty():
		return

	if _sit_blend <= 0.05 and _back_skirt_scale_active:
		for sb: SpringBone in _spring_bones:
			if sb.is_skirt_garment and sb.is_skirt_back:
				skel.set_bone_pose_scale(sb.bone_idx, skel.get_bone_rest(sb.bone_idx).basis.get_scale())
		_back_skirt_scale_active = false

	if _sit_blend <= 0.01:
		if _back_skirt_pos_offset_active:
			for sb: SpringBone in _spring_bones:
				if sb.is_skirt_garment and sb.is_skirt_back and sb.chain_depth == 0 and sb.max_chain_depth >= 3:
					skel.set_bone_pose_position(sb.bone_idx, skel.get_bone_rest(sb.bone_idx).origin)
			_back_skirt_pos_offset_active = false
		return

	# Full-direction seated cloth solver (Front / Side / Back), adapting automatically to long vs short skirts
	for sb: SpringBone in _spring_bones:
		if not sb.is_skirt_garment:
			continue
		var is_long: bool = (sb.max_chain_depth >= 3)
		var side_sign: float = (1.0 if sb.radial_xz.x >= 0.0 else -1.0)

		if sb.is_skirt_front:
			if sb.chain_depth == 0:
				_slerp_bone_to_rest(skel, sb.bone_idx, 0.90 * _sit_blend)
				_apply_axis_delta(skel, sb.bone_idx, axis_x, deg_to_rad(-76.0 * _sit_blend))
			elif sb.chain_depth == 1:
				_slerp_bone_to_rest(skel, sb.bone_idx, 0.85 * _sit_blend)
				_apply_axis_delta(skel, sb.bone_idx, axis_x, deg_to_rad((-4.0 if is_long else 4.0) * _sit_blend))
			elif sb.chain_depth == 2:
				_slerp_bone_to_rest(skel, sb.bone_idx, 0.80 * _sit_blend)
				_apply_axis_delta(skel, sb.bone_idx, axis_x, deg_to_rad((56.0 if is_long else 22.0) * _sit_blend))
			else:
				_slerp_bone_to_rest(skel, sb.bone_idx, 0.75 * _sit_blend)
				_apply_axis_delta(skel, sb.bone_idx, axis_x, deg_to_rad(26.0 * _sit_blend))
		elif sb.is_skirt_side:
			if sb.chain_depth == 0:
				_slerp_bone_to_rest(skel, sb.bone_idx, 0.90 * _sit_blend)
				_apply_axis_delta(skel, sb.bone_idx, axis_x, deg_to_rad((-70.0 if is_long else -58.0) * _sit_blend))
				_apply_axis_delta(skel, sb.bone_idx, axis_z, deg_to_rad(side_sign * 20.0 * _sit_blend))
			elif sb.chain_depth == 1:
				_slerp_bone_to_rest(skel, sb.bone_idx, 0.80 * _sit_blend)
				_apply_axis_delta(skel, sb.bone_idx, axis_x, deg_to_rad((16.0 if is_long else 12.0) * _sit_blend))
				_apply_axis_delta(skel, sb.bone_idx, axis_z, deg_to_rad(side_sign * 6.0 * _sit_blend))
			elif sb.chain_depth == 2:
				_slerp_bone_to_rest(skel, sb.bone_idx, 0.75 * _sit_blend)
				_apply_axis_delta(skel, sb.bone_idx, axis_x, deg_to_rad((42.0 if is_long else 18.0) * _sit_blend))
			else:
				_slerp_bone_to_rest(skel, sb.bone_idx, 0.70 * _sit_blend)
				_apply_axis_delta(skel, sb.bone_idx, axis_x, deg_to_rad(22.0 * _sit_blend))
		elif sb.is_skirt_back:
			var is_fluffy_long: bool = is_long and sb.rest_out_deg >= 14.0
			if sb.chain_depth == 0:
				_slerp_bone_to_rest(skel, sb.bone_idx, 0.92 * _sit_blend)
				var target_back_deg: float = (41.0 if is_long else 34.0)
				var applied_back_deg: float = clampf(target_back_deg - sb.rest_out_deg, 10.0, target_back_deg)
				_apply_axis_delta(skel, sb.bone_idx, axis_x, deg_to_rad(applied_back_deg * _sit_blend))
				_apply_axis_delta(skel, sb.bone_idx, axis_z, deg_to_rad(side_sign * 12.0 * _sit_blend))
				if is_long:
					var par_idx: int = skel.get_bone_parent(sb.bone_idx)
					if par_idx >= 0:
						var par_basis: Basis = skel.get_bone_global_pose(par_idx).basis.orthonormalized()
						var back_in_par: Vector3 = (par_basis.inverse() * (-axis_z)).normalized()
						var rest_origin: Vector3 = skel.get_bone_rest(sb.bone_idx).origin
						skel.set_bone_pose_position(sb.bone_idx, rest_origin + back_in_par * (0.010 * _sit_blend))
						_back_skirt_pos_offset_active = true
			elif sb.chain_depth == 1:
				_slerp_bone_to_rest(skel, sb.bone_idx, 0.85 * _sit_blend)
				var d1_deg: float = (10.0 if is_fluffy_long else (20.0 if is_long else 24.0))
				_apply_axis_delta(skel, sb.bone_idx, axis_x, deg_to_rad(d1_deg * _sit_blend))
				if is_long and _sit_blend > 0.05:
					var rest_s1: Vector3 = skel.get_bone_rest(sb.bone_idx).basis.get_scale()
					skel.set_bone_pose_scale(sb.bone_idx, rest_s1 * lerpf(1.0, 0.72, _sit_blend))
					_back_skirt_scale_active = true
			elif sb.chain_depth == 2:
				_slerp_bone_to_rest(skel, sb.bone_idx, 0.80 * _sit_blend)
				var d2_deg: float = (-16.0 if is_fluffy_long else (-14.0 if is_long else 8.0))
				_apply_axis_delta(skel, sb.bone_idx, axis_x, deg_to_rad(d2_deg * _sit_blend))
				if is_long and _sit_blend > 0.05:
					var rest_s2: Vector3 = skel.get_bone_rest(sb.bone_idx).basis.get_scale()
					skel.set_bone_pose_scale(sb.bone_idx, rest_s2 * lerpf(1.0, 0.68, _sit_blend))
					_back_skirt_scale_active = true
			else:
				_slerp_bone_to_rest(skel, sb.bone_idx, 0.75 * _sit_blend)
				var d3_deg: float = (-18.0 if is_fluffy_long else (-20.0 if is_long else -10.0))
				_apply_axis_delta(skel, sb.bone_idx, axis_x, deg_to_rad(d3_deg * _sit_blend))
				if is_long and _sit_blend > 0.05:
					var rest_s3: Vector3 = skel.get_bone_rest(sb.bone_idx).basis.get_scale()
					skel.set_bone_pose_scale(sb.bone_idx, rest_s3 * lerpf(1.0, 0.64, _sit_blend))
					_back_skirt_scale_active = true


func _apply_seated_wings_and_ribbons(skel: Skeleton3D, axis_x: Vector3, axis_z: Vector3) -> void:
	if _spring_bones.is_empty():
		return

	if _sit_blend <= 0.05:
		if _wing_ribbon_scale_active:
			for sb: SpringBone in _spring_bones:
				if sb.is_wing or sb.is_back_ribbon:
					skel.set_bone_pose_scale(sb.bone_idx, skel.get_bone_rest(sb.bone_idx).basis.get_scale())
			_wing_ribbon_scale_active = false
		return

	for sb: SpringBone in _spring_bones:
		if not sb.is_wing and not sb.is_back_ribbon:
			continue
		var side_sign: float = (1.0 if sb.radial_xz.x >= 0.0 else -1.0)
		if absf(sb.radial_xz.x) < 0.01:
			var bn_low: String = skel.get_bone_name(sb.bone_idx).to_lower()
			if bn_low.contains("_r_") or bn_low.contains("right"):
				side_sign = -1.0
			elif bn_low.contains("_l_") or bn_low.contains("left"):
				side_sign = 1.0

		if sb.is_wing:
			var rest_s: Vector3 = skel.get_bone_rest(sb.bone_idx).basis.get_scale()
			if sb.chain_depth == 0:
				_slerp_bone_to_rest(skel, sb.bone_idx, 0.88 * _sit_blend)
				_apply_axis_delta(skel, sb.bone_idx, axis_x, deg_to_rad(44.0 * _sit_blend))
				_apply_axis_delta(skel, sb.bone_idx, axis_z, deg_to_rad(side_sign * 34.0 * _sit_blend))
				skel.set_bone_pose_scale(sb.bone_idx, rest_s * lerpf(1.0, 0.84, _sit_blend))
			elif sb.chain_depth == 1:
				_slerp_bone_to_rest(skel, sb.bone_idx, 0.80 * _sit_blend)
				_apply_axis_delta(skel, sb.bone_idx, axis_x, deg_to_rad(22.0 * _sit_blend))
				_apply_axis_delta(skel, sb.bone_idx, axis_z, deg_to_rad(side_sign * 14.0 * _sit_blend))
				skel.set_bone_pose_scale(sb.bone_idx, rest_s * lerpf(1.0, 0.82, _sit_blend))
			else:
				_slerp_bone_to_rest(skel, sb.bone_idx, 0.72 * _sit_blend)
				_apply_axis_delta(skel, sb.bone_idx, axis_x, deg_to_rad(12.0 * _sit_blend))
				skel.set_bone_pose_scale(sb.bone_idx, rest_s * lerpf(1.0, 0.80, _sit_blend))
			_wing_ribbon_scale_active = true
		elif sb.is_back_ribbon:
			if sb.chain_depth == 0:
				_slerp_bone_to_rest(skel, sb.bone_idx, 0.88 * _sit_blend)
				_apply_axis_delta(skel, sb.bone_idx, axis_x, deg_to_rad(48.0 * _sit_blend))
				_apply_axis_delta(skel, sb.bone_idx, axis_z, deg_to_rad(side_sign * 14.0 * _sit_blend))
			else:
				_slerp_bone_to_rest(skel, sb.bone_idx, 0.80 * _sit_blend)
				_apply_axis_delta(skel, sb.bone_idx, axis_x, deg_to_rad(18.0 * _sit_blend))
				var rest_sr: Vector3 = skel.get_bone_rest(sb.bone_idx).basis.get_scale()
				skel.set_bone_pose_scale(sb.bone_idx, rest_sr * lerpf(1.0, 0.75, _sit_blend))
				_wing_ribbon_scale_active = true


func _apply_lying_skirt_poses(skel: Skeleton3D, axis_x: Vector3, axis_z: Vector3) -> void:
	if _lie_blend <= 0.05 or _spring_bones.is_empty():
		return

	# Gently drape skirt/dress panels over relaxed slightly-bent knees & mattress when lying,
	# and flatten wings & waist ribbons cleanly so they never pierce mattress or quilt.
	for sb: SpringBone in _spring_bones:
		if sb.is_wing or sb.is_back_ribbon:
			_slerp_bone_to_rest(skel, sb.bone_idx, 0.90 * _lie_blend)
			continue
		if not sb.is_skirt_garment:
			continue
		_slerp_bone_to_rest(skel, sb.bone_idx, 0.95 * _lie_blend)
		var side_sign: float = (1.0 if sb.radial_xz.x >= 0.0 else -1.0)
		if sb.is_skirt_front:
			if sb.chain_depth == 0:
				_apply_axis_delta(skel, sb.bone_idx, axis_x, deg_to_rad(-6.0 * _lie_blend))
			elif sb.chain_depth == 1:
				_apply_axis_delta(skel, sb.bone_idx, axis_x, deg_to_rad(4.0 * _lie_blend))
		elif sb.is_skirt_back:
			if sb.chain_depth == 0:
				_apply_axis_delta(skel, sb.bone_idx, axis_x, deg_to_rad(-10.0 * _lie_blend))
			elif sb.chain_depth == 1:
				_apply_axis_delta(skel, sb.bone_idx, axis_x, deg_to_rad(-6.0 * _lie_blend))
		elif sb.is_skirt_side:
			if sb.chain_depth == 0:
				_apply_axis_delta(skel, sb.bone_idx, axis_z, deg_to_rad(side_sign * 8.0 * _lie_blend))


func _apply_spine_poses(skel: Skeleton3D, axis_x: Vector3, axis_y: Vector3, axis_z: Vector3) -> void:
	var spine_rest_w: float = _get_torso_square_weight() * 0.85
	if spine_rest_w > 0.005:
		_slerp_bone_to_rest(skel, _idx_spine, spine_rest_w)
		_slerp_bone_to_rest(skel, _idx_spine1, spine_rest_w)

	var total_fwd: float = _spine_fwd_deg
	var total_yaw: float = 0.0
	var total_roll: float = _spine_roll_deg
	if _dangle_blend > 0.005:
		total_fwd += clampf(_dangle_pitch_deg * 0.45 * _dangle_blend, -DANGLE_MAX_DEG, DANGLE_MAX_DEG)
		total_roll += clampf(-_dangle_roll_deg * 0.45 * _dangle_blend, -DANGLE_MAX_DEG, DANGLE_MAX_DEG)

	var walk_w: float = _get_effective_walk_weight()
	if walk_w > 0.005:
		var s: float = sin(walk_cycle_phase)
		# Slight forward stride lean (+X), counter-shoulder twist (+Y opposes pelvis), lateral counter-roll + turn bank (+Z)
		total_fwd += (4.5 + absf(s) * 1.2) * walk_w
		total_yaw += s * 8.5 * walk_w
		total_roll += (s * 2.4 - _walk_bank_smooth * 7.5) * walk_w

	if _idx_spine >= 0 and _idx_spine1 >= 0:
		if absf(total_fwd) > 0.2:
			_apply_axis_delta(skel, _idx_spine, axis_x, deg_to_rad(total_fwd * 0.55))
			_apply_axis_delta(skel, _idx_spine1, axis_x, deg_to_rad(total_fwd * 0.45))
		if absf(total_yaw) > 0.2:
			_apply_axis_delta(skel, _idx_spine, axis_y, deg_to_rad(total_yaw * 0.45))
			_apply_axis_delta(skel, _idx_spine1, axis_y, deg_to_rad(total_yaw * 0.55))
		if absf(total_roll) > 0.2:
			_apply_axis_delta(skel, _idx_spine, axis_z, deg_to_rad(total_roll * 0.55))
			_apply_axis_delta(skel, _idx_spine1, axis_z, deg_to_rad(total_roll * 0.45))
	elif _idx_spine >= 0:
		if absf(total_fwd) > 0.2:
			_apply_axis_delta(skel, _idx_spine, axis_x, deg_to_rad(total_fwd))
		if absf(total_yaw) > 0.2:
			_apply_axis_delta(skel, _idx_spine, axis_y, deg_to_rad(total_yaw))
		if absf(total_roll) > 0.2:
			_apply_axis_delta(skel, _idx_spine, axis_z, deg_to_rad(total_roll))


func _apply_arm_poses(skel: Skeleton3D, axis_x: Vector3, axis_y: Vector3, axis_z: Vector3) -> void:
	var dangle_arm_pitch: float = clampf(_dangle_pitch_deg * 0.65 * _dangle_blend, -DANGLE_MAX_DEG, DANGLE_MAX_DEG)
	var dangle_arm_roll: float = clampf(_dangle_roll_deg * 0.65 * _dangle_blend, -DANGLE_MAX_DEG, DANGLE_MAX_DEG)

	var walk_w: float = _get_effective_walk_weight()
	var walk_l_pitch: float = 0.0
	var walk_r_pitch: float = 0.0
	var walk_l_out: float = 0.0
	var walk_r_out: float = 0.0
	var walk_l_farm_bend: float = 0.0
	var walk_r_farm_bend: float = 0.0
	if walk_w > 0.005:
		var s: float = sin(walk_cycle_phase)
		var r_swing_scale: float = clampf(1.0 - _walk_umbrella_blend, 0.0, 1.0)
		# Counter-swing opposite to legs: when left thigh goes forward (-X, s>0), left arm goes back (+X) & right arm goes forward (-X)
		walk_l_pitch = s * 19.0 * walk_w
		walk_r_pitch = -s * 19.0 * walk_w * r_swing_scale
		# Natural forward-swing elbow flexion (-X bends forearm forward/up)
		walk_l_farm_bend = -(4.0 + maxf(0.0, -sin(walk_cycle_phase - 0.20)) * 15.0) * walk_w
		walk_r_farm_bend = -(4.0 + maxf(0.0, sin(walk_cycle_phase - 0.20)) * 15.0) * walk_w * r_swing_scale
		# Gentle outward clearance so swinging hands never clip dresses/skirts
		walk_l_out = 3.5 * walk_w
		walk_r_out = -3.5 * walk_w * r_swing_scale

	# Left arm: rest-pose slerp + A/T-pose neutralization to relaxed side before procedural angles
	if _l_arm_rest_blend > 0.005:
		_slerp_bone_to_rest(skel, _idx_l_clavicle, _l_arm_rest_blend * 0.65)
		_slerp_bone_to_rest(skel, _idx_l_uarm, _l_arm_rest_blend)
		_slerp_bone_to_rest(skel, _idx_l_farm, _l_arm_rest_blend)
		_slerp_bone_to_rest(skel, _idx_l_hand, _l_arm_rest_blend * 0.65)
		_neutralize_arm_to_down(skel, _idx_l_uarm, _idx_l_farm, axis_y, _l_arm_rest_blend, 12.0)

	var l_pitch: float = _l_uarm_pitch_deg + dangle_arm_pitch + walk_l_pitch
	var l_out: float = _l_uarm_out_deg + dangle_arm_roll + walk_l_out
	if absf(l_pitch) > 0.2:
		_apply_axis_delta(skel, _idx_l_uarm, axis_x, deg_to_rad(l_pitch))
	if absf(_l_uarm_in_deg) > 0.2:
		_apply_axis_delta(skel, _idx_l_uarm, axis_y, deg_to_rad(_l_uarm_in_deg))
	if absf(l_out) > 0.2:
		_apply_axis_delta(skel, _idx_l_uarm, axis_z, deg_to_rad(l_out))

	if _idx_l_farm >= 0:
		var l_farm_bend: float = _l_farm_bend_deg + walk_l_farm_bend
		if absf(l_farm_bend) > 0.2:
			_apply_axis_delta(skel, _idx_l_farm, axis_x, deg_to_rad(l_farm_bend))
		if absf(_l_farm_in_deg) > 0.2:
			_apply_axis_delta(skel, _idx_l_farm, axis_y, deg_to_rad(_l_farm_in_deg))
		if absf(_l_farm_roll_deg) > 0.2:
			_apply_axis_delta(skel, _idx_l_farm, axis_z, deg_to_rad(_l_farm_roll_deg))

	# Right arm: rest-pose slerp + A/T-pose neutralization to relaxed side before procedural angles
	if _r_arm_rest_blend > 0.005:
		_slerp_bone_to_rest(skel, _idx_r_clavicle, _r_arm_rest_blend * 0.65)
		_slerp_bone_to_rest(skel, _idx_r_uarm, _r_arm_rest_blend)
		_slerp_bone_to_rest(skel, _idx_r_farm, _r_arm_rest_blend)
		_slerp_bone_to_rest(skel, _idx_r_hand, _r_arm_rest_blend * 0.65)
		_neutralize_arm_to_down(skel, _idx_r_uarm, _idx_r_farm, axis_y, _r_arm_rest_blend, 12.0)

	var r_pitch: float = _r_uarm_pitch_deg + dangle_arm_pitch + walk_r_pitch
	var r_out: float = _r_uarm_out_deg + dangle_arm_roll + walk_r_out
	if absf(r_pitch) > 0.2:
		_apply_axis_delta(skel, _idx_r_uarm, axis_x, deg_to_rad(r_pitch))
	if absf(_r_uarm_in_deg) > 0.2:
		_apply_axis_delta(skel, _idx_r_uarm, axis_y, deg_to_rad(_r_uarm_in_deg))
	if absf(r_out) > 0.2:
		_apply_axis_delta(skel, _idx_r_uarm, axis_z, deg_to_rad(r_out))

	if _idx_r_farm >= 0:
		var r_farm_bend: float = _r_farm_bend_deg + walk_r_farm_bend
		if absf(r_farm_bend) > 0.2:
			_apply_axis_delta(skel, _idx_r_farm, axis_x, deg_to_rad(r_farm_bend))
		if absf(_r_farm_in_deg) > 0.2:
			_apply_axis_delta(skel, _idx_r_farm, axis_y, deg_to_rad(_r_farm_in_deg))
		if absf(_r_farm_roll_deg) > 0.2:
			_apply_axis_delta(skel, _idx_r_farm, axis_z, deg_to_rad(_r_farm_roll_deg))


# =============================================================================
# Step 5: Neck (30%) + Head (70%) Gaze Tracking & Pose Pitch/Roll
# =============================================================================
func _is_gaze_allowed_pose() -> bool:
	return (
		pose_mode == "stand"
		or pose_mode == "walk"
		or pose_mode == "sit_sofa"
		or pose_mode == "sofa_drink_tea"
		or pose_mode == "play_phone"
		or pose_mode == "window_gaze"
	)


func _update_and_apply_head_and_gaze(
	skel: Skeleton3D,
	dt: float,
	chibi_basis: Basis,
	axis_x: Vector3,
	axis_y: Vector3,
	axis_z: Vector3
) -> void:
	if _idx_head < 0:
		return

	# Cleanly normalize Cafe_Idle contrapposto neck/head counter-twist whenever pelvis is squared
	var head_rest_w: float = _get_torso_square_weight() * 0.85
	if head_rest_w > 0.005:
		_slerp_bone_to_rest(skel, _idx_neck, head_rest_w)
		_slerp_bone_to_rest(skel, _idx_head, head_rest_w)

	var look_rate: float = clampf(dt * 7.5, 0.0, 1.0)
	var want_weight: float = 0.0
	var want_yaw_deg: float = 0.0
	var want_pitch_deg: float = 0.0

	if _has_look_target and _is_gaze_allowed_pose():
		var pre_head_w: Vector3 = skel.global_transform * skel.get_bone_global_pose(_idx_head).origin
		var to_target_w: Vector3 = _look_target_world - pre_head_w
		if to_target_w.length_squared() > 0.0025:
			var local_dir: Vector3 = chibi_basis.inverse() * to_target_w
			# Smoothly fade gaze out if target moves behind the character's shoulders
			var front_fade: float = clampf((local_dir.z + 0.15) / 0.35, 0.0, 1.0)
			want_weight = _look_requested_weight * front_fade
			if want_weight > 0.001:
				var raw_yaw: float = rad_to_deg(atan2(local_dir.x, maxf(local_dir.z, 0.08)))
				var horiz_len: float = maxf(Vector2(local_dir.x, local_dir.z).length(), 0.08)
				var raw_pitch: float = rad_to_deg(atan2(-local_dir.y, horiz_len))
				want_yaw_deg = clampf(raw_yaw, -LOOK_YAW_MAX_DEG, LOOK_YAW_MAX_DEG)
				want_pitch_deg = clampf(raw_pitch, LOOK_PITCH_MIN_DEG, LOOK_PITCH_MAX_DEG)

	_cur_look_weight = lerpf(_cur_look_weight, want_weight, look_rate)
	_cur_look_yaw_deg = lerpf(_cur_look_yaw_deg, want_yaw_deg, look_rate)
	_cur_look_pitch_deg = lerpf(_cur_look_pitch_deg, want_pitch_deg, look_rate)

	var applied_look_yaw: float = _cur_look_yaw_deg * _cur_look_weight
	var applied_look_pitch: float = _cur_look_pitch_deg * _cur_look_weight

	# Subtle emotional head tilt flavor when standing / relaxing
	var emo_roll_deg: float = 0.0
	if pose_mode == "stand" or pose_mode == "sit_sofa":
		match emotion_state:
			"thinking":
				emo_roll_deg = 6.0
			"shy":
				emo_roll_deg = -4.5
			"happy":
				emo_roll_deg = sin(anim_time * 2.1) * 2.5

	# Gentle head stabilization & subtle double-step bob/nod during walking
	var walk_head_yaw: float = 0.0
	var walk_head_pitch: float = 0.0
	var walk_head_roll: float = 0.0
	var walk_w: float = _get_effective_walk_weight()
	if walk_w > 0.005:
		var s: float = sin(walk_cycle_phase)
		walk_head_yaw = -s * 2.4 * walk_w
		walk_head_pitch = (-2.5 + cos(walk_cycle_phase * 2.0) * 1.8) * walk_w
		walk_head_roll = (s * 0.8 + _walk_bank_smooth * 2.2) * walk_w

	var eff_head_yaw: float = _head_yaw_deg + walk_head_yaw
	var eff_head_pitch: float = _head_pitch_deg + walk_head_pitch
	var eff_head_roll: float = _head_roll_deg + emo_roll_deg + walk_head_roll

	if _idx_neck >= 0:
		var neck_yaw: float = applied_look_yaw * 0.30 + eff_head_yaw * 0.30
		var neck_pitch: float = applied_look_pitch * 0.30 + eff_head_pitch * 0.25
		if absf(neck_yaw) > 0.15:
			_apply_axis_delta(skel, _idx_neck, axis_y, deg_to_rad(neck_yaw))
		if absf(neck_pitch) > 0.15:
			_apply_axis_delta(skel, _idx_neck, axis_x, deg_to_rad(neck_pitch))

		var head_yaw: float = applied_look_yaw * 0.70 + eff_head_yaw * 0.70
		var head_pitch: float = applied_look_pitch * 0.70 + eff_head_pitch * 0.75
		if absf(head_yaw) > 0.15:
			_apply_axis_delta(skel, _idx_head, axis_y, deg_to_rad(head_yaw))
		if absf(head_pitch) > 0.15:
			_apply_axis_delta(skel, _idx_head, axis_x, deg_to_rad(head_pitch))
		if absf(eff_head_roll) > 0.15:
			_apply_axis_delta(skel, _idx_head, axis_z, deg_to_rad(eff_head_roll))
	else:
		var total_yaw: float = applied_look_yaw + eff_head_yaw
		var total_pitch: float = applied_look_pitch + eff_head_pitch
		if absf(total_yaw) > 0.15:
			_apply_axis_delta(skel, _idx_head, axis_y, deg_to_rad(total_yaw))
		if absf(total_pitch) > 0.15:
			_apply_axis_delta(skel, _idx_head, axis_x, deg_to_rad(total_pitch))
		if absf(eff_head_roll) > 0.15:
			_apply_axis_delta(skel, _idx_head, axis_z, deg_to_rad(eff_head_roll))


# =============================================================================
# Step 6: Natural Blink, Sleep/Drowse Eyelids, Safe Iris Squash & Eyebrows
# =============================================================================
func _update_and_apply_face(skel: Skeleton3D, dt: float) -> void:
	if _idx_head < 0:
		return

	# 6a. Advance randomized blink timer (every 2.8~5.6s, 0.14s duration, 15% double blink)
	if pose_mode == "sleep_bed":
		_blink_active = false
		_blink_double_pending = false
		_blink_close = 0.0
	else:
		if _blink_active:
			_blink_elapsed += dt
			if _blink_elapsed >= BLINK_DURATION_SEC:
				_blink_active = false
				_blink_close = 0.0
				if _blink_double_pending:
					_blink_double_pending = false
					_blink_gap_timer = DOUBLE_BLINK_GAP_SEC
			else:
				var u: float = clampf(_blink_elapsed / BLINK_DURATION_SEC, 0.0, 1.0)
				_blink_close = pow(sin(u * PI), 0.75)
		elif _blink_gap_timer > 0.0:
			_blink_gap_timer -= dt
			_blink_close = 0.0
			if _blink_gap_timer <= 0.0:
				_blink_active = true
				_blink_elapsed = 0.0
		else:
			_blink_close = 0.0
			_blink_cooldown -= dt
			if _blink_cooldown <= 0.0:
				_blink_active = true
				_blink_elapsed = 0.0
				_blink_double_pending = (_rng.randf() < DOUBLE_BLINK_CHANCE)
				_blink_cooldown = _rng.randf_range(2.8, 5.6)

	# 6b. Target base eye closure from pose and emotion
	var want_base_close: float = 0.0
	var want_happy_cheek: float = 0.0
	if pose_mode == "sleep_bed":
		want_base_close = 1.0
	elif pose_mode == "desk_drowse":
		want_base_close = lerpf(0.45, 0.84, _drowse_droop)
	elif emotion_state == "tired" or emotion_state == "lazy":
		want_base_close = 0.42
	elif emotion_state == "surprised":
		want_base_close = -0.10
	elif emotion_state == "panic":
		want_base_close = -0.08
	elif emotion_state == "happy":
		want_happy_cheek = 0.35

	var eye_rate: float = clampf(dt * 8.5, 0.0, 1.0)
	_cur_base_eye_close = lerpf(_cur_base_eye_close, want_base_close, eye_rate)
	_cur_happy_cheek = lerpf(_cur_happy_cheek, want_happy_cheek, eye_rate)

	var eye_close: float = clampf(maxf(_cur_base_eye_close, _blink_close), -0.12, 1.0)

	var head_gp: Transform3D = skel.get_bone_global_pose(_idx_head)
	var head_up_skel: Vector3 = (head_gp.basis.orthonormalized() * _head_local_up).normalized()

	# 6c. Upper eyelids: millimeter downward shift along head-up axis (never double-stacks anim blink!)
	var full_drop: float = _eye_open_span * 1.42
	_apply_eyelid_vertical_shift(skel, _idx_eyelid_up_l, head_up_skel, -full_drop * eye_close, eye_close >= 0.0)
	_apply_eyelid_vertical_shift(skel, _idx_eyelid_up_r, head_up_skel, -full_drop * eye_close, eye_close >= 0.0)

	# 6d. Lower eyelids: subtle upward lift during blink/sleep/happy smile
	var dn_amount: float = maxf(maxf(eye_close, 0.0), _cur_happy_cheek)
	var full_lift: float = _eye_open_span * 0.26
	if dn_amount > 0.01:
		_apply_lower_eyelid_lift(skel, _idx_eyelid_dn_l, head_up_skel, full_lift * dn_amount)
		_apply_lower_eyelid_lift(skel, _idx_eyelid_dn_r, head_up_skel, full_lift * dn_amount)

	# 6e. Irises: strictly vertical local scale compression only (NEVER push +Z or rotate!)
	var squash_weight: float = clampf(eye_close, 0.0, 1.0)
	if squash_weight > 0.02:
		var squash_factor: float = lerpf(1.0, 0.28, squash_weight)
		_apply_safe_iris_vertical_squash(skel, _idx_iris_l, _iris_l_up_axis, squash_factor)
		_apply_safe_iris_vertical_squash(skel, _idx_iris_r, _iris_r_up_axis, squash_factor)

	# 6f. Eyebrows micro-expressions along head-up axis (safely guarded for non-eyebrow models)
	var want_l1: float = 0.0
	var want_l2: float = 0.0
	var want_r1: float = 0.0
	var want_r2: float = 0.0

	if pose_mode == "sleep_bed":
		want_l1 = -0.004
		want_l2 = -0.005
		want_r1 = -0.004
		want_r2 = -0.005
	else:
		match emotion_state:
			"happy":
				want_l1 = 0.006
				want_l2 = 0.008
				want_r1 = 0.006
				want_r2 = 0.008
			"shy":
				want_l1 = 0.007
				want_l2 = -0.005
				want_r1 = 0.007
				want_r2 = -0.005
			"tired":
				want_l1 = 0.004
				want_l2 = -0.008
				want_r1 = 0.004
				want_r2 = -0.008
			"lazy":
				want_l1 = -0.005
				want_l2 = -0.006
				want_r1 = -0.005
				want_r2 = -0.006
			"angry":
				want_l1 = -0.011
				want_l2 = 0.007
				want_r1 = -0.011
				want_r2 = 0.007
			"surprised":
				want_l1 = 0.012
				want_l2 = 0.011
				want_r1 = 0.012
				want_r2 = 0.011
			"panic":
				want_l1 = 0.010
				want_l2 = -0.004
				want_r1 = 0.010
				want_r2 = -0.004
			"thinking":
				want_l1 = 0.007
				want_l2 = 0.009
				want_r1 = -0.005
				want_r2 = -0.003
			_:
				pass

	var brow_scale: float = clampf(_eye_open_span / 0.049, 0.4, 2.5)
	var brow_rate: float = clampf(dt * 8.0, 0.0, 1.0)
	_cur_brow_l1 = lerpf(_cur_brow_l1, want_l1 * brow_scale, brow_rate)
	_cur_brow_l2 = lerpf(_cur_brow_l2, want_l2 * brow_scale, brow_rate)
	_cur_brow_r1 = lerpf(_cur_brow_r1, want_r1 * brow_scale, brow_rate)
	_cur_brow_r2 = lerpf(_cur_brow_r2, want_r2 * brow_scale, brow_rate)

	_apply_brow_vertical_offset(skel, _idx_brow_l1, head_up_skel, _cur_brow_l1)
	_apply_brow_vertical_offset(skel, _idx_brow_l2, head_up_skel, _cur_brow_l2)
	_apply_brow_vertical_offset(skel, _idx_brow_r1, head_up_skel, _cur_brow_r1)
	_apply_brow_vertical_offset(skel, _idx_brow_r2, head_up_skel, _cur_brow_r2)


func _apply_eyelid_vertical_shift(
	skel: Skeleton3D,
	bone_idx: int,
	head_up_skel: Vector3,
	desired_rel_offset: float,
	closing: bool
) -> void:
	if bone_idx < 0 or absf(desired_rel_offset) < 0.0002:
		return
	var par_idx: int = skel.get_bone_parent(bone_idx)
	if par_idx < 0:
		return
	var par_basis: Basis = skel.get_bone_global_pose(par_idx).basis.orthonormalized()
	var up_in_par: Vector3 = (par_basis.inverse() * head_up_skel).normalized()
	var cur_pos: Vector3 = skel.get_bone_pose_position(bone_idx)
	var rest_pos: Vector3 = skel.get_bone_rest(bone_idx).origin
	var cur_rel_up: float = (cur_pos - rest_pos).dot(up_in_par)

	if closing:
		# Cap relative to rest so procedural blink/sleep never stacks past built-in idle blink
		if desired_rel_offset < cur_rel_up:
			var delta_up: float = desired_rel_offset - cur_rel_up
			skel.set_bone_pose_position(bone_idx, cur_pos + up_in_par * delta_up)
	else:
		# Small wide-eyed upward lift (surprised)
		var lift: float = minf(desired_rel_offset * 0.25, _eye_open_span * 0.14)
		skel.set_bone_pose_position(bone_idx, cur_pos + up_in_par * lift)


func _apply_lower_eyelid_lift(
	skel: Skeleton3D,
	bone_idx: int,
	head_up_skel: Vector3,
	desired_lift: float
) -> void:
	if bone_idx < 0 or desired_lift < 0.0002:
		return
	var par_idx: int = skel.get_bone_parent(bone_idx)
	if par_idx < 0:
		return
	var par_basis: Basis = skel.get_bone_global_pose(par_idx).basis.orthonormalized()
	var up_in_par: Vector3 = (par_basis.inverse() * head_up_skel).normalized()
	var cur_pos: Vector3 = skel.get_bone_pose_position(bone_idx)
	var rest_pos: Vector3 = skel.get_bone_rest(bone_idx).origin
	var cur_rel_up: float = (cur_pos - rest_pos).dot(up_in_par)
	if desired_lift > cur_rel_up:
		var delta_up: float = desired_lift - cur_rel_up
		skel.set_bone_pose_position(bone_idx, cur_pos + up_in_par * delta_up)


func _apply_safe_iris_vertical_squash(
	skel: Skeleton3D,
	bone_idx: int,
	up_axis: int,
	squash_factor: float
) -> void:
	if bone_idx < 0 or up_axis < 0:
		return
	var cur_scale: Vector3 = skel.get_bone_pose_scale(bone_idx)
	var clamped_f: float = clampf(squash_factor, 0.20, 1.0)
	if up_axis == 0:
		cur_scale.x *= clamped_f
	elif up_axis == 1:
		cur_scale.y *= clamped_f
	else:
		cur_scale.z *= clamped_f
	skel.set_bone_pose_scale(bone_idx, cur_scale)


func _apply_brow_vertical_offset(
	skel: Skeleton3D,
	bone_idx: int,
	head_up_skel: Vector3,
	offset_up: float
) -> void:
	if bone_idx < 0 or absf(offset_up) < 0.0002:
		return
	var par_idx: int = skel.get_bone_parent(bone_idx)
	if par_idx < 0:
		return
	var par_basis: Basis = skel.get_bone_global_pose(par_idx).basis.orthonormalized()
	var up_in_par: Vector3 = (par_basis.inverse() * head_up_skel).normalized()
	var cur_pos: Vector3 = skel.get_bone_pose_position(bone_idx)
	skel.set_bone_pose_position(bone_idx, cur_pos + up_in_par * offset_up)


# =============================================================================
# Step 7: Adaptive 2nd-Order Damped Spring Bone Physics
# =============================================================================
func _is_skirt_dampened_pose() -> bool:
	return (
		pose_mode.begins_with("sit_")
		or pose_mode == "sleep_bed"
		or pose_mode == "bed_pull_quilt"
		or pose_mode == "play_phone"
		or pose_mode == "sofa_drink_tea"
		or pose_mode == "desk_write"
		or pose_mode == "desk_drowse"
		or pose_mode == "stretch_wake"
		or pose_mode == "play_piano"
		or pose_mode == "groom_vanity"
		or _sit_blend > 0.25
		or _lie_blend > 0.25
	)


func has_hip_helpers() -> bool:
	return _idx_l_hip_helper >= 0 and _idx_r_hip_helper >= 0


func get_skirt_side_bone_count() -> int:
	var cnt: int = 0
	for sb: SpringBone in _spring_bones:
		if sb.is_skirt_garment and sb.is_skirt_side:
			cnt += 1
	return cnt


func get_wing_bone_count() -> int:
	var cnt: int = 0
	for sb: SpringBone in _spring_bones:
		if sb.is_wing:
			cnt += 1
	return cnt


func get_back_ribbon_bone_count() -> int:
	var cnt: int = 0
	for sb: SpringBone in _spring_bones:
		if sb.is_back_ribbon:
			cnt += 1
	return cnt


func has_frill_marked_as_skirt() -> bool:
	var skel: Skeleton3D = get_skeleton()
	if skel == null:
		return false
	for sb: SpringBone in _spring_bones:
		if sb.is_skirt_garment and skel.get_bone_name(sb.bone_idx).to_lower().contains("frill"):
			return true
	return false


func _update_and_apply_springs(
	skel: Skeleton3D,
	dt: float,
	chibi_basis: Basis,
	axis_x: Vector3,
	axis_z: Vector3
) -> void:
	if _spring_bones.is_empty():
		return

	var curr_head_w: Vector3 = (
		skel.global_transform * skel.get_bone_global_pose(_idx_head).origin
		if _idx_head >= 0
		else owner_chibi.global_position + Vector3(0.0, 0.65, 0.0)
	)
	var curr_pelvis_w: Vector3 = (
		skel.global_transform * skel.get_bone_global_pose(_idx_pelvis).origin
		if _idx_pelvis >= 0
		else owner_chibi.global_position + Vector3(0.0, 0.35, 0.0)
	)
	var curr_head_fwd_w: Vector3 = (
		((skel.global_transform * skel.get_bone_global_pose(_idx_head)).basis.orthonormalized() * _head_local_fwd).normalized()
		if _idx_head >= 0
		else chibi_basis.z
	)

	if not _springs_initialized:
		_prev_head_world = curr_head_w
		_prev_pelvis_world = curr_pelvis_w
		_prev_head_fwd_world = curr_head_fwd_w
		_springs_initialized = true
		return

	var head_disp: Vector3 = curr_head_w - _prev_head_world
	var pelvis_disp: Vector3 = curr_pelvis_w - _prev_pelvis_world
	var head_teleported: bool = (head_disp.length() > TELEPORT_THRESHOLD_M)
	var pelvis_teleported: bool = (pelvis_disp.length() > TELEPORT_THRESHOLD_M)

	var head_vel_local: Vector3 = Vector3.ZERO
	var head_yaw_rate: float = 0.0
	if not head_teleported:
		var hv_w: Vector3 = head_disp / dt
		if hv_w.length() > 4.5:
			hv_w = hv_w.normalized() * 4.5
		head_vel_local = chibi_basis.inverse() * hv_w
		# Measure horizontal turn rate so hair swings gracefully on head turns
		var cross_y: float = _prev_head_fwd_world.cross(curr_head_fwd_w).dot(chibi_basis.y)
		head_yaw_rate = clampf(cross_y / dt, -5.0, 5.0)

	var pelvis_vel_local: Vector3 = Vector3.ZERO
	if not pelvis_teleported:
		var pv_w: Vector3 = pelvis_disp / dt
		if pv_w.length() > 4.5:
			pv_w = pv_w.normalized() * 4.5
		pelvis_vel_local = chibi_basis.inverse() * pv_w

	_prev_head_world = curr_head_w
	_prev_pelvis_world = curr_pelvis_w
	_prev_head_fwd_world = curr_head_fwd_w

	# Freeze skirt inertia completely while lying flat; dampen to 0.15 in seated poses to prevent leg clipping
	var want_skirt_w: float = 0.0 if _lie_blend > 0.5 else (0.15 if _is_skirt_dampened_pose() else 1.0)
	_skirt_spring_weight = lerpf(_skirt_spring_weight, want_skirt_w, clampf(dt * 8.0, 0.0, 1.0))

	var substeps: int = 2 if dt > 0.022 else 1
	var sub_dt: float = dt / float(substeps)
	var idle_breeze_scale: float = 0.25 if (pose_mode == "sleep_bed" or pose_mode == "bed_pull_quilt") else 1.0

	for sb: SpringBone in _spring_bones:
		var group_teleported: bool = head_teleported if sb.is_head_group else pelvis_teleported
		if group_teleported:
			sb.velocity = Vector2.ZERO
			sb.angle = sb.angle * 0.25
			continue

		var v_loc: Vector3 = head_vel_local if sb.is_head_group else pelvis_vel_local
		var hang_sign: float = -1.0 if sb.is_upward else 1.0

		# Linear inertia: forward movement trails hanging strands backward (+axis_x), upward ahoge bends backward (-axis_x)
		var target_pitch: float = v_loc.z * sb.vel_gain * hang_sign
		# Lateral inertia: leftward (+X) movement trails hanging strands rightward (-axis_z)
		var target_roll: float = -v_loc.x * sb.vel_gain * hang_sign

		# Vertical bounce flare (hopping/walking bounce opens hair/skirt radially)
		var flare: float = clampf(-v_loc.y * sb.vel_gain * 0.55, -0.14, 0.14)
		target_pitch += -sb.radial_xz.y * flare * hang_sign
		target_roll += sb.radial_xz.x * flare * hang_sign

		# Head-turn angular swing for hair & tails
		if sb.is_head_group:
			target_roll += head_yaw_rate * 0.032 * hang_sign

		# Gentle living micro-breeze so ahoge & long hair never look frozen
		var breeze_amp: float = (0.026 if sb.is_upward else (0.008 if sb.is_front_bang else 0.015)) * idle_breeze_scale
		if sb.is_skirt_garment:
			breeze_amp = 0.006 * idle_breeze_scale
		target_pitch += sin(anim_time * 1.9 + sb.phase_offset) * breeze_amp
		target_roll += cos(anim_time * 1.45 + sb.phase_offset * 1.3) * breeze_amp * 0.85

		var target_vec: Vector2 = Vector2(
			clampf(target_pitch, -sb.max_angle_rad, sb.max_angle_rad),
			clampf(target_roll, -sb.max_angle_rad, sb.max_angle_rad)
		)

		for _s: int in range(substeps):
			var accel: Vector2 = (target_vec - sb.angle) * sb.stiffness - sb.velocity * sb.damping
			sb.velocity += accel * sub_dt
			sb.angle += sb.velocity * sub_dt

		sb.angle.x = clampf(sb.angle.x, -sb.max_angle_rad, sb.max_angle_rad)
		sb.angle.y = clampf(sb.angle.y, -sb.max_angle_rad, sb.max_angle_rad)

		var out_weight: float = 1.0
		if sb.is_skirt_garment:
			out_weight = _skirt_spring_weight
		elif sb.is_wing or sb.is_back_ribbon:
			if _lie_blend > 0.5:
				out_weight = 0.0
			elif _is_skirt_dampened_pose():
				out_weight = 0.20
		elif sb.is_pelvis_accessory and _is_skirt_dampened_pose():
			out_weight = 0.35

		var final_pitch: float = sb.angle.x * out_weight
		var final_roll: float = sb.angle.y * out_weight
		if absf(final_pitch) > 0.001:
			_apply_axis_delta(skel, sb.bone_idx, axis_x, final_pitch)
		if absf(final_roll) > 0.001:
			_apply_axis_delta(skel, sb.bone_idx, axis_z, final_roll)


# =============================================================================
# Step 8: Export Live World Coordinates & Rotation Utility
# =============================================================================
func _export_live_anchors(skel: Skeleton3D) -> void:
	if _idx_l_hand >= 0 and _idx_r_hand >= 0:
		_live_left_hand_local = skel.get_bone_global_pose(_idx_l_hand).origin
		_live_right_hand_local = skel.get_bone_global_pose(_idx_r_hand).origin
		live_left_hand_world = skel.global_transform * _live_left_hand_local
		live_right_hand_world = skel.global_transform * _live_right_hand_local
		live_mid_hands_world = (live_left_hand_world + live_right_hand_world) * 0.5
		has_live_hands = true
	else:
		has_live_hands = false

	if _idx_head >= 0:
		var head_gp: Transform3D = skel.get_bone_global_pose(_idx_head)
		_live_head_skel_origin = head_gp.origin
		live_head_world = skel.global_transform * head_gp.origin
		var head_world_basis: Basis = (skel.global_transform * head_gp).basis.orthonormalized()
		live_head_up_world = (head_world_basis * _head_local_up).normalized()
		has_live_head = true
	else:
		has_live_head = false

	_has_live_body = _idx_pelvis >= 0 and (_idx_neck >= 0 or _idx_head >= 0)
	if _has_live_body:
		_live_body_bottom = skel.get_bone_global_pose(_idx_pelvis).origin
		if _idx_l_calf >= 0 and _idx_r_calf >= 0:
			var knee_midpoint: Vector3 = (skel.get_bone_global_pose(_idx_l_calf).origin + skel.get_bone_global_pose(_idx_r_calf).origin) * 0.5
			_live_body_bottom = _live_body_bottom.lerp(knee_midpoint, 0.65)
		_live_body_top = skel.get_bone_global_pose(_idx_neck if _idx_neck >= 0 else _idx_head).origin


func get_synced_hand_positions() -> PackedVector3Array:
	var skel: Skeleton3D = get_skeleton()
	if not has_live_hands or not is_instance_valid(skel):
		return PackedVector3Array()
	return PackedVector3Array([skel.to_global(_live_left_hand_local), skel.to_global(_live_right_hand_local)])


func get_synced_body_segment() -> PackedVector3Array:
	var skel: Skeleton3D = get_skeleton()
	if not _has_live_body or not is_instance_valid(skel):
		return PackedVector3Array()
	return PackedVector3Array([skel.to_global(_live_body_bottom), skel.to_global(_live_body_top)])


func get_synced_head_world() -> Vector3:
	if has_live_head:
		var skel: Skeleton3D = get_skeleton()
		if skel != null and skel.is_inside_tree():
			return skel.global_transform * _live_head_skel_origin
	return live_head_world


func _slerp_bone_to_rest(skel: Skeleton3D, bone_idx: int, weight: float) -> void:
	if bone_idx < 0 or weight <= 0.005:
		return
	var w: float = clampf(weight, 0.0, 1.0)
	var cur_q: Quaternion = skel.get_bone_pose_rotation(bone_idx).normalized()
	var rest_q: Quaternion = skel.get_bone_rest(bone_idx).basis.orthonormalized().get_rotation_quaternion().normalized()
	skel.set_bone_pose_rotation(bone_idx, cur_q.slerp(rest_q, w).normalized())


func _neutralize_arm_to_down(
	skel: Skeleton3D,
	uarm_idx: int,
	farm_idx: int,
	axis_y: Vector3,
	weight: float,
	target_side_deg: float = 12.0
) -> void:
	if uarm_idx < 0 or farm_idx < 0 or weight <= 0.005:
		return
	var p_u: Vector3 = skel.get_bone_global_pose(uarm_idx).origin
	var p_f: Vector3 = skel.get_bone_global_pose(farm_idx).origin
	var vec: Vector3 = p_f - p_u
	if vec.length_squared() < 0.00001:
		return
	var dir: Vector3 = vec.normalized()
	var down_skel: Vector3 = -axis_y.normalized()
	var cur_angle: float = acos(clampf(dir.dot(down_skel), -1.0, 1.0))
	var target_rad: float = deg_to_rad(target_side_deg)
	if cur_angle <= target_rad:
		return
	var rot_axis: Vector3 = dir.cross(down_skel)
	if rot_axis.length_squared() < 0.00001:
		return
	_apply_axis_delta(skel, uarm_idx, rot_axis.normalized(), (cur_angle - target_rad) * clampf(weight, 0.0, 1.0))


func _apply_axis_delta(skel: Skeleton3D, bone_idx: int, axis_skel: Vector3, angle_rad: float) -> void:
	if bone_idx < 0 or absf(angle_rad) < 0.0005:
		return
	var gp: Transform3D = skel.get_bone_global_pose(bone_idx)
	var q_delta: Quaternion = Quaternion(axis_skel, angle_rad)
	var g_rot: Quaternion = gp.basis.orthonormalized().get_rotation_quaternion()
	var q_local_delta: Quaternion = g_rot.inverse() * q_delta * g_rot
	skel.set_bone_pose_rotation(bone_idx, (skel.get_bone_pose_rotation(bone_idx) * q_local_delta).normalized())
