class_name ChibiAgent
extends CharacterBody3D

signal arrived_at_target(furniture_id: String, action_name: String)
signal navigation_failed(furniture_id: String, action_name: String)
signal bubble_changed(text: String, emotion: String)

const DEFAULT_GLB_PATH := "res://assets/characters/ako_dress.glb"
const DEFAULT_BODY_HEIGHT := 1.04
const DEFAULT_MOVE_SPEED := 2.05
const ARRIVAL_DISTANCE := 0.20
const PICKUP_LIFT_HEIGHT := 0.28
const WORLD_COLLISION_MASK: int = 1
const RESIDENT_COLLISION_LAYER: int = 2
const PLACEMENT_COLLISION_MASK: int = WORLD_COLLISION_MASK | RESIDENT_COLLISION_LAYER | InteractableFurniture.MOVING_COLLISION_LAYER
const FLOOR_CLEARANCE: float = 0.025
const MAX_CARRY_HEIGHT: float = 2.20
const IDLE_FACE_PLAYER_DELAY := 1.2
const BED_SETTLE_DURATION := 0.38
const WALK_STRIDE_CYCLE_METERS: float = 0.62

const _EmoteEffectsType = preload("res://scripts/ChibiEmoteEffects.gd")
const _HandheldPropsLib = preload("res://scripts/HandheldPropsLibrary.gd")

# Multi-character configuration (assign before add_child() for custom characters)
var agent_id: String = "ako_dress"
var character_profile: ChibiProfile = null

# Core scene hierarchy & modular controllers
var model_pivot: Node3D
var visual_bob_root: Node3D
var model_instance: Node3D
var body_collider: CollisionShape3D
var nav_agent: NavigationAgent3D
var bubble_anchor: Marker3D
var foot_contact_shadow: MeshInstance3D
var anim_player: AnimationPlayer

var motion_rig: ChibiMotionRig = null
var face_ctrl: ChibiFaceController = null
var halo_ctrl: ChibiHaloController = null
var emote_fx: _EmoteEffectsType = null

# 3D interactive handheld props (tracked dynamically to live hands!)
var phone_prop: Node3D = null
var snack_prop: Node3D = null
var spoon_prop: Node3D = null
var pencil_prop: Node3D = null
var tea_mug_prop: Node3D = null
var book_prop: Node3D = null
var gamepad_prop: Node3D = null
var umbrella_prop: Node3D = null
var guitar_prop: Node3D = null
var paintbrush_prop: Node3D = null
var palette_prop: Node3D = null
var wrench_prop: Node3D = null
var basket_prop: Node3D = null
var _umbrella_active: bool = false
var _snack_hold_mode: String = "hidden"  # "hidden" | "both_hands" | "left_hand"

# Model metrics & discovered animations
var loaded_mesh_count: int = 0
var normalized_scale: float = 1.0
var idle_anim_name: String = ""
var walk_anim_name: String = ""
var react_anim_name: String = ""
var pickup_anim_name: String = ""
var cheer_anim_name: String = ""
var panic_anim_name: String = ""
var greet_anim_name: String = ""
var jump_anim_name: String = ""
var use_procedural_walk: bool = false
var _anim_variants: Dictionary = {}  # slot_key (String) -> Array[String]

# Runtime locomotion, interaction & friend-feedback state
var time_scale: float = 1.0
var current_stress: float = 24.0
var is_being_held: bool = false
@export var walk_pace_scale: float = 1.0
@export var choreography_pace_scale: float = 1.0

var _body_height: float = DEFAULT_BODY_HEIGHT
var _move_speed: float = DEFAULT_MOVE_SPEED
var _walk_speed_blend: float = 0.0
var _walk_cycle_time: float = 0.0
var _walk_cycle_phase: float = 0.0
var _walk_speed_norm: float = 0.0
var _walk_turn_bank: float = 0.0
var _walk_last_horiz_speed: float = 0.0
var _walk_rig_sync_active: bool = false
var _is_moving: bool = false
var _is_interacting: bool = false
var _is_transitioning: bool = false
var _is_exiting_furniture: bool = false
var _pending_exit_callback: Callable = Callable()
var _pending_arrival_callback: Callable = Callable()
var _is_on_furniture: bool = false
var _engaged_furniture: InteractableFurniture = null
var _engaged_slot_idx: int = -1
var _reserved_furniture: InteractableFurniture = null
var _exit_floor_pos: Vector3 = Vector3.ZERO
var _interaction_pose_mode: String = "stand"
var _current_action: String = "idle"
var _current_target_id: String = ""
var _face_target_pos: Vector3 = Vector3.ZERO
var _has_face_target: bool = false
var _fixed_interact_yaw: float = 0.0
var _use_fixed_interact_yaw: bool = false

var _nav_target_pos: Vector3 = Vector3.ZERO
var _raw_target_pos: Vector3 = Vector3.ZERO
var _last_path_points: PackedVector3Array = PackedVector3Array()
var _path_waypoint_idx: int = 0
var _nav_stall_time: float = 0.0
var _nav_detour: PackedVector3Array = PackedVector3Array()

var _hop_tween: Tween = null
var _interact_token: int = 0
var _oneshot_token: int = 0
var _is_playing_oneshot: bool = false

var _proc_time: float = 0.0
var _idle_stand_timer: float = 0.0
var _idle_wave_cooldown: float = 15.0
var _pat_bounce_timer: float = 0.0
var _bed_settle_elapsed: float = -1.0
var _bed_settle_offset_y: float = 0.0
var _bob_base_pos: Vector3 = Vector3.ZERO
var _drag_smooth_vel: Vector3 = Vector3.ZERO
var _last_safe_floor: Vector3 = Vector3.INF
var _floor_landing_active: bool = false
var _navigation_landing_pending: bool = false
var _route_after_landing: Callable
var _drop_completed: Callable
var _pose_body: StaticBody3D
var _pose_torso: CollisionShape3D
var _pose_head: CollisionShape3D
var _body_shadow_meshes: Array[MeshInstance3D] = []
var _body_shadow_orig_modes: Array[GeometryInstance3D.ShadowCastingSetting] = []
var _sleep_shadows_suppressed: bool = false

var _bubble_text: String = ""
var _emotion_name: String = "normal"
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	if character_profile == null:
		character_profile = ChibiProfile.create_ako_dress_default()
	if agent_id.strip_edges().is_empty():
		agent_id = character_profile.character_id

	name = "ChibiAgent_%s" % agent_id
	add_to_group("chibi_agents")

	_body_height = clampf(character_profile.target_body_height, 0.35, 2.50)
	_move_speed = clampf(character_profile.move_speed, 0.40, 6.00)
	_bubble_text = character_profile.greeting_bubble
	_emotion_name = "normal"
	_idle_wave_cooldown = _rng.randf_range(13.0, 22.0)

	_setup_model()
	_setup_collision()
	_setup_nav_agent()
	_setup_contact_shadow()
	_setup_held_props()
	_setup_bubble_anchor()


func _exit_tree() -> void:
	_interact_token += 1
	_oneshot_token += 1
	_is_interacting = false
	_pending_arrival_callback = Callable()
	_floor_landing_active = false
	_navigation_landing_pending = false
	_route_after_landing = Callable()
	_drop_completed = Callable()
	_release_reservation()
	release_furniture_if_any()
	if _hop_tween != null and _hop_tween.is_valid():
		_hop_tween.kill()
		_hop_tween = null


func _setup_collision() -> void:
	var h_scale: float = _body_height / 1.02
	collision_layer = RESIDENT_COLLISION_LAYER
	collision_mask = PLACEMENT_COLLISION_MASK
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	body_collider = CollisionShape3D.new()
	body_collider.name = "BodyCollider"
	var capsule: CapsuleShape3D = CapsuleShape3D.new()
	capsule.radius = 0.24 * h_scale
	var skeleton: Skeleton3D = _find_skeleton(model_instance) if model_instance != null else null
	if skeleton != null:
		var left: int = _find_bone_any(skeleton, ["Bip001 L UpperArm", "LeftUpperArm", "LeftArm", "J_Bip_L_UpperArm", "mixamorig:LeftArm"])
		var right: int = _find_bone_any(skeleton, ["Bip001 R UpperArm", "RightUpperArm", "RightArm", "J_Bip_R_UpperArm", "mixamorig:RightArm"])
		if left >= 0 and right >= 0:
			var span: Vector3 = skeleton.get_bone_global_rest(left).origin - skeleton.get_bone_global_rest(right).origin
			var shoulder_width: float = (skeleton.global_basis * span).length()
			capsule.radius = clampf(shoulder_width * 0.5 + 0.065 * h_scale, 0.23 * h_scale, 0.36 * h_scale)
	elif model_instance != null:
		var bounds: AABB = _compute_merged_aabb(true)
		var visual_width: float = maxf(bounds.size.x, bounds.size.z) * normalized_scale
		capsule.radius = clampf(visual_width * 0.45, 0.23 * h_scale, 0.36 * h_scale)
	capsule.height = 1.05 * h_scale
	body_collider.shape = capsule
	body_collider.position = Vector3(0.0, capsule.height * 0.5 + FLOOR_CLEARANCE, 0.0)
	add_child(body_collider)
	_pose_body = StaticBody3D.new()
	_pose_body.name = "FurniturePoseCollider"
	_pose_body.collision_layer = 0
	_pose_body.collision_mask = 0
	add_child(_pose_body)
	_pose_torso = CollisionShape3D.new()
	_pose_torso.shape = CapsuleShape3D.new()
	_pose_body.add_child(_pose_torso)
	_pose_head = CollisionShape3D.new()
	_pose_head.shape = SphereShape3D.new()
	_pose_body.add_child(_pose_head)


func _setup_nav_agent() -> void:
	nav_agent = NavigationAgent3D.new()
	nav_agent.name = "NavigationAgent3D"
	nav_agent.path_desired_distance = 0.18
	nav_agent.target_desired_distance = ARRIVAL_DISTANCE
	nav_agent.radius = get_body_collision_radius()
	nav_agent.height = maxf(_body_height * 1.08, 0.85)
	nav_agent.max_speed = _move_speed * 3.0
	add_child(nav_agent)


func _setup_model() -> void:
	visual_bob_root = Node3D.new()
	visual_bob_root.name = "VisualBobRoot"
	add_child(visual_bob_root)

	model_pivot = Node3D.new()
	model_pivot.name = "ModelPivot"
	visual_bob_root.add_child(model_pivot)

	var glb_path: String = character_profile.glb_path if character_profile != null else DEFAULT_GLB_PATH
	var inst: Node = null
	# The catalog holds self-contained glTF files. Read via Godot so the
	# same source works in the project and inside a signed export pack.
	var shelf:=get_node_or_null("/root/ResidentShelf") if is_inside_tree() else null
	if shelf!=null and shelf.raw_scenes.has(glb_path):
		inst=shelf.raw_scenes[glb_path].instantiate()
	elif glb_path.begins_with("res://assets/library/characters_all/"):
		var bytes := FileAccess.get_file_as_bytes(glb_path)
		if not bytes.is_empty():
			var document := GLTFDocument.new()
			var state := GLTFState.new()
			if document.append_from_buffer(bytes, glb_path.get_base_dir(), state) == OK:
				inst = document.generate_scene(state)
	elif ResourceLoader.exists(glb_path):
		var packed := load(glb_path) as PackedScene
		if packed != null:
			inst = packed.instantiate()
	if inst == null:
		push_error("Failed to load character GLB: %s" % glb_path)
		return
	if not (inst is Node3D):
		push_error("Character GLB root is not Node3D: %s" % glb_path)
		inst.free()
		return

	model_instance = inst as Node3D
	model_instance.name = "ChibiModel"
	model_pivot.add_child(model_instance)

	_strip_embedded_cameras_and_lights(model_instance)
	_hide_configured_meshes(model_instance)
	_setup_animations()
	_normalize_model_bounds()

	loaded_mesh_count = ToonMaterialHelper.apply_stylized_pbr_recursive(model_instance, true, true)
	_cache_body_shadow_meshes(model_instance)
	_setup_motion_rig()
	_setup_face_halo_and_fx()


func _cache_body_shadow_meshes(root: Node) -> void:
	_body_shadow_meshes.clear()
	_body_shadow_orig_modes.clear()
	_sleep_shadows_suppressed = false
	if root == null:
		return
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D:
			var mi: MeshInstance3D = node as MeshInstance3D
			var lower: String = mi.name.to_lower()
			if not lower.contains("halo") and not lower.contains("mouth") and mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				_body_shadow_meshes.append(mi)
				_body_shadow_orig_modes.append(mi.cast_shadow)
		for child: Node in node.get_children():
			stack.append(child)


func _set_sleep_body_shadows_suppressed(suppressed: bool) -> void:
	if _sleep_shadows_suppressed == suppressed:
		return
	_sleep_shadows_suppressed = suppressed
	for idx: int in range(_body_shadow_meshes.size()):
		var mi: MeshInstance3D = _body_shadow_meshes[idx]
		if mi != null and is_instance_valid(mi):
			mi.cast_shadow = (
				GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				if suppressed
				else _body_shadow_orig_modes[idx]
			)


func _setup_motion_rig() -> void:
	var skel: Skeleton3D = _find_skeleton(model_instance)
	if skel == null:
		return
	motion_rig = ChibiMotionRig.new()
	motion_rig.name = "ChibiMotionRig"
	motion_rig.owner_chibi = self
	motion_rig.emotion_state = _emotion_name
	skel.add_child(motion_rig)


func _setup_face_halo_and_fx() -> void:
	face_ctrl = ChibiFaceController.new()
	face_ctrl.name = "ChibiFaceController"
	add_child(face_ctrl)
	face_ctrl.setup(model_instance)
	face_ctrl.set_emotion_mouth(_emotion_name)

	halo_ctrl = ChibiHaloController.new()
	halo_ctrl.name = "ChibiHaloController"
	add_child(halo_ctrl)
	var allow_halo: bool = character_profile.has_halo if character_profile != null else true
	halo_ctrl.setup(model_instance, motion_rig, allow_halo)

	emote_fx = _EmoteEffectsType.new()
	emote_fx.name = "ChibiEmoteEffects"
	add_child(emote_fx)
	emote_fx.set_anchor_local(Vector3(0.24, 0.98, 0.06))


func _find_skeleton(root: Node) -> Skeleton3D:
	if root == null:
		return null
	var best_skel: Skeleton3D = null
	var best_score: int = -1
	var pelvis_aliases: PackedStringArray = PackedStringArray(["Bip001 Pelvis", "Bip001 Pelvis_2", "Pelvis", "Hips", "J_Bip_C_Hips"])
	var head_aliases: PackedStringArray = PackedStringArray(["Bip001 Head", "Bip001 Head_2", "Head", "J_Bip_C_Head"])
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Skeleton3D:
			var sk: Skeleton3D = n as Skeleton3D
			var score: int = sk.get_bone_count()
			if _find_bone_any(sk, pelvis_aliases) >= 0:
				score += 10000
			if _find_bone_any(sk, head_aliases) >= 0:
				score += 10000
			if score > best_score:
				best_score = score
				best_skel = sk
		for c: Node in n.get_children():
			stack.append(c)
	return best_skel


func _setup_contact_shadow() -> void:
	foot_contact_shadow = MeshInstance3D.new()
	foot_contact_shadow.name = "FootContactAO"
	var quad: PlaneMesh = PlaneMesh.new()
	quad.size = Vector2(0.38, 0.38)
	foot_contact_shadow.mesh = quad
	foot_contact_shadow.position = Vector3(0.0, 0.014, 0.0)
	foot_contact_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = _create_soft_radial_shadow_tex()
	mat.albedo_color = Color(0.16, 0.14, 0.20, 0.24)
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	foot_contact_shadow.material_override = mat
	add_child(foot_contact_shadow)


func _setup_held_props() -> void:
	phone_prop = _HandheldPropsLib.create_phone_prop()
	add_child(phone_prop)

	snack_prop = _HandheldPropsLib.create_snack_pudding_prop()
	add_child(snack_prop)

	spoon_prop = _HandheldPropsLib.create_silver_spoon_prop()
	add_child(spoon_prop)

	pencil_prop = _HandheldPropsLib.create_study_pencil_prop()
	add_child(pencil_prop)

	tea_mug_prop = _HandheldPropsLib.create_tea_mug_prop()
	add_child(tea_mug_prop)

	book_prop = _HandheldPropsLib.create_open_book_prop()
	add_child(book_prop)

	gamepad_prop = _HandheldPropsLib.create_gamepad_prop()
	add_child(gamepad_prop)

	var profile_accent: Color = (
		character_profile.accent_color
		if character_profile != null
		else Color("#7EC4F8")
	)
	umbrella_prop = _HandheldPropsLib.create_umbrella_prop(profile_accent)
	add_child(umbrella_prop)

	var guitar_tint: Color = Color("#7A4988")
	if character_profile != null and not character_profile.character_id.begins_with("kazusa"):
		guitar_tint = profile_accent.lerp(Color("#7A4988"), 0.35)
	guitar_prop = _HandheldPropsLib.create_guitar_prop(guitar_tint)
	add_child(guitar_prop)

	paintbrush_prop = _HandheldPropsLib.create_paintbrush_prop()
	add_child(paintbrush_prop)

	palette_prop = _HandheldPropsLib.create_paint_palette_prop()
	add_child(palette_prop)

	wrench_prop = _HandheldPropsLib.create_wrench_prop()
	add_child(wrench_prop)

	basket_prop = _HandheldPropsLib.create_shopping_basket_prop()
	add_child(basket_prop)


func _create_soft_radial_shadow_tex() -> ImageTexture:
	var s: int = 64
	var img: Image = Image.create(s, s, false, Image.FORMAT_RGBA8)
	var half: float = float(s - 1) * 0.5
	for y: int in range(s):
		for x: int in range(s):
			var dx: float = (float(x) - half) / half
			var dy: float = (float(y) - half) / half
			var d: float = sqrt(dx * dx + dy * dy)
			var a: float = clampf(1.0 - d, 0.0, 1.0)
			a = a * a * (3.0 - 2.0 * a)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)


func _setup_bubble_anchor() -> void:
	bubble_anchor = Marker3D.new()
	bubble_anchor.name = "BubbleAnchor"
	bubble_anchor.position = Vector3(0.0, _body_height * 1.28, 0.0)
	add_child(bubble_anchor)


func get_bubble_anchor_world_pos() -> Vector3:
	if bubble_anchor != null and bubble_anchor.is_inside_tree():
		return bubble_anchor.global_position
	return global_position + Vector3(0.0, _body_height * 1.28, 0.0)


func _strip_embedded_cameras_and_lights(root: Node) -> void:
	var to_remove: Array[Node] = []
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is Camera3D or node is Light3D:
			to_remove.append(node)
			continue
		for child: Node in node.get_children():
			stack.append(child)
	for node: Node in to_remove:
		if node.get_parent() != null:
			node.get_parent().remove_child(node)
		node.queue_free()


func _hide_configured_meshes(root: Node) -> void:
	var keywords: PackedStringArray = (
		character_profile.hidden_mesh_keywords
		if character_profile != null and not character_profile.hidden_mesh_keywords.is_empty()
		else ChibiProfile.DEFAULT_HIDDEN_MESH_KEYWORDS
	)
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D:
			var lower: String = node.name.to_lower()
			for kw: String in keywords:
				var kw_clean: String = kw.strip_edges().to_lower()
				if not kw_clean.is_empty() and lower.contains(kw_clean):
					(node as MeshInstance3D).visible = false
					break
		for child: Node in node.get_children():
			stack.append(child)


func _normalize_model_bounds() -> void:
	model_pivot.scale = Vector3.ONE
	model_pivot.position = Vector3.ZERO

	var skel: Skeleton3D = _find_skeleton(model_instance)
	if anim_player != null and not idle_anim_name.is_empty():
		anim_player.play(idle_anim_name)
		anim_player.advance(0.05)

	if skel != null:
		skel.force_update_all_bone_transforms()
		var inv_bob: Transform3D = visual_bob_root.global_transform.affine_inverse()
		var b_pel: int = _find_bone_any(skel, ["Bip001 Pelvis", "Bip001 Pelvis_2", "Hips", "J_Bip_C_Hips", "mixamorig:Hips", "Pelvis"])
		var b_head: int = _find_bone_any(skel, ["Bip001 Head", "Bip001 Head_2", "Head", "J_Bip_C_Head", "mixamorig:Head"])
		var b_lf: int = _find_bone_any(skel, ["Bip001 L Foot", "Bip001 L Foot_2", "LeftFoot", "J_Bip_L_Foot", "mixamorig:LeftFoot", "L_Foot"])
		var b_rf: int = _find_bone_any(skel, ["Bip001 R Foot", "Bip001 R Foot_2", "RightFoot", "J_Bip_R_Foot", "mixamorig:RightFoot", "R_Foot"])
		if b_pel >= 0 and b_head >= 0 and b_lf >= 0 and b_rf >= 0:
			var head_p: Vector3 = inv_bob * (skel.global_transform * skel.get_bone_global_pose(b_head).origin)
			var lf_p: Vector3 = inv_bob * (skel.global_transform * skel.get_bone_global_pose(b_lf).origin)
			var rf_p: Vector3 = inv_bob * (skel.global_transform * skel.get_bone_global_pose(b_rf).origin)
			var foot_mid: Vector3 = (lf_p + rf_p) * 0.5
			var body_vec: Vector3 = head_p - foot_mid
			var body_len: float = body_vec.length()

			# Guard 1: Fix Z-up / sideways-exported GLBs (e.g. Rana.glb lying along -Z in both idle & walk)
			if body_len > 0.25 and absf(body_vec.z) > absf(body_vec.y) * 2.5:
				var also_horiz_walk: bool = true
				if anim_player != null and not walk_anim_name.is_empty():
					anim_player.play(walk_anim_name)
					anim_player.advance(0.05)
					skel.force_update_all_bone_transforms()
					var wh: Vector3 = inv_bob * (skel.global_transform * skel.get_bone_global_pose(b_head).origin)
					var wf: Vector3 = (inv_bob * (skel.global_transform * skel.get_bone_global_pose(b_lf).origin) + inv_bob * (skel.global_transform * skel.get_bone_global_pose(b_rf).origin)) * 0.5
					var wv: Vector3 = wh - wf
					also_horiz_walk = absf(wv.z) > absf(wv.y) * 2.0
					if not idle_anim_name.is_empty():
						anim_player.play(idle_anim_name)
						anim_player.advance(0.05)
						skel.force_update_all_bone_transforms()
				if also_horiz_walk:
					model_instance.rotation.x += PI * 0.5 if body_vec.z < 0.0 else -PI * 0.5
					skel.force_update_all_bone_transforms()
					head_p = inv_bob * (skel.global_transform * skel.get_bone_global_pose(b_head).origin)
					lf_p = inv_bob * (skel.global_transform * skel.get_bone_global_pose(b_lf).origin)
					rf_p = inv_bob * (skel.global_transform * skel.get_bone_global_pose(b_rf).origin)
					foot_mid = (lf_p + rf_p) * 0.5
					body_vec = head_p - foot_mid
					body_len = body_vec.length()

			var ankle_y: float = minf(lf_p.y, rf_p.y)
			var head_span: float = head_p.y - ankle_y

			# Guard 2: If Cafe_Idle is crouched/hiding (e.g. Yuzu Maid), measure standing height from Walk / Formation_Idle
			if anim_player != null and (head_span < 0.38 or (body_len > 0.15 and head_span / body_len < 0.72)):
				var ref_clips: Array[String] = []
				if not walk_anim_name.is_empty():
					ref_clips.append(walk_anim_name)
				for cand: String in ["Formation_Idle", "ST_Idle", "Cafe_Walk"]:
					if anim_player.has_animation(cand) and not ref_clips.has(cand):
						ref_clips.append(cand)
				for rclip: String in ref_clips:
					anim_player.play(rclip)
					anim_player.advance(0.05)
					skel.force_update_all_bone_transforms()
					var rh: Vector3 = inv_bob * (skel.global_transform * skel.get_bone_global_pose(b_head).origin)
					var rl: Vector3 = inv_bob * (skel.global_transform * skel.get_bone_global_pose(b_lf).origin)
					var rr: Vector3 = inv_bob * (skel.global_transform * skel.get_bone_global_pose(b_rf).origin)
					var rspan: float = rh.y - minf(rl.y, rr.y)
					if rspan > head_span:
						head_span = rspan
				if not idle_anim_name.is_empty():
					anim_player.play(idle_anim_name)
					anim_player.advance(0.05)
					skel.force_update_all_bone_transforms()

			head_span = maxf(head_span, 0.1)
			var est_body_h: float = head_span * 1.68
			normalized_scale = _body_height / est_body_h
			model_pivot.scale = Vector3.ONE * normalized_scale

			skel.force_update_all_bone_transforms()
			var pel_s: Vector3 = inv_bob * (skel.global_transform * skel.get_bone_global_pose(b_pel).origin)
			var lf_s: Vector3 = inv_bob * (skel.global_transform * skel.get_bone_global_pose(b_lf).origin)
			var rf_s: Vector3 = inv_bob * (skel.global_transform * skel.get_bone_global_pose(b_rf).origin)
			var sole_y: float = minf(lf_s.y, rf_s.y) - 0.045 * normalized_scale
			model_pivot.position = Vector3(-pel_s.x, -sole_y, -pel_s.z)
			return

	var full_aabb: AABB = _compute_merged_aabb(true)
	if full_aabb.size.y <= 0.001:
		full_aabb = _compute_merged_aabb(false)
	if full_aabb.size.y > 0.001:
		normalized_scale = _body_height / full_aabb.size.y
	else:
		normalized_scale = 1.0
	model_pivot.scale = Vector3.ONE * normalized_scale
	var center_x: float = full_aabb.position.x + full_aabb.size.x * 0.5
	var center_z: float = full_aabb.position.z + full_aabb.size.z * 0.5
	model_pivot.position = Vector3(-center_x, -full_aabb.position.y, -center_z) * normalized_scale


func _find_bone_any(skel: Skeleton3D, aliases: PackedStringArray) -> int:
	for alias: String in aliases:
		var idx: int = skel.find_bone(alias)
		if idx >= 0:
			return idx
	return -1


func _compute_merged_aabb(body_only: bool) -> AABB:
	var merged: AABB = AABB()
	var has_bounds: bool = false
	var stack: Array[Node] = [model_instance]
	var inv_pivot: Transform3D = model_pivot.global_transform.affine_inverse()

	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D:
			var mi: MeshInstance3D = node as MeshInstance3D
			var lower: String = mi.name.to_lower()
			var skip_acc: bool = body_only and (
				lower.contains("halo")
				or lower.contains("weapon")
				or lower.contains("paperboard")
				or lower.contains("skillprop")
				or lower.contains("sheetmusic")
			)
			if mi.is_visible_in_tree() and not skip_acc and mi.mesh != null:
				var local_aabb: AABB = mi.get_aabb()
				if local_aabb.size.length() > 0.0001:
					var rel_xf: Transform3D = inv_pivot * mi.global_transform
					var world_aabb: AABB = _transform_aabb(local_aabb, rel_xf)
					if not has_bounds:
						merged = world_aabb
						has_bounds = true
					else:
						merged = merged.merge(world_aabb)
		for child: Node in node.get_children():
			stack.append(child)
	return merged if has_bounds else AABB()


func _transform_aabb(aabb: AABB, xf: Transform3D) -> AABB:
	var corners: Array[Vector3] = [
		aabb.position,
		aabb.position + Vector3(aabb.size.x, 0, 0),
		aabb.position + Vector3(0, aabb.size.y, 0),
		aabb.position + Vector3(0, 0, aabb.size.z),
		aabb.position + Vector3(aabb.size.x, aabb.size.y, 0),
		aabb.position + Vector3(aabb.size.x, 0, aabb.size.z),
		aabb.position + Vector3(0, aabb.size.y, aabb.size.z),
		aabb.position + aabb.size,
	]
	var out: AABB = AABB(xf * corners[0], Vector3.ZERO)
	for i: int in range(1, corners.size()):
		out = out.expand(xf * corners[i])
	return out


# =============================================================================
# 36-Clip Native Skeletal Animation Discovery (with _Random variants & safe fallback)
# =============================================================================
func _setup_animations() -> void:
	_anim_variants.clear()
	anim_player = _find_animation_player(model_instance)
	if anim_player == null:
		use_procedural_walk = true
		return

	var raw_list: PackedStringArray = anim_player.get_animation_list()
	var clean_list: Array[String] = []
	for anim_name: String in raw_list:
		var s: String = String(anim_name)
		if s.contains("|"):
			continue
		clean_list.append(s)

	idle_anim_name = _match_animation(
		clean_list,
		["cafe_idle", "normal_idle", "stand_idle", "formation_idle", "idle", "stand", "cafe", "normal"],
		["attack", "death", "dying", "reload", "callsign", "panic", "retreat", "end", "start", "pickup", "reaction"]
	)
	walk_anim_name = _match_animation(
		clean_list,
		["cafe_walk", "walk", "move_ing", "move", "run"],
		["end", "callsign", "jump", "attack", "death"]
	)
	react_anim_name = _match_animation(
		clean_list,
		["cafe_reaction", "rearrange_reaction", "reaction"],
		["death", "attack"]
	)
	pickup_anim_name = _match_animation(
		clean_list,
		["formation_pickup", "pickup"],
		["death", "attack"]
	)
	cheer_anim_name = _match_animation(
		clean_list,
		["victory_start", "victory_end", "victory"],
		["death", "attack"]
	)
	panic_anim_name = _match_animation(
		clean_list,
		["vital_panic", "panic"],
		["death", "dying"]
	)
	greet_anim_name = _match_animation(
		clean_list,
		["normal_callsign", "move_callsign", "callsign"],
		["death", "attack"]
	)
	jump_anim_name = _match_animation(
		clean_list,
		["move_jump", "jump"],
		["death", "attack"]
	)

	_anim_variants["idle"] = _collect_variants(clean_list, idle_anim_name, ["cafe_idle"])
	_anim_variants["walk"] = _collect_variants(clean_list, walk_anim_name, ["cafe_walk"])
	_anim_variants["react"] = _collect_variants(clean_list, react_anim_name, ["cafe_reaction", "rearrange_reaction"])
	_anim_variants["pickup"] = _collect_variants(clean_list, pickup_anim_name, ["formation_pickup"])
	_anim_variants["cheer"] = _collect_variants(clean_list, cheer_anim_name, ["victory_start", "victory_start_random"])
	_anim_variants["panic"] = _collect_variants(clean_list, panic_anim_name, ["vital_panic"])
	_anim_variants["greet"] = _collect_variants(clean_list, greet_anim_name, ["normal_callsign", "normal_callsign_random", "move_callsign"])
	_anim_variants["jump"] = _collect_variants(clean_list, jump_anim_name, ["move_jump"])

	# Set linear loop on looping slots; non-loop on expressive one-shots
	for loop_slot: String in ["idle", "walk", "pickup"]:
		var list_l: Array = _anim_variants.get(loop_slot, [])
		for clip_v: Variant in list_l:
			var clip: String = String(clip_v)
			var anim: Animation = anim_player.get_animation(clip)
			if anim != null:
				anim.loop_mode = Animation.LOOP_LINEAR

	for oneshot_slot: String in ["react", "cheer", "panic", "greet", "jump"]:
		var list_o: Array = _anim_variants.get(oneshot_slot, [])
		for clip_v: Variant in list_o:
			var clip: String = String(clip_v)
			var anim: Animation = anim_player.get_animation(clip)
			if anim != null:
				anim.loop_mode = Animation.LOOP_NONE

	use_procedural_walk = walk_anim_name.is_empty()
	_play_idle_anim()


func _collect_variants(clean_list: Array[String], primary: String, extra_prefixes: Array[String]) -> Array[String]:
	var out: Array[String] = []
	if not primary.is_empty():
		out.append(primary)
		var base_low: String = primary.to_lower()
		for candidate: String in clean_list:
			var low: String = candidate.to_lower()
			if not out.has(candidate) and (low == base_low + "_random" or low.begins_with(base_low + "_random")):
				out.append(candidate)
	for pref: String in extra_prefixes:
		for candidate: String in clean_list:
			var low: String = candidate.to_lower()
			if not out.has(candidate) and (low == pref or low.begins_with(pref + "_random")):
				out.append(candidate)
	return out


func _find_animation_player(root: Node) -> AnimationPlayer:
	if root == null:
		return null
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is AnimationPlayer:
			return node as AnimationPlayer
		for child: Node in node.get_children():
			stack.append(child)
	return null


func _match_animation(
	anim_list: Array[String],
	keywords: Array[String],
	exclude_keywords: Array[String]
) -> String:
	# Pass 1: exact (case-insensitive) match so base clips beat _Random variants as primary
	for kw: String in keywords:
		for anim_name: String in anim_list:
			var lower: String = anim_name.to_lower()
			if _contains_any(lower, exclude_keywords):
				continue
			if lower == kw:
				return anim_name
	# Pass 2: fuzzy substring match (includes _Random variants if base absent)
	for kw: String in keywords:
		for anim_name: String in anim_list:
			var lower: String = anim_name.to_lower()
			if _contains_any(lower, exclude_keywords):
				continue
			if lower.contains(kw):
				return anim_name
	return ""


func _contains_any(text: String, keywords: Array[String]) -> bool:
	for ex: String in keywords:
		if text.contains(ex):
			return true
	return false


func _pick_variant_clip(slot_name: String) -> String:
	var raw_arr: Variant = _anim_variants.get(slot_name, [])
	if raw_arr is Array:
		var arr: Array = raw_arr as Array
		if not arr.is_empty():
			return String(arr[_rng.randi_range(0, arr.size() - 1)])
	return ""


func play_oneshot_anim(
	slot_name: String,
	fallback_slot: String = "",
	clip_driven_mouth: bool = false,
	on_finished: Callable = Callable()
) -> bool:
	if anim_player == null:
		if on_finished.is_valid():
			on_finished.call()
		return false

	var clip: String = _pick_variant_clip(slot_name)
	if clip.is_empty() and not fallback_slot.is_empty():
		clip = _pick_variant_clip(fallback_slot)
	if clip.is_empty():
		if on_finished.is_valid():
			on_finished.call()
		return false

	var anim_res: Animation = anim_player.get_animation(clip)
	var clip_len: float = anim_res.length if anim_res != null else 1.0
	var spd: float = clampf(maxf(1.0, time_scale * 0.72), 0.9, 1.8)

	_oneshot_token += 1
	var my_oneshot: int = _oneshot_token
	_is_playing_oneshot = true

	if face_ctrl != null:
		face_ctrl.set_clip_driven(clip_driven_mouth)

	anim_player.play(clip, 0.14)
	anim_player.speed_scale = spd

	var wait_sec: float = clampf(clip_len / spd, 0.25, 3.6)
	if is_inside_tree():
		var t: SceneTreeTimer = get_tree().create_timer(wait_sec)
		t.timeout.connect(func() -> void:
			if _oneshot_token != my_oneshot:
				return
			_is_playing_oneshot = false
			if face_ctrl != null:
				face_ctrl.set_clip_driven(false)
			if not _is_moving and not is_being_held:
				_play_idle_anim()
			if on_finished.is_valid():
				on_finished.call()
		)
	else:
		_is_playing_oneshot = false
		if face_ctrl != null:
			face_ctrl.set_clip_driven(false)
		if on_finished.is_valid():
			on_finished.call()

	return true


# =============================================================================
# Emotion, Speech Bubble & 3D Mouth Engine Sync
# =============================================================================
func set_bubble(text: String, emotion: String = "") -> void:
	var prev_clean: String = _bubble_text.strip_edges()
	var next_clean: String = text.strip_edges()
	var text_changed: bool = (next_clean != prev_clean)

	if not emotion.is_empty():
		_emotion_name = emotion.strip_edges().to_lower()
		if motion_rig != null:
			motion_rig.emotion_state = _emotion_name
		if face_ctrl != null:
			face_ctrl.set_emotion_mouth(_emotion_name)

	_bubble_text = text

	# Trigger real-time 3D syllable lip-sync whenever spoken text changes
	if text_changed and not next_clean.is_empty() and face_ctrl != null:
		face_ctrl.speak_for_text(next_clean, _emotion_name)

	bubble_changed.emit(_bubble_text, _emotion_name)


func set_emotion(emotion: String) -> void:
	var normalized: String = emotion.strip_edges().to_lower()
	if normalized.is_empty():
		normalized = "normal"

	var changed: bool = (normalized != _emotion_name)
	_emotion_name = normalized

	if motion_rig != null:
		motion_rig.emotion_state = _emotion_name
	if face_ctrl != null:
		face_ctrl.set_emotion_mouth(_emotion_name)

	if changed:
		bubble_changed.emit(_bubble_text, _emotion_name)


func get_bubble_text() -> String:
	return _bubble_text


func get_emotion_name() -> String:
	return _emotion_name


static func emotion_to_kaomoji(emotion: String) -> String:
	match emotion.to_lower():
		"happy":
			return "(≧▽≦)"
		"shy":
			return "(//▽//)"
		"surprised":
			return "(ﾟДﾟ!)"
		"panic":
			return "(；ﾟДﾟ)"
		"focused":
			return "(・`ω´・)"
		"tired":
			return "(´-ω-`)"
		"angry":
			return "(｀へ´)"
		"lazy":
			return "(˘ω˘)zzZ"
		"thinking":
			return "(・_・?)"
		_:
			return "(・ω・)"


func is_engaged_on_furniture() -> bool:
	return _is_on_furniture or is_transitioning()


func is_exiting_furniture() -> bool:
	return _is_exiting_furniture


func is_transitioning() -> bool:
	return _is_transitioning or _is_exiting_furniture or _floor_landing_active


func get_engaged_furniture() -> InteractableFurniture:
	return _engaged_furniture


func get_body_collision_radius() -> float:
	var capsule: CapsuleShape3D = body_collider.shape as CapsuleShape3D if body_collider != null else null
	return capsule.radius if capsule != null else 0.24 * _body_height / 1.02


func get_body_height() -> float:
	return _body_height


func release_furniture_if_any() -> void:
	if _is_exiting_furniture:
		_interact_token += 1
		_is_exiting_furniture = false
		_pending_exit_callback = Callable()
		_pending_arrival_callback = Callable()
		if _hop_tween != null and _hop_tween.is_valid():
			_hop_tween.kill()
			_hop_tween = null
		_is_transitioning = false
	if _engaged_furniture != null and is_instance_valid(_engaged_furniture):
		_engaged_furniture.release_slot(agent_id)
		_engaged_furniture.end_interaction_effect()
	_engaged_furniture = null
	_engaged_slot_idx = -1
	_is_on_furniture = false
	if motion_rig != null:
		motion_rig.seat_surface = null


func _release_reservation() -> void:
	if is_instance_valid(_reserved_furniture):
		_reserved_furniture.release_slot(agent_id)
	_reserved_furniture = null


# =============================================================================
# Friend-Like Gaze, Adaptive Hit Volumes, Pat / Poke & Gentle Pickup API
# =============================================================================
func update_friend_gaze(world_pos: Vector3, weight: float = 0.80) -> void:
	if motion_rig == null:
		return
	if (
		is_being_held
		or _is_transitioning
		or _interaction_pose_mode == "sleep_bed"
		or _interaction_pose_mode == "bed_pull_quilt"
		or _interaction_pose_mode == "bed_peel_quilt"
		or _interaction_pose_mode == "desk_drowse"
	):
		motion_rig.clear_look_target()
		return
	motion_rig.set_look_target(world_pos, weight)


func clear_friend_gaze() -> void:
	if motion_rig != null:
		motion_rig.clear_look_target()


func get_head_hit_sphere() -> Dictionary:
	var h_scale: float = _body_height / 1.02
	var radius: float = 0.24 * h_scale
	var center: Vector3
	if motion_rig != null and motion_rig.has_live_head:
		var up_dir: Vector3 = motion_rig.live_head_up_world
		if up_dir.length_squared() < 0.25:
			up_dir = Vector3.UP
		center = motion_rig.get_synced_head_world() + up_dir.normalized() * (0.08 * h_scale)
	elif visual_bob_root != null and visual_bob_root.is_inside_tree():
		center = visual_bob_root.to_global(Vector3(0.0, 0.78 * _body_height, 0.0))
	else:
		center = global_position + Vector3(0.0, 0.78 * _body_height, 0.0)
	return {
		"center": center,
		"radius": radius,
	}


func get_body_hit_aabb_or_capsule() -> Dictionary:
	var h_scale: float = _body_height / 1.02
	var radius: float = maxf(0.22 * h_scale, get_body_collision_radius())
	var p0: Vector3
	var p1: Vector3
	var pose_segment: PackedVector3Array = motion_rig.get_synced_body_segment() if motion_rig != null else PackedVector3Array()
	if pose_segment.size() == 2:
		p0 = pose_segment[0]
		p1 = pose_segment[1]
	elif visual_bob_root != null and visual_bob_root.is_inside_tree():
		p0 = visual_bob_root.to_global(Vector3(0.0, 0.14 * _body_height, 0.0))
		p1 = visual_bob_root.to_global(Vector3(0.0, 0.96 * _body_height, 0.0))
	else:
		p0 = global_position + Vector3(0.0, 0.14 * _body_height, 0.0)
		p1 = global_position + Vector3(0.0, 0.96 * _body_height, 0.0)

	var head_info: Dictionary = get_head_hit_sphere()
	var head_c: Vector3 = head_info["center"] as Vector3
	var head_r: float = float(head_info["radius"])
	var min_pt: Vector3 = Vector3(
		minf(minf(p0.x, p1.x) - radius, head_c.x - head_r),
		minf(minf(p0.y, p1.y) - radius, head_c.y - head_r),
		minf(minf(p0.z, p1.z) - radius, head_c.z - head_r)
	)
	var max_pt: Vector3 = Vector3(
		maxf(maxf(p0.x, p1.x) + radius, head_c.x + head_r),
		maxf(maxf(p0.y, p1.y) + radius, head_c.y + head_r),
		maxf(maxf(p0.z, p1.z) + radius, head_c.z + head_r)
	)
	return {
		"p0": p0,
		"p1": p1,
		"radius": radius,
		"aabb": AABB(min_pt, max_pt - min_pt),
	}


func on_head_patted(consecutive_count: int = 1) -> Dictionary:
	if is_being_held:
		return {"is_shy": false, "line": ""}

	var is_shy: bool = (consecutive_count >= 3)
	_pat_bounce_timer = 0.36

	if halo_ctrl != null:
		halo_ctrl.pulse_happy()
	if emote_fx != null:
		emote_fx.play_burst("pat_hearts")
		emote_fx.show_emote("shy" if is_shy else "heart", 2.0 if is_shy else 1.8)

	# Keep sleeping pose calm without standing up if patted in bed.
	# Disable clip-driven mouth on shy (>=3 pats) so the shy mouth card (Mouth_205) stays crisp!
	if _interaction_pose_mode != "sleep_bed" and _interaction_pose_mode != "bed_pull_quilt" and not _is_moving and not _is_transitioning:
		play_oneshot_anim("react", "greet", not is_shy)

	var line_pool: PackedStringArray = (
		character_profile.shy_lines if is_shy else character_profile.pat_lines
	)
	var line: String = _pick_distinct_line(line_pool, "唔……再摸头的话可要害羞了哦。")
	var emo: String = "shy" if is_shy else "happy"
	set_emotion(emo)
	set_bubble(line, emo)
	return {
		"is_shy": is_shy,
		"line": line,
	}


func on_body_poked(stress_override: float = -1.0) -> Dictionary:
	if is_being_held:
		return {"panicked": false, "line": ""}

	var eff_stress: float = stress_override if stress_override >= 0.0 else current_stress
	var is_high_stress: bool = (eff_stress >= 68.0)
	_pat_bounce_timer = 0.28

	if emote_fx != null:
		emote_fx.play_burst("tap_stars")

	if is_high_stress:
		if emote_fx != null:
			emote_fx.show_emote("sweat", 2.0)
		if _interaction_pose_mode != "sleep_bed" and _interaction_pose_mode != "bed_pull_quilt" and not _is_moving and not _is_transitioning:
			play_oneshot_anim("panic", "react", false)
		var panic_line: String = _pick_distinct_line(
			character_profile.poke_lines,
			"呀！现在日程压力好大，先别突然戳我啦……"
		)
		set_emotion("panic")
		set_bubble(panic_line, "panic")
		return {
			"panicked": true,
			"line": panic_line,
		}

	if emote_fx != null:
		emote_fx.show_emote("question" if _rng.randf() < 0.35 else "twinkle", 1.7)
	if _interaction_pose_mode != "sleep_bed" and _interaction_pose_mode != "bed_pull_quilt" and not _is_moving and not _is_transitioning:
		var use_greet: bool = (_rng.randf() < 0.40 and not greet_anim_name.is_empty())
		play_oneshot_anim("greet" if use_greet else "react", "react", not use_greet)

	var poke_line: String = _pick_distinct_line(character_profile.poke_lines, "呀！干嘛突然戳我呀~")
	var emo: String = "surprised" if _rng.randf() < 0.35 else "happy"
	set_emotion(emo)
	set_bubble(poke_line, emo)
	return {
		"panicked": false,
		"line": poke_line,
	}


func begin_gentle_pickup() -> void:
	if is_being_held:
		return
	_floor_landing_active = false
	_navigation_landing_pending = false
	_route_after_landing = Callable()
	_drop_completed = Callable()
	_pending_arrival_callback = Callable()
	_interact_token += 1
	_oneshot_token += 1
	_is_playing_oneshot = false
	if _hop_tween != null and _hop_tween.is_valid():
		_hop_tween.kill()
		_hop_tween = null

	var lift_origin: Vector3 = global_position
	var floor_origin: Vector3 = find_clear_floor_position(lift_origin)
	if floor_origin.is_finite():
		_last_safe_floor = floor_origin
	_release_reservation()
	release_furniture_if_any()
	if halo_ctrl != null:
		halo_ctrl.set_sleeping(false)
	if emote_fx != null:
		emote_fx.set_continuous_zzz(false)

	_hide_all_props()
	_is_moving = false
	_walk_speed_blend = 0.0
	_walk_speed_norm = 0.0
	_walk_turn_bank = 0.0
	_walk_last_horiz_speed = 0.0
	_walk_rig_sync_active = false
	_is_interacting = false
	_is_transitioning = false
	_use_fixed_interact_yaw = false
	_has_face_target = false
	velocity = Vector3.ZERO
	is_being_held = true
	_set_ground_collision(false)
	_drag_smooth_vel = Vector3.ZERO
	_bed_settle_elapsed = -1.0
	_bed_settle_offset_y = 0.0
	_bob_base_pos = Vector3.ZERO

	if visual_bob_root != null:
		visual_bob_root.rotation = Vector3.ZERO
		visual_bob_root.position = Vector3.ZERO
		visual_bob_root.scale = Vector3.ONE

	lift_origin.y = maxf(lift_origin.y, PICKUP_LIFT_HEIGHT)
	# A seated body starts inside its furniture's standing clearance volume.
	while not _body_position_is_clear(lift_origin) and lift_origin.y < _carry_height_limit():
		lift_origin.y = minf(lift_origin.y + 0.10, _carry_height_limit())
	if _body_position_is_clear(lift_origin):
		global_position = lift_origin
	_update_contact_shadow_height()

	_set_pose_mode("held_dangle")
	if motion_rig != null:
		motion_rig.clear_look_target()
		motion_rig.reset_springs()
		motion_rig.drag_velocity = Vector3.ZERO
		motion_rig.walk_speed_norm = 0.0
		motion_rig.walk_turn_bank = 0.0

	if face_ctrl != null:
		face_ctrl.set_clip_driven(false)
		face_ctrl.set_activity_mouth("surprised")

	_play_pickup_anim()

	if emote_fx != null:
		emote_fx.show_emote("exclaim", 1.8)

	var line: String = _pick_distinct_line(character_profile.pickup_lines, "呜哇！突然把我拎起来干嘛呀——！")
	set_emotion("surprised")
	set_bubble(line, "surprised")


func update_gentle_drag(target_floor_pos: Vector3, delta: float) -> void:
	if not is_being_held or not target_floor_pos.is_finite():
		return
	var dt: float = maxf(delta, 0.004)
	var prev_pos: Vector3 = global_position
	var desired: Vector3 = Vector3(target_floor_pos.x, prev_pos.y, target_floor_pos.z)

	# Crisp 1:1 exponential follow with high speed ceiling so dragging feels instant & lag-free.
	var follow_t: float = clampf(dt * 24.0, 0.0, 1.0)
	var step_xz: Vector3 = prev_pos.lerp(desired, follow_t)
	var max_xz_step: float = 18.0 * dt
	var delta_xz: Vector3 = step_xz - prev_pos
	var dist_xz: float = delta_xz.length()
	if dist_xz > max_xz_step and dist_xz > 0.00001:
		step_xz = prev_pos + delta_xz * (max_xz_step / dist_xz)

	var height_limit: float = _carry_height_limit()
	if _body_route_is_clear(prev_pos, step_xz):
		global_position = step_xz
		var lowered: Vector3 = step_xz
		lowered.y = maxf(PICKUP_LIFT_HEIGHT, step_xz.y - 6.5 * dt)
		if lowered.y < step_xz.y and _body_route_is_clear(step_xz, lowered):
			global_position = lowered
	else:
		# Probe upward in 0.18m steps to find the lowest obstacle-free carry height.
		var clear_y: float = -1.0
		var probe_y: float = minf(prev_pos.y + 0.18, height_limit)
		while true:
			var lift_pt: Vector3 = Vector3(prev_pos.x, probe_y, prev_pos.z)
			var across_pt: Vector3 = Vector3(step_xz.x, probe_y, step_xz.z)
			if _body_route_is_clear(prev_pos, lift_pt) and _body_route_is_clear(lift_pt, across_pt):
				clear_y = probe_y
				break
			if probe_y >= height_limit - 0.0001:
				break
			probe_y = minf(probe_y + 0.18, height_limit)

		var lift_step: float = 11.5 * dt
		var moved: bool = false
		if clear_y >= 0.0:
			var next_y: float = minf(clear_y, prev_pos.y + lift_step)
			# Climb and advance diagonally whenever clear so horizontal motion never freezes.
			for frac: float in [1.0, 0.5, 0.25]:
				var diag: Vector3 = Vector3(
					lerpf(prev_pos.x, step_xz.x, frac),
					next_y,
					lerpf(prev_pos.z, step_xz.z, frac)
				)
				if _body_route_is_clear(prev_pos, diag):
					global_position = diag
					moved = true
					break
			if not moved:
				var lift_only: Vector3 = Vector3(prev_pos.x, next_y, prev_pos.z)
				if _body_route_is_clear(prev_pos, lift_only):
					global_position = lift_only
					if is_equal_approx(next_y, clear_y):
						var across_clear: Vector3 = Vector3(step_xz.x, clear_y, step_xz.z)
						if _body_route_is_clear(lift_only, across_clear):
							global_position = across_clear
					moved = true
		if not moved:
			var raised: Vector3 = Vector3(prev_pos.x, minf(height_limit, prev_pos.y + lift_step), prev_pos.z)
			if raised.y > prev_pos.y and _body_route_is_clear(prev_pos, raised):
				global_position = raised
			else:
				var slide_x: Vector3 = Vector3(step_xz.x, prev_pos.y, prev_pos.z)
				var slide_z: Vector3 = Vector3(prev_pos.x, prev_pos.y, step_xz.z)
				if absf(delta_xz.x) >= absf(delta_xz.z) and _body_route_is_clear(prev_pos, slide_x):
					global_position = slide_x
				elif _body_route_is_clear(prev_pos, slide_z):
					global_position = slide_z
				elif _body_route_is_clear(prev_pos, slide_x):
					global_position = slide_x

	var raw_vel: Vector3 = (global_position - prev_pos) / dt
	if raw_vel.length() > 5.5:
		raw_vel = raw_vel.normalized() * 5.5
	_drag_smooth_vel = _drag_smooth_vel.lerp(raw_vel, clampf(dt * 14.0, 0.0, 1.0))

	if motion_rig != null:
		motion_rig.drag_velocity = _drag_smooth_vel

	# Gently face toward front camera while held
	rotation.y = lerp_angle(rotation.y, deg_to_rad(-6.0), clampf(dt * 5.0, 0.0, 1.0))
	_update_contact_shadow_height()


func end_gentle_drop(drop_furniture: InteractableFurniture = null, action_name: String = "",
		requested_floor: Vector3 = Vector3.INF, on_completed: Callable = Callable()) -> Dictionary:
	if not is_being_held:
		return {}
	is_being_held = false
	_drop_completed = on_completed
	_drag_smooth_vel = Vector3.ZERO
	if motion_rig != null:
		motion_rig.drag_velocity = Vector3.ZERO
	if face_ctrl != null:
		face_ctrl.set_activity_mouth("none")

	if is_instance_valid(drop_furniture):
		var chosen_act: String = action_name.strip_edges()
		if chosen_act.is_empty() and not drop_furniture.supported_actions.is_empty():
			chosen_act = drop_furniture.supported_actions[0]
		if drop_furniture.supports_action(chosen_act):
			var slot: int = drop_furniture.claim_slot(agent_id)
			if slot >= 0:
				_reserved_furniture = drop_furniture
				var approach: Vector3 = find_clear_floor_position(drop_furniture.get_interact_global_position_for_slot(slot), 0.30)
				var route: PackedVector3Array = _find_landing_route(approach)
				if not route.is_empty():
					_begin_landing(route, func() -> void:
						if is_instance_valid(drop_furniture) and enter_furniture_interaction(drop_furniture, chosen_act):
							_emit_drop_completed({"dropped_on": drop_furniture.furniture_id, "action": chosen_act, "furniture": drop_furniture})
							return
						_release_reservation()
						_finish_floor_drop()
					)
					return {"dropped_on": drop_furniture.furniture_id, "action": chosen_act}
				_release_reservation()

	var target_floor: Vector3 = find_clear_floor_position(requested_floor if requested_floor.is_finite() else global_position)
	var route: PackedVector3Array = _find_landing_route(target_floor)
	if route.is_empty() and _last_safe_floor.is_finite():
		target_floor = find_clear_floor_position(_last_safe_floor)
		route = _find_landing_route(target_floor)
	if route.is_empty() and target_floor.is_finite():
		# An isolated pose still has a clear fallback even when its exit corridor is blocked.
		global_position = target_floor
		if motion_rig != null:
			motion_rig.reset_springs()
		_finish_floor_drop()
	elif not route.is_empty():
		_begin_landing(route, _finish_floor_drop)
	else:
		_finish_floor_drop()
	return {"dropped_on": "Floor", "pos": target_floor if target_floor.is_finite() else global_position}


func _finish_floor_drop() -> void:
	_set_ground_collision(true)
	_update_contact_shadow_height()
	if emote_fx != null:
		emote_fx.play_burst("land_puff", global_position + Vector3.UP * 0.055)
	if halo_ctrl != null:
		halo_ctrl.pulse_happy()
	set_emotion("happy")
	set_bubble(_pick_distinct_line(character_profile.drop_lines, "呼……安全着陆了。"), "happy")
	_emit_drop_completed({"dropped_on": "Floor", "pos": global_position})


func _emit_drop_completed(result: Dictionary) -> void:
	var callback: Callable = _drop_completed
	_drop_completed = Callable()
	if callback.is_valid():
		callback.call(result)


func _begin_landing(route: PackedVector3Array, on_landed: Callable) -> void:
	_interact_token += 1
	_floor_landing_active = true
	_set_pose_mode("stand")
	_play_idle_anim()
	_follow_landing_route(route, 0, _interact_token, on_landed)


func _follow_landing_route(route: PackedVector3Array, index: int, my_token: int, on_landed: Callable) -> void:
	var end: Vector3 = route[index]
	var duration: float = clampf(global_position.distance_to(end) / 4.8, 0.10, 0.65)
	_tween_to_slot(global_position, end, rotation.y, duration, 0.0, func() -> void:
		if _interact_token != my_token:
			return
		if not global_position.is_equal_approx(end):
			var fallback: Vector3 = find_clear_floor_position(route[-1])
			if fallback.is_finite():
				global_position = fallback
			_release_reservation()
			_complete_landing(_finish_floor_drop)
		elif index + 1 < route.size():
			_follow_landing_route(route, index + 1, my_token, on_landed)
		elif _body_position_is_clear(end):
			_last_safe_floor = end
			_complete_landing(on_landed)
		else:
			var fallback: Vector3 = find_clear_floor_position(end)
			if fallback.is_finite():
				global_position = fallback
			_release_reservation()
			_complete_landing(_finish_floor_drop)
	, true)


func _complete_landing(on_landed: Callable) -> void:
	_floor_landing_active = false
	var followup: Callable = _route_after_landing
	_route_after_landing = Callable()
	on_landed.call()
	if followup.is_valid():
		followup.call()


func find_clear_floor_position(requested: Vector3, search_radius: float = 1.80) -> Vector3:
	if not is_inside_tree() or not requested.is_finite():
		return Vector3.INF
	var world: World3D = get_world_3d()
	var base: Vector3 = Vector3(requested.x, 0.0, requested.z)
	var candidate: Vector3 = _floor_candidate(base, world)
	if candidate.is_finite():
		return candidate
	var rings: int = maxi(1, ceili(search_radius / 0.23))
	for ring: int in range(1, rings + 1):
		var distance: float = search_radius * float(ring) / float(rings)
		var spokes: int = maxi(8, ceili(TAU * distance / 0.22))
		var closest: Vector3 = Vector3.INF
		for direction: int in spokes:
			var yaw: float = TAU * float(direction) / float(spokes)
			var offset: Vector3 = Vector3(cos(yaw), 0.0, sin(yaw)) * distance
			candidate = _floor_candidate(base + offset, world)
			if candidate.is_finite() and base.distance_squared_to(candidate) < base.distance_squared_to(closest):
				closest = candidate
		if closest.is_finite():
			return closest
	return Vector3.INF


func _floor_candidate(point: Vector3, world: World3D) -> Vector3:
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		point + Vector3.UP * 0.14, point - Vector3.UP * 0.12, WORLD_COLLISION_MASK)
	var contact: Dictionary = world.direct_space_state.intersect_ray(ray)
	if contact.is_empty():
		return Vector3.INF
	var normal: Vector3 = contact["normal"]
	var support: Vector3 = contact["position"]
	if normal.y < 0.8 or absf(support.y) > 0.07 or not _body_position_is_clear(support):
		return Vector3.INF
	var nav_map: RID = world.navigation_map
	if NavigationServer3D.map_get_iteration_id(nav_map) > 0:
		var nav_point: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, support)
		if Vector2(nav_point.x - support.x, nav_point.z - support.z).length() > 0.14:
			return Vector3.INF
	return support


func _body_query(at_feet: Vector3) -> PhysicsShapeQueryParameters3D:
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = body_collider.shape
	query.transform = Transform3D(Basis.IDENTITY, at_feet + body_collider.position)
	query.margin = 0.008
	query.collision_mask = PLACEMENT_COLLISION_MASK
	query.exclude = [get_rid()]
	if is_instance_valid(_pose_body):
		query.exclude = [get_rid(), _pose_body.get_rid()]
	return query


func _body_position_is_clear(at_feet: Vector3) -> bool:
	return get_world_3d().direct_space_state.intersect_shape(_body_query(at_feet), 1).is_empty()


func _body_route_is_clear(from: Vector3, to: Vector3) -> bool:
	if not _body_position_is_clear(to):
		return false
	if from.is_equal_approx(to):
		return true
	var query: PhysicsShapeQueryParameters3D = _body_query(from)
	query.motion = to - from
	var fractions: PackedFloat32Array = get_world_3d().direct_space_state.cast_motion(query)
	return fractions.size() == 2 and fractions[0] >= 0.9999


func _carry_height_limit() -> float:
	var capsule: CapsuleShape3D = body_collider.shape as CapsuleShape3D
	return clampf(3.07 - capsule.height, PICKUP_LIFT_HEIGHT, MAX_CARRY_HEIGHT)


func _find_landing_route(target: Vector3) -> PackedVector3Array:
	if not target.is_finite():
		return PackedVector3Array()
	var start: Vector3 = global_position
	if _body_route_is_clear(start, target):
		return PackedVector3Array([target])
	var height: float = maxf(start.y, PICKUP_LIFT_HEIGHT)
	var limit: float = maxf(height, _carry_height_limit())
	while height <= limit:
		var above_start: Vector3 = Vector3(start.x, height, start.z)
		var above_target: Vector3 = Vector3(target.x, height, target.z)
		if _body_route_is_clear(start, above_start) and _body_route_is_clear(above_start, above_target) and _body_route_is_clear(above_target, target):
			return PackedVector3Array([above_start, above_target, target])
		if is_equal_approx(height, limit):
			break
		height = minf(height + 0.28, limit)
	return PackedVector3Array()


func _set_ground_collision(enabled: bool) -> void:
	collision_layer = RESIDENT_COLLISION_LAYER if enabled else 0
	if _pose_body != null:
		_pose_body.collision_layer = 0


func _update_furniture_pose_collision() -> void:
	if not _is_on_furniture or _is_transitioning or is_being_held:
		_pose_body.collision_layer = 0
		return
	var body: Dictionary = get_body_hit_aabb_or_capsule()
	var head: Dictionary = get_head_hit_sphere()
	var bottom: Vector3 = body["p0"]
	var top: Vector3 = body["p1"]
	var segment: Vector3 = top - bottom
	var axis: Vector3 = segment.normalized() if segment.length_squared() > 0.000001 else Vector3.UP
	var transverse: Vector3 = axis.cross(Vector3.FORWARD)
	if transverse.length_squared() < 0.001:
		transverse = axis.cross(Vector3.RIGHT)
	transverse = transverse.normalized()
	var torso: CapsuleShape3D = _pose_torso.shape as CapsuleShape3D
	var radius: float = body["radius"]
	var height: float = segment.length() + radius * 2.0
	if not is_equal_approx(torso.height, height):
		torso.height = height
	if not is_equal_approx(torso.radius, radius):
		torso.radius = radius
	_pose_torso.global_transform = Transform3D(Basis(transverse, axis, transverse.cross(axis)), (bottom + top) * 0.5)
	var sphere: SphereShape3D = _pose_head.shape as SphereShape3D
	if not is_equal_approx(sphere.radius, head["radius"]):
		sphere.radius = head["radius"]
	_pose_head.global_position = head["center"]
	_pose_body.collision_layer = RESIDENT_COLLISION_LAYER


func _pick_distinct_line(pool: PackedStringArray, fallback: String) -> String:
	if pool.is_empty():
		return fallback
	if pool.size() == 1:
		return pool[0]
	var prev: String = _bubble_text.strip_edges()
	for _attempt: int in range(6):
		var cand: String = pool[_rng.randi_range(0, pool.size() - 1)]
		if cand.strip_edges() != prev:
			return cand
	return pool[0]


# =============================================================================
# Navigation & Locomotion
# =============================================================================
func move_to(target_pos: Vector3, face_pos: Vector3, target_id: String, action_name: String) -> PackedVector3Array:
	if is_being_held:
		return _last_path_points
	_pending_arrival_callback = Callable()
	return _move_to_point(target_pos, face_pos, target_id, action_name)


func _move_to_point(target_pos: Vector3, face_pos: Vector3, target_id: String, action_name: String) -> PackedVector3Array:
	if _floor_landing_active:
		_route_after_landing = _move_to_point.bind(target_pos, face_pos, target_id, action_name)
		return _last_path_points
	_release_reservation()
	return _start_route(target_pos, face_pos, target_id, action_name)


func walk_to_point_and_callback(
	target_pos: Vector3,
	face_pos: Vector3,
	on_done: Callable,
	tag: String = "door_walk"
) -> bool:
	if is_being_held or not is_inside_tree() or not target_pos.is_finite() or not on_done.is_valid():
		return false
	move_to(target_pos, face_pos, tag, "wander")
	_pending_arrival_callback = on_done
	return true


func move_to_furniture(furn: InteractableFurniture, action_name: String) -> bool:
	if is_being_held or not is_instance_valid(furn) or not furn.supports_action(action_name):
		return false
	_pending_arrival_callback = Callable()
	if _floor_landing_active or _is_exiting_furniture or _is_on_furniture or _engaged_furniture != null:
		var move_after_transition: Callable = func() -> void:
			if not move_to_furniture(furn, action_name):
				navigation_failed.emit(furn.furniture_id if is_instance_valid(furn) else "", action_name)
		if _floor_landing_active:
			_route_after_landing = move_after_transition
		else:
			_release_reservation()
			exit_furniture_interaction(move_after_transition)
		return true
	_release_reservation()
	var slot: int = furn.claim_slot(agent_id)
	if slot < 0:
		return false
	_reserved_furniture = furn
	_start_route(furn.get_interact_global_position_for_slot(slot), furn.get_face_target_position(), furn.furniture_id, action_name)
	return true


func _start_route(target_pos: Vector3, face_pos: Vector3, target_id: String, action_name: String) -> PackedVector3Array:
	if _is_exiting_furniture or _is_on_furniture or _engaged_furniture != null:
		exit_furniture_interaction(_begin_walk_navigation.bind(target_pos, face_pos, target_id, action_name))
		return _last_path_points

	return _begin_walk_navigation(target_pos, face_pos, target_id, action_name)


func _begin_walk_navigation(target_pos: Vector3, face_pos: Vector3, target_id: String, action_name: String) -> PackedVector3Array:
	_interact_token += 1
	_is_interacting = false
	if absf(global_position.y) > 0.04:
		_is_moving = false
		velocity = Vector3.ZERO
		if _interaction_pose_mode == "walk":
			_set_pose_mode("stand")
		_floor_landing_active = true
		_route_after_landing = _begin_walk_navigation.bind(target_pos, face_pos, target_id, action_name)
		if not _navigation_landing_pending:
			_navigation_landing_pending = true
			_land_before_walking.call_deferred()
		return _last_path_points
	if _hop_tween != null and _hop_tween.is_valid():
		_hop_tween.kill()
		_hop_tween = null
	_is_transitioning = false
	global_position.y = 0.0

	_oneshot_token += 1
	_is_playing_oneshot = false

	_current_target_id = target_id
	_current_action = action_name
	_face_target_pos = face_pos
	_has_face_target = true
	_use_fixed_interact_yaw = false
	_is_moving = true
	_walk_speed_blend = 0.15
	_walk_cycle_time = 0.0
	_walk_cycle_phase = 0.0
	_walk_speed_norm = 0.15
	_walk_turn_bank = 0.0
	_walk_last_horiz_speed = 0.0
	_walk_rig_sync_active = true
	_idle_stand_timer = 0.0

	_set_pose_mode("walk")
	_sync_motion_rig_walk_state()
	_hide_all_props()
	if face_ctrl != null:
		face_ctrl.set_clip_driven(false)
		face_ctrl.set_activity_mouth("none")
	if halo_ctrl != null:
		halo_ctrl.set_sleeping(false)
	if emote_fx != null:
		emote_fx.set_continuous_zzz(false)
	if foot_contact_shadow != null:
		foot_contact_shadow.visible = true
		foot_contact_shadow.position.y = 0.014

	_raw_target_pos = target_pos
	_nav_target_pos = target_pos
	_last_path_points = PackedVector3Array()
	_path_waypoint_idx = 0
	_nav_stall_time = 0.0
	_nav_detour.clear()
	_set_ground_collision(true)

	_compute_navigation_path()
	var init_ref_speed: float = _move_speed * maxf(0.15, walk_pace_scale) * _walk_speed_blend * maxf(0.5, time_scale)
	_play_walk_anim(init_ref_speed)
	return _last_path_points


func _land_before_walking() -> void:
	if not _navigation_landing_pending:
		return
	_navigation_landing_pending = false
	if _is_on_furniture or _is_exiting_furniture:
		return
	# A controller can cancel the move and place the resident on the floor in the same frame.
	if absf(global_position.y) <= 0.04:
		_complete_landing(_set_ground_collision.bind(true))
		return
	_floor_landing_active = true
	_set_ground_collision(false)
	var floor_pos: Vector3 = global_position
	floor_pos.y = 0.0
	var duration: float = maxf(0.24, absf(global_position.y) / 2.0)
	_tween_to_slot(global_position, floor_pos, rotation.y, duration, 0.0,
		_complete_landing.bind(_set_ground_collision.bind(true)))


func _compute_navigation_path() -> bool:
	var nav_map: RID = get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(nav_map) <= 0:
		return false
	var snapped_start: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, global_position)
	var snapped_target: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, _raw_target_pos)
	var path: PackedVector3Array = NavigationServer3D.map_get_path(nav_map, snapped_start, snapped_target, true)
	if path.is_empty() or path[-1].distance_to(snapped_target) > ARRIVAL_DISTANCE:
		return false
	_nav_target_pos = snapped_target
	nav_agent.target_position = snapped_target
	_last_path_points = path
	_path_waypoint_idx = 0 if global_position.distance_to(snapped_start) > ARRIVAL_DISTANCE else mini(1, path.size() - 1)
	return true


func get_last_path_points() -> PackedVector3Array:
	return _last_path_points


# =============================================================================
# Full Multi-Stage Furniture & Window Micro-Theaters (Slot-Aware!)
# =============================================================================
func enter_window_gaze(yaw_rad: float) -> void:
	_interact_token += 1
	var my_token: int = _interact_token

	_is_moving = false
	_walk_speed_blend = 0.0
	_walk_speed_norm = 0.0
	_walk_turn_bank = 0.0
	_walk_last_horiz_speed = 0.0
	_walk_rig_sync_active = false
	if motion_rig != null:
		motion_rig.walk_speed_norm = 0.0
		motion_rig.walk_turn_bank = 0.0
	_is_interacting = true
	_current_action = "window_gaze"
	_current_target_id = "Window_01"
	velocity = Vector3.ZERO
	_hide_all_props()
	_fixed_interact_yaw = yaw_rad
	_use_fixed_interact_yaw = true
	_has_face_target = false

	if foot_contact_shadow != null:
		foot_contact_shadow.visible = true
		foot_contact_shadow.position.y = 0.014
	if face_ctrl != null:
		face_ctrl.set_clip_driven(false)
		face_ctrl.set_activity_mouth("none")

	_set_pose_mode("window_gaze")
	_play_idle_anim()
	if emote_fx != null:
		emote_fx.show_emote("note", 1.8)

	# Mid-gaze sunlit relaxation beat: cozy stretch/cheer twinkle + happy halo pulse
	_wait_scaled(3.6, my_token, func() -> void:
		if _interaction_pose_mode != "window_gaze":
			return
		if halo_ctrl != null:
			halo_ctrl.pulse_happy()
		if emote_fx != null:
			emote_fx.show_emote("twinkle", 1.8)
		play_oneshot_anim("greet", "react", false)
	)


func enter_furniture_interaction(furn: InteractableFurniture, action_name: String) -> bool:
	if _is_exiting_furniture or _floor_landing_active:
		return false
	if not is_instance_valid(furn) or not furn.supports_action(action_name):
		_release_reservation()
		return false
	if is_instance_valid(_engaged_furniture) and _engaged_furniture != furn:
		return false
	if is_instance_valid(_reserved_furniture) and _reserved_furniture != furn:
		_release_reservation()
	var slot_idx: int = furn.claim_slot(agent_id)
	if slot_idx < 0:
		_set_pose_mode("stand")
		_play_idle_anim()
		set_bubble("这里已经满座啦，我稍后再来吧~", "normal")
		return false
	_reserved_furniture = null

	_interact_token += 1
	var my_token: int = _interact_token

	_oneshot_token += 1
	_is_playing_oneshot = false
	_is_moving = false
	_walk_speed_blend = 0.0
	_walk_speed_norm = 0.0
	_walk_turn_bank = 0.0
	_walk_last_horiz_speed = 0.0
	_walk_rig_sync_active = false
	if _interaction_pose_mode == "walk":
		_set_pose_mode("stand")
	if motion_rig != null:
		motion_rig.walk_speed_norm = 0.0
		motion_rig.walk_turn_bank = 0.0
	_is_interacting = true
	_current_action = action_name
	velocity = Vector3.ZERO
	_hide_all_props()

	if face_ctrl != null:
		face_ctrl.set_clip_driven(false)
		face_ctrl.set_activity_mouth("none")

	_engaged_furniture = furn
	_engaged_slot_idx = slot_idx
	_current_target_id = furn.furniture_id
	_exit_floor_pos = furn.get_interact_global_position_for_slot(slot_idx)
	_exit_floor_pos.y = 0.0
	_is_on_furniture = true
	_set_ground_collision(false)
	if motion_rig != null:
		motion_rig.seat_surface = furn.get_seat_surface(slot_idx)

	match furn.furniture_id:
		"Fridge_01":
			if action_name == "eat_snack":
				_start_fridge_pickup_choreography(furn, my_token)
				return true
		"Bed_01":
			_start_bed_sleep_choreography(furn, slot_idx, my_token)
			return true
		"Desk_01":
			_start_desk_study_choreography(furn, slot_idx, action_name, my_token)
			return true
		"Sofa_01":
			_start_sofa_lounge_choreography(furn, slot_idx, action_name, my_token)
			return true
		"Arcade_01":
			_start_arcade_play_choreography(furn, slot_idx, action_name, my_token)
			return true
		"CoffeeBar_01":
			_start_coffee_bar_choreography(furn, slot_idx, action_name, my_token)
			return true
		"TeaSet_01":
			_start_tea_party_choreography(furn, slot_idx, action_name, my_token)
			return true
		"Bookcase_01":
			_start_bookcase_read_choreography(furn, slot_idx, my_token)
			return true
		"Piano_01":
			_start_piano_play_choreography(furn, slot_idx, action_name, my_token)
			return true
		"Guitar_01":
			_start_guitar_play_choreography(furn, slot_idx, action_name, my_token)
			return true
		"Easel_01":
			_start_paint_art_choreography(furn, slot_idx, action_name, my_token)
			return true
		"BikeRack_01":
			_start_tune_bike_choreography(furn, slot_idx, action_name, my_token)
			return true
		"Vanity_01":
			_start_groom_vanity_choreography(furn, slot_idx, action_name, my_token)
			return true
		"Shelf_01":
			_start_browse_shelf_choreography(furn, slot_idx, action_name, my_token)
			return true
		"Checkout_01":
			_start_shop_checkout_choreography(furn, slot_idx, action_name, my_token)
			return true
		"Fitness_01":
			_start_stretch_exercise_choreography(furn, slot_idx, action_name, my_token)
			return true

	match action_name:
		"play_arcade":
			_start_arcade_play_choreography(furn, slot_idx, action_name, my_token)
			return true
		"brew_coffee":
			_start_coffee_bar_choreography(furn, slot_idx, action_name, my_token)
			return true
		"tea_party":
			_start_tea_party_choreography(furn, slot_idx, action_name, my_token)
			return true
		"read_book":
			_start_bookcase_read_choreography(furn, slot_idx, my_token)
			return true
		"play_piano":
			_start_piano_play_choreography(furn, slot_idx, action_name, my_token)
			return true
		"play_guitar":
			_start_guitar_play_choreography(furn, slot_idx, action_name, my_token)
			return true
		"paint_art":
			_start_paint_art_choreography(furn, slot_idx, action_name, my_token)
			return true
		"tune_bike":
			_start_tune_bike_choreography(furn, slot_idx, action_name, my_token)
			return true
		"groom_vanity":
			_start_groom_vanity_choreography(furn, slot_idx, action_name, my_token)
			return true
		"browse_shelf":
			_start_browse_shelf_choreography(furn, slot_idx, action_name, my_token)
			return true
		"shop_checkout":
			_start_shop_checkout_choreography(furn, slot_idx, action_name, my_token)
			return true
		"stretch_exercise":
			_start_stretch_exercise_choreography(furn, slot_idx, action_name, my_token)
			return true

	# Generic fallback for any future custom furniture
	var target_anchor: Vector3 = furn.get_action_anchor_global_position_for_slot(slot_idx)
	var target_yaw: float = furn.get_action_world_yaw_rad_for_slot(slot_idx)
	_fixed_interact_yaw = target_yaw
	_use_fixed_interact_yaw = true
	var pose: String = furn.interaction_pose
	furn.begin_interaction_effect(action_name)

	var elevated: bool = (pose == "sleep_bed" or pose == "sit_desk" or pose == "sit_sofa" or pose == "play_phone")
	if pose in ["sit_desk", "sit_sofa", "play_phone"]:
		target_anchor.y += _seated_height_correction()
	if foot_contact_shadow != null:
		foot_contact_shadow.visible = not elevated

	_tween_to_slot(global_position, target_anchor, target_yaw, 0.38 if elevated else 0.24, 0.20 if elevated else 0.0, func() -> void:
		if _interact_token != my_token:
			return
		_set_pose_mode(pose)
		_play_idle_anim()
	)
	return true


## Bed_01 4-Stage Interactive Deformable Quilt Micro-Theater:
## 1) Stand beside bed & peel quilt open diagonally (bed_peel_quilt)
## 2) Hop onto open cream mattress right edge (sit_bed_edge, clear of folded quilt corner)
## 3) Lie down flat on open sheet & butter pillow, hands lifted to pull quilt (bed_pull_quilt)
## 4) Pull quilt up over body (tucked + breathing), switch to sleep_bed, extinguish halo, zzZ + sleep mouth
func _start_bed_sleep_choreography(furn: InteractableFurniture, slot_idx: int, my_token: int) -> void:
	# Replacement beds without deformable QuiltInteractive (e.g. kk_double_bed) use lightweight slot-aware hop-on sleep!
	if furn.get_quilt_interactive() == null:
		_start_simple_bed_sleep_choreography(furn, slot_idx, my_token)
		return

	var stand_pos: Vector3 = furn.get_interact_global_position_for_slot(slot_idx)
	stand_pos.y = 0.0
	var yaw_face_bed: float = furn.rotation.y + deg_to_rad(-90.0)
	var edge_pos: Vector3 = furn.global_transform * Vector3(0.42, 0.22, -0.06)
	var edge_yaw: float = furn.rotation.y + deg_to_rad(90.0)
	var lie_anchor: Vector3 = furn.get_action_anchor_global_position_for_slot(slot_idx)
	var lie_yaw: float = furn.get_action_world_yaw_rad_for_slot(slot_idx)

	_fixed_interact_yaw = yaw_face_bed
	_use_fixed_interact_yaw = true
	furn.begin_interaction_effect("sleep")

	# Stage 2 -> 3 -> 4 continuation once the quilt is peeled open
	var begin_hop_onto_bed: Callable = func() -> void:
		if _interact_token != my_token or not _is_interacting:
			return
		if foot_contact_shadow != null:
			foot_contact_shadow.visible = false
		_fixed_interact_yaw = edge_yaw
		if not jump_anim_name.is_empty():
			play_oneshot_anim("jump", "", false)

		# Stage 2: Sit on the open cream mattress right edge
		_tween_to_slot(global_position, edge_pos, edge_yaw, 0.34, 0.20, func() -> void:
			if _interact_token != my_token or not _is_interacting:
				return
			_oneshot_token += 1
			_is_playing_oneshot = false
			_set_pose_mode("sit_bed_edge")
			_play_idle_anim()

			# Stage 3: Lie flat on the exposed cream sheet & butter pillow, lifting hands to pull quilt
			_wait_scaled(0.50, my_token, func() -> void:
				_fixed_interact_yaw = lie_yaw
				_tween_to_slot(global_position, lie_anchor, lie_yaw, 0.40, 0.14, func() -> void:
					if _interact_token != my_token or not _is_interacting:
						return
					furn.set_bed_body_weight(true, true, 0.42)
					_bed_settle_elapsed = 0.0
					_set_pose_mode("bed_pull_quilt")
					_play_idle_anim()

					# Stage 4: Pull quilt up tucked over torso & drift off to sleep
					_wait_scaled(0.30, my_token, func() -> void:
						furn.set_bed_quilt_state("tucked", 0.54)
						furn.set_bed_body_weight(true, false, 0.35)
						_set_pose_mode("sleep_bed")
						_play_idle_anim()
						if halo_ctrl != null:
							halo_ctrl.set_sleeping(true)
						if emote_fx != null:
							emote_fx.set_continuous_zzz(true)
						if face_ctrl != null:
							face_ctrl.set_activity_mouth("sleep")
					, _choreography_scale())
				)
			, _choreography_scale())
		)

	# Stage 1: Stand facing bed, reach out & peel the quilt open diagonally
	if foot_contact_shadow != null:
		foot_contact_shadow.visible = true
		foot_contact_shadow.position.y = 0.014

	_set_pose_mode("bed_peel_quilt")
	_play_idle_anim()
	furn.set_bed_quilt_state("open", 0.46 * _choreography_scale())

	if global_position.y > 0.08:
		# If gently dropped from mid-air onto bed, land beside the bed while the quilt opens
		_tween_to_slot(global_position, stand_pos, yaw_face_bed, 0.24, 0.04, func() -> void:
			if _interact_token != my_token or not _is_interacting:
				return
			global_position.y = 0.0
			_wait_scaled(0.24, my_token, begin_hop_onto_bed, _choreography_scale())
		)
	else:
		_wait_scaled(0.46, my_token, begin_hop_onto_bed, _choreography_scale())


func _start_simple_bed_sleep_choreography(furn: InteractableFurniture, slot_idx: int, my_token: int) -> void:
	var lie_anchor: Vector3 = furn.get_action_anchor_global_position_for_slot(slot_idx)
	var lie_yaw: float = furn.get_action_world_yaw_rad_for_slot(slot_idx)

	_fixed_interact_yaw = lie_yaw
	_use_fixed_interact_yaw = true
	furn.begin_interaction_effect("sleep")

	if foot_contact_shadow != null:
		foot_contact_shadow.visible = false
	if not jump_anim_name.is_empty():
		play_oneshot_anim("jump", "", false)

	_tween_to_slot(global_position, lie_anchor, lie_yaw, 0.38, 0.22, func() -> void:
		if _interact_token != my_token or not _is_interacting:
			return
		_oneshot_token += 1
		_is_playing_oneshot = false
		_bed_settle_elapsed = 0.0
		_set_pose_mode("sleep_bed")
		_play_idle_anim()
		if halo_ctrl != null:
			halo_ctrl.set_sleeping(true)
		if emote_fx != null:
			emote_fx.set_continuous_zzz(true)
		if face_ctrl != null:
			face_ctrl.set_activity_mouth("sleep")
	)


## Desk_01 Multi-Stage Micro-Theater:
## 1) Pull chair out -> 2) Hop on chair & slide back in + screen glow + grab pencil + focused mouth
## 3) Mid-session drowse nod-off -> startled 'O' mouth wake-up -> resume focused writing!
func _start_desk_study_choreography(
	furn: InteractableFurniture,
	slot_idx: int,
	action_name: String,
	my_token: int
) -> void:
	# Replacement standing desks / tactical whiteboards (no chair parts) use focused standing choreography!
	if furn._desk_chair_parts.is_empty():
		_start_standing_desk_choreography(furn, slot_idx, action_name, my_token)
		return

	var final_anchor: Vector3 = furn.get_action_anchor_global_position_for_slot(slot_idx)
	final_anchor.y += _seated_height_correction()
	var target_yaw: float = furn.get_action_world_yaw_rad_for_slot(slot_idx)
	var chair_slide_delta: float = (
		InteractableFurniture.DESK_CHAIR_PULL_OFFSET_Z
		- InteractableFurniture.DESK_CHAIR_SEATED_OFFSET_Z
	)
	var pull_world_offset: Vector3 = furn.global_transform.basis.z * chair_slide_delta
	var pulled_seat_pos: Vector3 = final_anchor + pull_world_offset

	_fixed_interact_yaw = target_yaw
	_use_fixed_interact_yaw = true

	# Stage 1: Pull chair out (+0.22m) from under desk (if dropped from mid-air, start descending simultaneously!)
	furn.slide_desk_chair_to(InteractableFurniture.DESK_CHAIR_PULL_OFFSET_Z, 0.28 * _choreography_scale())
	var start_seat_tween: Callable = func() -> void:
		if _interact_token != my_token:
			return
		if foot_contact_shadow != null:
			foot_contact_shadow.visible = false
		# Stage 2a: Hop onto pulled chair
		_tween_to_slot(global_position, pulled_seat_pos, target_yaw, 0.34, 0.20 if global_position.y <= 0.08 else 0.06, func() -> void:
			if _interact_token != my_token:
				return
			_set_pose_mode("sit_desk")
			_play_idle_anim()

			# Stage 2b: Slide chair + chibi cleanly to seated offset (+0.095m) for backrest clearance & begin writing!
			furn.slide_desk_chair_to(InteractableFurniture.DESK_CHAIR_SEATED_OFFSET_Z, 0.30 * _choreography_scale())
			_tween_to_slot(global_position, final_anchor, target_yaw, 0.30, 0.0, func() -> void:
				if _interact_token != my_token:
					return
				furn.begin_interaction_effect(action_name)
				furn.take_desk_pencil()
				if pencil_prop != null:
					pencil_prop.visible = true
				_set_pose_mode("desk_write")
				if face_ctrl != null:
					face_ctrl.set_activity_mouth("focused")
				_schedule_desk_drowse_beat(my_token)
			)
		)

	if global_position.y > 0.08:
		start_seat_tween.call()
	else:
		_wait_scaled(0.26, my_token, start_seat_tween, _choreography_scale())


func _schedule_desk_drowse_beat(my_token: int) -> void:
	# After ~4.2s of focused writing, nod off briefly then jolt awake with surprised 'O' mouth!
	_wait_scaled(4.2, my_token, func() -> void:
		if _interaction_pose_mode != "desk_write":
			return
		_set_pose_mode("desk_drowse")
		if face_ctrl != null:
			face_ctrl.set_activity_mouth("drowse")
		if emote_fx != null:
			emote_fx.show_emote("zzz", 2.1)

		_wait_scaled(2.4, my_token, func() -> void:
			if _interaction_pose_mode != "desk_drowse":
				return
			# Startled wake-up moment!
			_set_pose_mode("sit_desk")
			_pat_bounce_timer = 0.24
			if motion_rig != null:
				motion_rig.trigger_blink(true)
			if face_ctrl != null:
				face_ctrl.set_activity_mouth("surprised")
			if emote_fx != null:
				emote_fx.show_emote("exclaim", 1.2)

			_wait_scaled(0.85, my_token, func() -> void:
				if _interact_token != my_token or not _is_interacting:
					return
				_set_pose_mode("desk_write")
				if face_ctrl != null:
					face_ctrl.set_activity_mouth("focused")
				# Schedule another gentle cycle if still studying much later
				_wait_scaled(6.5, my_token, func() -> void:
					if _interaction_pose_mode == "desk_write":
						_schedule_desk_drowse_beat(my_token)
				)
			)
		)
	)


func _start_standing_desk_choreography(
	furn: InteractableFurniture,
	slot_idx: int,
	action_name: String,
	my_token: int
) -> void:
	var target_anchor: Vector3 = furn.get_action_anchor_global_position_for_slot(slot_idx)
	target_anchor.y = 0.0
	var target_yaw: float = furn.get_action_world_yaw_rad_for_slot(slot_idx)

	_fixed_interact_yaw = target_yaw
	_use_fixed_interact_yaw = true
	if foot_contact_shadow != null:
		foot_contact_shadow.visible = true
		foot_contact_shadow.position.y = 0.014

	_tween_to_slot(global_position, target_anchor, target_yaw, 0.24, 0.0, func() -> void:
		if _interact_token != my_token or not _is_interacting:
			return
		furn.begin_interaction_effect(action_name)
		if pencil_prop != null:
			pencil_prop.visible = true
		_set_pose_mode("whiteboard_study")
		_play_idle_anim()
		if face_ctrl != null:
			face_ctrl.set_activity_mouth("focused")
		if emote_fx != null:
			emote_fx.show_emote("note", 1.6)
		_schedule_whiteboard_think_beat(my_token)
	)


func _schedule_whiteboard_think_beat(my_token: int) -> void:
	_wait_scaled(3.2, my_token, func() -> void:
		if _interaction_pose_mode != "whiteboard_study":
			return
		if emote_fx != null:
			emote_fx.show_emote("twinkle" if _rng.randf() < 0.55 else "note", 1.7)
		if halo_ctrl != null:
			halo_ctrl.pulse_happy()
		_schedule_whiteboard_think_beat(my_token)
	)


## Sofa_01 Multi-Stage Micro-Theater (Slot 0 = Left cushion, Slot 1 = Right cushion):
## - Cushion sinks softly under her weight
## - "rest": picks up ceramic mug from coffee table -> sofa_drink_tea + "sip" mouth
## - "play_phone": holds glowing pastel smartphone -> play_phone pose
func _start_sofa_lounge_choreography(
	furn: InteractableFurniture,
	slot_idx: int,
	action_name: String,
	my_token: int
) -> void:
	var target_anchor: Vector3 = furn.get_action_anchor_global_position_for_slot(slot_idx)
	var seated_pos: Vector3 = target_anchor + Vector3.UP * (_seated_height_correction() - 0.022)
	var target_yaw: float = furn.get_action_world_yaw_rad_for_slot(slot_idx)
	_fixed_interact_yaw = target_yaw
	_use_fixed_interact_yaw = true

	furn.begin_interaction_effect(action_name)
	if foot_contact_shadow != null:
		foot_contact_shadow.visible = false

	if not jump_anim_name.is_empty():
		play_oneshot_anim("jump", "", false)
	_tween_to_slot(global_position, seated_pos, target_yaw, 0.38, 0.22, func() -> void:
		if _interact_token != my_token:
			return
		_oneshot_token += 1
		_is_playing_oneshot = false
		furn.compress_sofa_cushion(true, slot_idx, 0.30)
		_play_idle_anim()
		if action_name == "play_phone":
			_set_pose_mode("play_phone")
			if phone_prop != null:
				phone_prop.visible = true
			if face_ctrl != null:
				face_ctrl.set_activity_mouth("none")
		elif slot_idx == 0:
			_set_pose_mode("sofa_drink_tea")
			furn.take_table_mug()
			if tea_mug_prop != null:
				tea_mug_prop.visible = true
			if face_ctrl != null:
				face_ctrl.set_activity_mouth("sip")
		else:
			_set_pose_mode("sit_sofa")
			if face_ctrl != null:
				face_ctrl.set_activity_mouth("none")
	)


## Genuine 5-Phase Fridge Food-Taking Sequence:
## 1) Step to handle & pull door open  2) Step in & reach hands into glowing shelf
## 3) Physically take ShelfPuddingItem off shelf into hands  4) Step back & push door shut
## 5) Turn 3/4 toward room & eat caramel pudding with silver spoon + "chew" cat-mouth!
func _start_fridge_pickup_choreography(furn: InteractableFurniture, my_token: int) -> void:
	# Replacement dessert counters / fridges without UpperDoorPivot skip the door-swing script!
	if furn._fridge_door_pivot == null:
		_start_counter_snack_choreography(furn, my_token)
		return

	if foot_contact_shadow != null:
		foot_contact_shadow.visible = true
		foot_contact_shadow.position.y = 0.014

	var pos_handle: Vector3 = furn.global_transform * Vector3(-0.26, 0.0, 0.78)
	var pos_reach: Vector3 = furn.global_transform * Vector3(-0.28, 0.0, 0.62)
	var pos_eat: Vector3 = furn.global_transform * Vector3(-0.22, 0.0, 0.90)
	var yaw_face_fridge: float = furn.rotation.y + deg_to_rad(180.0)
	var yaw_face_room: float = furn.rotation.y + deg_to_rad(52.0)

	# Phase 1: Step to fridge handle & pull door open
	_fixed_interact_yaw = yaw_face_fridge
	_use_fixed_interact_yaw = true
	_tween_to_slot(global_position, pos_handle, yaw_face_fridge, 0.26, 0.0, func() -> void:
		if _interact_token != my_token:
			return
		_set_pose_mode("fridge_open")
		_play_idle_anim()
		furn.open_fridge_door(0.48)

		# Phase 2: Step into doorway & reach into illuminated shelf
		_wait_scaled(0.55, my_token, func() -> void:
			_tween_to_slot(global_position, pos_reach, yaw_face_fridge, 0.28, 0.0, func() -> void:
				if _interact_token != my_token:
					return
				_set_pose_mode("fridge_reach")

				# Phase 3: Take caramel pudding off shelf into both hands
				_wait_scaled(0.85, my_token, func() -> void:
					furn.take_shelf_pudding()
					_snack_hold_mode = "both_hands"
					if snack_prop != null:
						snack_prop.visible = true

					# Phase 4: Step back cradling pudding & close door
					_wait_scaled(0.45, my_token, func() -> void:
						_snack_hold_mode = "left_hand"
						_set_pose_mode("fridge_close")
						_tween_to_slot(global_position, pos_eat, yaw_face_fridge, 0.34, 0.0, func() -> void:
							if _interact_token != my_token:
								return
							furn.close_fridge_door(0.44)

							# Phase 5: Turn 3/4 toward camera & scoop-eat pudding with "chew" mouth!
							_wait_scaled(0.55, my_token, func() -> void:
								_fixed_interact_yaw = yaw_face_room
								_set_pose_mode("eat_pudding")
								if spoon_prop != null:
									spoon_prop.visible = true
								if face_ctrl != null:
									face_ctrl.set_activity_mouth("chew")
								if emote_fx != null:
									emote_fx.show_emote("note", 1.8)
							)
						)
					)
				)
			)
		)
	)


func _start_counter_snack_choreography(furn: InteractableFurniture, my_token: int) -> void:
	if foot_contact_shadow != null:
		foot_contact_shadow.visible = true
		foot_contact_shadow.position.y = 0.014

	var slot_idx: int = maxi(_engaged_slot_idx, 0)
	var anchor_pos: Vector3 = furn.get_action_anchor_global_position_for_slot(slot_idx)
	anchor_pos.y = 0.0
	var yaw_face_counter: float = furn.get_action_world_yaw_rad_for_slot(slot_idx)
	var yaw_face_room: float = furn.rotation.y + deg_to_rad(52.0)

	_fixed_interact_yaw = yaw_face_counter
	_use_fixed_interact_yaw = true
	furn.begin_interaction_effect("eat_snack")

	_tween_to_slot(global_position, anchor_pos, yaw_face_counter, 0.24, 0.0, func() -> void:
		if _interact_token != my_token or not _is_interacting:
			return
		_set_pose_mode("fridge_open")
		_play_idle_anim()

		_wait_scaled(0.55, my_token, func() -> void:
			_snack_hold_mode = "left_hand"
			if snack_prop != null:
				snack_prop.visible = true
			if spoon_prop != null:
				spoon_prop.visible = true
			_fixed_interact_yaw = yaw_face_room
			_set_pose_mode("eat_pudding")
			if face_ctrl != null:
				face_ctrl.set_activity_mouth("chew")
			if emote_fx != null:
				emote_fx.show_emote("note", 1.8)
			if halo_ctrl != null:
				halo_ctrl.pulse_happy()
		)
	)


## Arcade_01 Micro-Theater (Millennium Arcade Cabinet & Cozy Gaming TV Console):
## 1) Step up facing glowing screen with focused mouth & active joystick/gamepad motion
## 2) Mid-session Stage Clear cheer + happy halo pulse + twinkle emote -> resume match!
func _start_arcade_play_choreography(
	furn: InteractableFurniture,
	slot_idx: int,
	action_name: String,
	my_token: int
) -> void:
	var target_anchor: Vector3 = furn.get_action_anchor_global_position_for_slot(slot_idx)
	target_anchor.y = 0.0
	var target_yaw: float = furn.get_action_world_yaw_rad_for_slot(slot_idx)

	_fixed_interact_yaw = target_yaw
	_use_fixed_interact_yaw = true
	if foot_contact_shadow != null:
		foot_contact_shadow.visible = true
		foot_contact_shadow.position.y = 0.014

	var use_gamepad: bool = furn.glb_path.to_lower().contains("tv_console")
	furn.begin_interaction_effect(action_name)

	_tween_to_slot(global_position, target_anchor, target_yaw, 0.24, 0.0, func() -> void:
		if _interact_token != my_token or not _is_interacting:
			return
		_set_pose_mode("play_arcade")
		_play_idle_anim()
		if use_gamepad and gamepad_prop != null:
			gamepad_prop.visible = true
		if face_ctrl != null:
			face_ctrl.set_activity_mouth("focused")
		_schedule_arcade_victory_beat(my_token)
	)


func _schedule_arcade_victory_beat(my_token: int) -> void:
	_wait_scaled(2.8, my_token, func() -> void:
		if _interaction_pose_mode != "play_arcade":
			return
		if halo_ctrl != null:
			halo_ctrl.pulse_happy()
		if emote_fx != null:
			emote_fx.show_emote("twinkle", 1.8)
		if face_ctrl != null:
			face_ctrl.set_activity_mouth("happy")
		play_oneshot_anim("cheer", "greet", false)

		_wait_scaled(1.8, my_token, func() -> void:
			if _interaction_pose_mode != "play_arcade":
				return
			if face_ctrl != null:
				face_ctrl.set_activity_mouth("focused")
			_wait_scaled(2.4, my_token, func() -> void:
				if _interaction_pose_mode == "play_arcade":
					_schedule_arcade_victory_beat(my_token)
			)
		)
	)


## CoffeeBar_01 Micro-Theater (Schale Dual-Group Espresso Bar Station):
## 1) Operate espresso group head & pour-over for 1.8s with note emote
## 2) Lift steaming ceramic mug, turn 3/4 pleasantly toward room & savor fresh coffee!
func _start_coffee_bar_choreography(
	furn: InteractableFurniture,
	slot_idx: int,
	action_name: String,
	my_token: int
) -> void:
	var target_anchor: Vector3 = furn.get_action_anchor_global_position_for_slot(slot_idx)
	target_anchor.y = 0.0
	var yaw_face_bar: float = furn.get_action_world_yaw_rad_for_slot(slot_idx)
	var yaw_sip_turn: float = yaw_face_bar + deg_to_rad(-135.0)

	_fixed_interact_yaw = yaw_face_bar
	_use_fixed_interact_yaw = true
	if foot_contact_shadow != null:
		foot_contact_shadow.visible = true
		foot_contact_shadow.position.y = 0.014

	furn.begin_interaction_effect(action_name)

	_tween_to_slot(global_position, target_anchor, yaw_face_bar, 0.24, 0.0, func() -> void:
		if _interact_token != my_token or not _is_interacting:
			return
		_set_pose_mode("brew_coffee_prep")
		_play_idle_anim()
		if face_ctrl != null:
			face_ctrl.set_activity_mouth("focused")
		if emote_fx != null:
			emote_fx.show_emote("note", 1.5)

		_wait_scaled(1.8, my_token, func() -> void:
			if _interaction_pose_mode != "brew_coffee_prep":
				return
			if tea_mug_prop != null:
				tea_mug_prop.visible = true
			_fixed_interact_yaw = yaw_sip_turn
			_set_pose_mode("brew_coffee_sip")
			if face_ctrl != null:
				face_ctrl.set_activity_mouth("sip")
			if halo_ctrl != null:
				halo_ctrl.pulse_happy()
			if emote_fx != null:
				emote_fx.show_emote("note", 1.8)
			_schedule_coffee_aroma_beat(my_token)
		)
	)


func _schedule_coffee_aroma_beat(my_token: int) -> void:
	_wait_scaled(4.0, my_token, func() -> void:
		if _interaction_pose_mode != "brew_coffee_sip":
			return
		if halo_ctrl != null:
			halo_ctrl.pulse_happy()
		if emote_fx != null:
			emote_fx.show_emote("note" if _rng.randf() < 0.6 else "twinkle", 1.7)
		_schedule_coffee_aroma_beat(my_token)
	)


## TeaSet_01 Micro-Theater (Trinity 3-Tier Afternoon Tea & Cafe Bistro Dual-Slot):
## Students face each other across the pastry stand, alternating elegant tea sipping
## and sampling pastries with happy mouth + heart/twinkle emotes!
func _start_tea_party_choreography(
	furn: InteractableFurniture,
	slot_idx: int,
	action_name: String,
	my_token: int
) -> void:
	var target_anchor: Vector3 = furn.get_action_anchor_global_position_for_slot(slot_idx)
	var seated_tea: bool = target_anchor.y > 0.08
	if not seated_tea:
		target_anchor.y = 0.0
	elif target_anchor.y >= 0.30:
		target_anchor.y += _seated_height_correction()
	var target_yaw: float = furn.get_action_world_yaw_rad_for_slot(slot_idx)
	var duration: float = 0.36 if seated_tea else 0.26
	var arc_height: float = 0.16 if seated_tea else 0.0

	_fixed_interact_yaw = target_yaw
	_use_fixed_interact_yaw = true
	if foot_contact_shadow != null:
		foot_contact_shadow.visible = target_anchor.y < 0.25
		foot_contact_shadow.position.y = 0.014

	furn.begin_interaction_effect(action_name)

	_tween_to_slot(global_position, target_anchor, target_yaw, duration, arc_height, func() -> void:
		if _interact_token != my_token or not _is_interacting:
			return
		_set_pose_mode("tea_party")
		_play_idle_anim()
		if tea_mug_prop != null:
			tea_mug_prop.visible = true
		if face_ctrl != null:
			face_ctrl.set_activity_mouth("happy")
		if emote_fx != null:
			emote_fx.show_emote("heart", 1.8)
		if halo_ctrl != null:
			halo_ctrl.pulse_happy()
		_schedule_tea_party_cycle(my_token, true)
	)


func _schedule_tea_party_cycle(my_token: int, next_snack: bool) -> void:
	_wait_scaled(3.2, my_token, func() -> void:
		if _interaction_pose_mode != "tea_party":
			return
		if next_snack:
			if tea_mug_prop != null:
				tea_mug_prop.visible = false
			_snack_hold_mode = "left_hand"
			if snack_prop != null:
				snack_prop.visible = true
			if spoon_prop != null:
				spoon_prop.visible = true
			if face_ctrl != null:
				face_ctrl.set_activity_mouth("chew")
			if emote_fx != null:
				emote_fx.show_emote("twinkle", 1.8)
		else:
			_snack_hold_mode = "hidden"
			if snack_prop != null:
				snack_prop.visible = false
			if spoon_prop != null:
				spoon_prop.visible = false
			if tea_mug_prop != null:
				tea_mug_prop.visible = true
			if face_ctrl != null:
				face_ctrl.set_activity_mouth("sip")
			if emote_fx != null:
				emote_fx.show_emote("heart", 1.8)
			if halo_ctrl != null:
				halo_ctrl.pulse_happy()
		_schedule_tea_party_cycle(my_token, not next_snack)
	)


## Bookcase_01 Micro-Theater (Loaded Maple Bookcase & Dresser Cabinet):
## 1) Look up and pick a book from the shelves
## 2) Open hardcover book in both hands with focused reading posture + periodic note/twinkle insight!
func _start_bookcase_read_choreography(
	furn: InteractableFurniture,
	slot_idx: int,
	my_token: int
) -> void:
	var target_anchor: Vector3 = furn.get_action_anchor_global_position_for_slot(slot_idx)
	target_anchor.y = 0.0
	var yaw_face_shelf: float = furn.get_action_world_yaw_rad_for_slot(slot_idx)
	var yaw_read_turn: float = yaw_face_shelf + deg_to_rad(-145.0)

	_fixed_interact_yaw = yaw_face_shelf
	_use_fixed_interact_yaw = true
	if foot_contact_shadow != null:
		foot_contact_shadow.visible = true
		foot_contact_shadow.position.y = 0.014

	furn.begin_interaction_effect("read_book")

	_tween_to_slot(global_position, target_anchor, yaw_face_shelf, 0.24, 0.0, func() -> void:
		if _interact_token != my_token or not _is_interacting:
			return
		_set_pose_mode("read_book_pick")
		_play_idle_anim()
		if face_ctrl != null:
			face_ctrl.set_activity_mouth("focused")

		_wait_scaled(1.1, my_token, func() -> void:
			if _interaction_pose_mode != "read_book_pick":
				return
			_fixed_interact_yaw = yaw_read_turn
			if book_prop != null:
				book_prop.visible = true
			_set_pose_mode("read_book")
			if face_ctrl != null:
				face_ctrl.set_activity_mouth("focused")
			_schedule_reading_insight_beat(my_token)
		)
	)


func _schedule_reading_insight_beat(my_token: int) -> void:
	_wait_scaled(3.0, my_token, func() -> void:
		if _interaction_pose_mode != "read_book":
			return
		if emote_fx != null:
			emote_fx.show_emote("note" if _rng.randf() < 0.5 else "twinkle", 1.8)
		if halo_ctrl != null:
			halo_ctrl.pulse_happy()
		_schedule_reading_insight_beat(my_token)
	)


## Piano_01 Micro-Theater: Sit gracefully on piano bench -> alternate keys in "play_piano" -> floating "note" stream!
func _start_piano_play_choreography(
	furn: InteractableFurniture,
	slot_idx: int,
	action_name: String,
	my_token: int
) -> void:
	var target_anchor: Vector3 = furn.get_action_anchor_global_position_for_slot(slot_idx)
	var elevated: bool = target_anchor.y > 0.08
	if elevated:
		target_anchor.y += _seated_height_correction()
	var target_yaw: float = furn.get_action_world_yaw_rad_for_slot(slot_idx)

	_fixed_interact_yaw = target_yaw
	_use_fixed_interact_yaw = true
	if foot_contact_shadow != null:
		foot_contact_shadow.visible = not elevated
		foot_contact_shadow.position.y = 0.014

	furn.begin_interaction_effect(action_name)

	_tween_to_slot(global_position, target_anchor, target_yaw, 0.34 if elevated else 0.24, 0.16 if elevated else 0.0, func() -> void:
		if _interact_token != my_token or not _is_interacting:
			return
		_set_pose_mode("play_piano")
		_play_idle_anim()
		if face_ctrl != null:
			face_ctrl.set_activity_mouth("happy")
		if emote_fx != null:
			emote_fx.show_emote("note", 2.0)
		if halo_ctrl != null:
			halo_ctrl.pulse_happy()
		_schedule_piano_note_beat(my_token)
	)


func _schedule_piano_note_beat(my_token: int) -> void:
	_wait_scaled(2.6, my_token, func() -> void:
		if _interaction_pose_mode != "play_piano":
			return
		if emote_fx != null:
			emote_fx.show_emote("note", 1.9)
		if halo_ctrl != null:
			halo_ctrl.pulse_happy()
		_schedule_piano_note_beat(my_token)
	)


## Guitar_01 Micro-Theater: Stand facing amp/audience -> strap electric bass -> rhythmic strumming + "note"/"twinkle"!
func _start_guitar_play_choreography(
	furn: InteractableFurniture,
	slot_idx: int,
	action_name: String,
	my_token: int
) -> void:
	var target_anchor: Vector3 = furn.get_action_anchor_global_position_for_slot(slot_idx)
	target_anchor.y = 0.0
	var target_yaw: float = furn.get_action_world_yaw_rad_for_slot(slot_idx)

	_fixed_interact_yaw = target_yaw
	_use_fixed_interact_yaw = true
	if foot_contact_shadow != null:
		foot_contact_shadow.visible = true
		foot_contact_shadow.position.y = 0.014

	furn.begin_interaction_effect(action_name)

	_tween_to_slot(global_position, target_anchor, target_yaw, 0.24, 0.0, func() -> void:
		if _interact_token != my_token or not _is_interacting:
			return
		if guitar_prop != null:
			guitar_prop.visible = true
		_set_pose_mode("play_guitar")
		_play_idle_anim()
		if face_ctrl != null:
			face_ctrl.set_activity_mouth("happy")
		if emote_fx != null:
			emote_fx.show_emote("note", 1.9)
		if halo_ctrl != null:
			halo_ctrl.pulse_happy()
		_schedule_guitar_riff_beat(my_token)
	)


func _schedule_guitar_riff_beat(my_token: int) -> void:
	_wait_scaled(2.8, my_token, func() -> void:
		if _interaction_pose_mode != "play_guitar":
			return
		if emote_fx != null:
			emote_fx.show_emote("note" if _rng.randf() < 0.6 else "twinkle", 1.8)
		if halo_ctrl != null:
			halo_ctrl.pulse_happy()
		_schedule_guitar_riff_beat(my_token)
	)


## Easel_01 Micro-Theater: Stand before easel -> hold palette & paintbrush -> delicate canvas dabs + "twinkle"!
func _start_paint_art_choreography(
	furn: InteractableFurniture,
	slot_idx: int,
	action_name: String,
	my_token: int
) -> void:
	var target_anchor: Vector3 = furn.get_action_anchor_global_position_for_slot(slot_idx)
	target_anchor.y = 0.0
	var target_yaw: float = furn.get_action_world_yaw_rad_for_slot(slot_idx)

	_fixed_interact_yaw = target_yaw
	_use_fixed_interact_yaw = true
	if foot_contact_shadow != null:
		foot_contact_shadow.visible = true
		foot_contact_shadow.position.y = 0.014

	furn.begin_interaction_effect(action_name)

	_tween_to_slot(global_position, target_anchor, target_yaw, 0.24, 0.0, func() -> void:
		if _interact_token != my_token or not _is_interacting:
			return
		if paintbrush_prop != null:
			paintbrush_prop.visible = true
		if palette_prop != null:
			palette_prop.visible = true
		_set_pose_mode("paint_art")
		_play_idle_anim()
		if face_ctrl != null:
			face_ctrl.set_activity_mouth("focused")
		if emote_fx != null:
			emote_fx.show_emote("twinkle", 1.8)
		_schedule_paint_art_beat(my_token)
	)


func _schedule_paint_art_beat(my_token: int) -> void:
	_wait_scaled(3.2, my_token, func() -> void:
		if _interaction_pose_mode != "paint_art":
			return
		if emote_fx != null:
			emote_fx.show_emote("twinkle", 1.8)
		if halo_ctrl != null:
			halo_ctrl.pulse_happy()
		_schedule_paint_art_beat(my_token)
	)


## BikeRack_01 Micro-Theater: Lean over road bike -> hold silver wrench -> inspect & tune drivetrain + "twinkle"!
func _start_tune_bike_choreography(
	furn: InteractableFurniture,
	slot_idx: int,
	action_name: String,
	my_token: int
) -> void:
	var target_anchor: Vector3 = furn.get_action_anchor_global_position_for_slot(slot_idx)
	target_anchor.y = 0.0
	var target_yaw: float = furn.get_action_world_yaw_rad_for_slot(slot_idx)

	_fixed_interact_yaw = target_yaw
	_use_fixed_interact_yaw = true
	if foot_contact_shadow != null:
		foot_contact_shadow.visible = true
		foot_contact_shadow.position.y = 0.014

	furn.begin_interaction_effect(action_name)

	_tween_to_slot(global_position, target_anchor, target_yaw, 0.24, 0.0, func() -> void:
		if _interact_token != my_token or not _is_interacting:
			return
		if wrench_prop != null:
			wrench_prop.visible = true
		_set_pose_mode("tune_bike")
		_play_idle_anim()
		if face_ctrl != null:
			face_ctrl.set_activity_mouth("focused")
		if emote_fx != null:
			emote_fx.show_emote("twinkle", 1.8)
		_schedule_tune_bike_beat(my_token)
	)


func _schedule_tune_bike_beat(my_token: int) -> void:
	_wait_scaled(3.2, my_token, func() -> void:
		if _interaction_pose_mode != "tune_bike":
			return
		if emote_fx != null:
			emote_fx.show_emote("twinkle", 1.8)
		if halo_ctrl != null:
			halo_ctrl.pulse_happy()
		_schedule_tune_bike_beat(my_token)
	)


## Vanity_01 Micro-Theater: Sit on vanity stool -> tidy hair ornament before mirror -> sweet "heart"/"twinkle"!
func _start_groom_vanity_choreography(
	furn: InteractableFurniture,
	slot_idx: int,
	action_name: String,
	my_token: int
) -> void:
	var target_anchor: Vector3 = furn.get_action_anchor_global_position_for_slot(slot_idx)
	var elevated: bool = target_anchor.y > 0.08
	if elevated:
		target_anchor.y += _seated_height_correction()
	var target_yaw: float = furn.get_action_world_yaw_rad_for_slot(slot_idx)

	_fixed_interact_yaw = target_yaw
	_use_fixed_interact_yaw = true
	if foot_contact_shadow != null:
		foot_contact_shadow.visible = not elevated
		foot_contact_shadow.position.y = 0.014

	furn.begin_interaction_effect(action_name)

	_tween_to_slot(global_position, target_anchor, target_yaw, 0.34 if elevated else 0.24, 0.16 if elevated else 0.0, func() -> void:
		if _interact_token != my_token or not _is_interacting:
			return
		_set_pose_mode("groom_vanity")
		_play_idle_anim()
		if face_ctrl != null:
			face_ctrl.set_activity_mouth("happy")
		if emote_fx != null:
			emote_fx.show_emote("heart", 1.9)
		if halo_ctrl != null:
			halo_ctrl.pulse_happy()
		_schedule_groom_vanity_beat(my_token)
	)


func _schedule_groom_vanity_beat(my_token: int) -> void:
	_wait_scaled(3.0, my_token, func() -> void:
		if _interaction_pose_mode != "groom_vanity":
			return
		var show_heart: bool = _rng.randf() < 0.55
		if emote_fx != null:
			emote_fx.show_emote("heart" if show_heart else "twinkle", 1.8)
		if halo_ctrl != null:
			halo_ctrl.pulse_happy()
		_schedule_groom_vanity_beat(my_token)
	)


## Shelf_01 Micro-Theater: Face shop shelf/bakery rack -> carry Angel 24 basket -> inspect goods + "note"!
func _start_browse_shelf_choreography(
	furn: InteractableFurniture,
	slot_idx: int,
	action_name: String,
	my_token: int
) -> void:
	var target_anchor: Vector3 = furn.get_action_anchor_global_position_for_slot(slot_idx)
	target_anchor.y = 0.0
	var target_yaw: float = furn.get_action_world_yaw_rad_for_slot(slot_idx)

	_fixed_interact_yaw = target_yaw
	_use_fixed_interact_yaw = true
	if foot_contact_shadow != null:
		foot_contact_shadow.visible = true
		foot_contact_shadow.position.y = 0.014

	furn.begin_interaction_effect(action_name)

	_tween_to_slot(global_position, target_anchor, target_yaw, 0.24, 0.0, func() -> void:
		if _interact_token != my_token or not _is_interacting:
			return
		if basket_prop != null:
			basket_prop.visible = true
		_set_pose_mode("browse_shelf")
		_play_idle_anim()
		if face_ctrl != null:
			face_ctrl.set_activity_mouth("happy")
		if emote_fx != null:
			emote_fx.show_emote("note", 1.8)
		_schedule_browse_shelf_beat(my_token)
	)


func _schedule_browse_shelf_beat(my_token: int) -> void:
	_wait_scaled(3.2, my_token, func() -> void:
		if _interaction_pose_mode != "browse_shelf":
			return
		if emote_fx != null:
			emote_fx.show_emote("note", 1.8)
		if halo_ctrl != null:
			halo_ctrl.pulse_happy()
		_schedule_browse_shelf_beat(my_token)
	)


## Checkout_01 Micro-Theater: Face register counter -> polite forward exchange & friendly nod + "twinkle"!
func _start_shop_checkout_choreography(
	furn: InteractableFurniture,
	slot_idx: int,
	action_name: String,
	my_token: int
) -> void:
	var target_anchor: Vector3 = furn.get_action_anchor_global_position_for_slot(slot_idx)
	target_anchor.y = 0.0
	var target_yaw: float = furn.get_action_world_yaw_rad_for_slot(slot_idx)

	_fixed_interact_yaw = target_yaw
	_use_fixed_interact_yaw = true
	if foot_contact_shadow != null:
		foot_contact_shadow.visible = true
		foot_contact_shadow.position.y = 0.014

	furn.begin_interaction_effect(action_name)

	_tween_to_slot(global_position, target_anchor, target_yaw, 0.24, 0.0, func() -> void:
		if _interact_token != my_token or not _is_interacting:
			return
		_set_pose_mode("shop_checkout")
		_play_idle_anim()
		if face_ctrl != null:
			face_ctrl.set_activity_mouth("happy")
		if emote_fx != null:
			emote_fx.show_emote("twinkle", 1.8)
		if halo_ctrl != null:
			halo_ctrl.pulse_happy()
		_schedule_shop_checkout_beat(my_token)
	)


func _schedule_shop_checkout_beat(my_token: int) -> void:
	_wait_scaled(3.2, my_token, func() -> void:
		if _interaction_pose_mode != "shop_checkout":
			return
		if emote_fx != null:
			emote_fx.show_emote("twinkle", 1.8)
		if halo_ctrl != null:
			halo_ctrl.pulse_happy()
		_schedule_shop_checkout_beat(my_token)
	)


## Fitness_01 Micro-Theater: Stand on yoga mat -> rhythmic overhead stretch & side sway + energetic "twinkle"!
func _start_stretch_exercise_choreography(
	furn: InteractableFurniture,
	slot_idx: int,
	action_name: String,
	my_token: int
) -> void:
	var target_anchor: Vector3 = furn.get_action_anchor_global_position_for_slot(slot_idx)
	target_anchor.y = 0.0
	var target_yaw: float = furn.get_action_world_yaw_rad_for_slot(slot_idx)

	_fixed_interact_yaw = target_yaw
	_use_fixed_interact_yaw = true
	if foot_contact_shadow != null:
		foot_contact_shadow.visible = true
		foot_contact_shadow.position.y = 0.014

	furn.begin_interaction_effect(action_name)

	_tween_to_slot(global_position, target_anchor, target_yaw, 0.24, 0.0, func() -> void:
		if _interact_token != my_token or not _is_interacting:
			return
		_set_pose_mode("stretch_exercise")
		_play_idle_anim()
		if face_ctrl != null:
			face_ctrl.set_activity_mouth("happy")
		if emote_fx != null:
			emote_fx.show_emote("twinkle", 1.8)
		if halo_ctrl != null:
			halo_ctrl.pulse_happy()
		_schedule_stretch_exercise_beat(my_token)
	)


func _schedule_stretch_exercise_beat(my_token: int) -> void:
	_wait_scaled(3.0, my_token, func() -> void:
		if _interaction_pose_mode != "stretch_exercise":
			return
		if emote_fx != null:
			emote_fx.show_emote("twinkle", 1.8)
		if halo_ctrl != null:
			halo_ctrl.pulse_happy()
		_schedule_stretch_exercise_beat(my_token)
	)


func _wait_scaled(real_sec: float, my_token: int, callback: Callable, duration_scale: float = 1.0) -> void:
	if not is_inside_tree():
		return
	var dur: float = maxf(real_sec / maxf(time_scale, 0.5), 0.12) * duration_scale
	var t: SceneTreeTimer = get_tree().create_timer(dur)
	t.timeout.connect(func() -> void:
		if _interact_token == my_token and _is_interacting:
			callback.call()
	)


func exit_furniture_interaction(on_done: Callable = Callable()) -> void:
	if on_done.is_valid():
		_pending_exit_callback = on_done
	if _is_exiting_furniture:
		return

	_is_exiting_furniture = true
	_is_interacting = false
	_is_moving = false
	velocity = Vector3.ZERO
	_interact_token += 1
	var my_token: int = _interact_token
	if _hop_tween != null and _hop_tween.is_valid():
		_hop_tween.kill()
		_hop_tween = null
	_is_transitioning = false

	var prev_furn: InteractableFurniture = _engaged_furniture
	var prev_pose: String = _interaction_pose_mode
	_use_fixed_interact_yaw = false
	_hide_all_props()

	if face_ctrl != null:
		face_ctrl.set_clip_driven(false)
		face_ctrl.set_activity_mouth("none")
	if halo_ctrl != null:
		halo_ctrl.set_sleeping(false)
	if emote_fx != null:
		emote_fx.set_continuous_zzz(false)

	if not _is_on_furniture or not is_instance_valid(prev_furn):
		if absf(global_position.y) > 0.04:
			var floor_pos: Vector3 = global_position
			floor_pos.y = 0.0
			_finish_furniture_dismount(floor_pos, my_token)
		else:
			global_position.y = 0.0
			_complete_furniture_exit()
		return

	var end_pos: Vector3 = _exit_floor_pos
	end_pos.y = 0.0
	var free_floor: Vector3 = find_clear_floor_position(end_pos, 0.90)
	if free_floor.is_finite():
		end_pos = free_floor

	if prev_furn.furniture_id == "Bed_01":
		_bed_settle_elapsed = -1.0
		_bed_settle_offset_y = 0.0
		if prev_furn.get_quilt_interactive() != null:
			_exit_bed_interaction(prev_furn, end_pos, my_token, prev_pose)
			return

	if prev_furn.furniture_id == "Desk_01" and not prev_furn._desk_chair_parts.is_empty():
		prev_furn.return_desk_pencil()
		prev_furn.slide_desk_chair_to(InteractableFurniture.DESK_CHAIR_PULL_OFFSET_Z, 0.26 * _choreography_scale())
		var base_anchor: Vector3 = prev_furn.get_action_anchor_global_position_for_slot(maxi(_engaged_slot_idx, 0))
		base_anchor.y += _seated_height_correction()
		var chair_slide_delta: float = (
			InteractableFurniture.DESK_CHAIR_PULL_OFFSET_Z
			- InteractableFurniture.DESK_CHAIR_SEATED_OFFSET_Z
		)
		var pulled_pos: Vector3 = base_anchor + prev_furn.global_transform.basis.z * chair_slide_delta
		_set_pose_mode("sit_desk")
		_tween_to_slot(global_position, pulled_pos, rotation.y, 0.26, 0.0, func() -> void:
			if _interact_token != my_token:
				return
			_finish_furniture_dismount(end_pos, my_token, _complete_furniture_exit.bind(_celebrate_desk_dismount))
		)
		return

	_finish_furniture_dismount(end_pos, my_token)


func _exit_bed_interaction(
	prev_furn: InteractableFurniture,
	end_pos: Vector3,
	my_token: int,
	prev_pose: String
) -> void:
	var yaw_face_bed: float = prev_furn.rotation.y + deg_to_rad(-90.0)
	var was_lying_down: bool = prev_pose == "sleep_bed" or prev_pose == "bed_pull_quilt"
	if not was_lying_down:
		if absf(global_position.y) > 0.04:
			_finish_furniture_dismount(end_pos, my_token)
		else:
			global_position.y = 0.0
			_complete_furniture_exit()
		return

	if not is_inside_tree():
		_finish_furniture_dismount(end_pos, my_token)
		return

	prev_furn.set_bed_quilt_state("open", 0.38 * _choreography_scale())
	prev_furn.set_bed_body_weight(true, true, 0.25 * _choreography_scale())
	_set_pose_mode("bed_pull_quilt")

	var open_wait: float = maxf(0.32 / maxf(time_scale, 0.5), 0.12) * _choreography_scale()
	var open_timer: SceneTreeTimer = get_tree().create_timer(open_wait)
	open_timer.timeout.connect(func() -> void:
		if _interact_token != my_token:
			return
		if not is_instance_valid(prev_furn):
			_finish_furniture_dismount(end_pos, my_token)
			return
		prev_furn.set_bed_body_weight(false, false, 0.36 * _choreography_scale())
		var edge_pos: Vector3 = prev_furn.global_transform * Vector3(0.42, 0.22, -0.06)
		var edge_yaw: float = prev_furn.rotation.y + deg_to_rad(90.0)
		_set_pose_mode("stretch_wake")
		_tween_to_slot(global_position, edge_pos, edge_yaw, 0.34, 0.14, func() -> void:
			if _interact_token != my_token:
				return
			if emote_fx != null:
				emote_fx.show_emote("twinkle", 1.3)
			if halo_ctrl != null:
				halo_ctrl.pulse_happy()
			var wake_duration: float = maxf(0.58 / maxf(time_scale, 0.5), 0.16) * _choreography_scale()
			var wake_timer: SceneTreeTimer = get_tree().create_timer(wake_duration)
			wake_timer.timeout.connect(func() -> void:
				if _interact_token != my_token:
					return
				_finish_furniture_dismount(end_pos, my_token, _tidy_bed_after_dismount.bind(yaw_face_bed, my_token))
			)
		)
	)


func _tidy_bed_after_dismount(yaw: float, my_token: int) -> void:
	if _pending_exit_callback.is_valid() or not is_inside_tree():
		_complete_furniture_exit()
		return
	if is_instance_valid(_engaged_furniture):
		_engaged_furniture.set_bed_quilt_state("flat", 0.48 * _choreography_scale())
	_fixed_interact_yaw = yaw
	_use_fixed_interact_yaw = true
	_set_pose_mode("bed_peel_quilt")
	_play_idle_anim()
	var duration: float = maxf(0.36 / maxf(time_scale, 0.5), 0.12) * _choreography_scale()
	var timer: SceneTreeTimer = get_tree().create_timer(duration)
	timer.timeout.connect(func() -> void:
		if _interact_token == my_token:
			_complete_furniture_exit()
	)


func _finish_furniture_dismount(end_pos: Vector3, my_token: int, on_landed: Callable = Callable()) -> void:
	_set_pose_mode("stand")

	var start_pos: Vector3 = global_position
	var need_hop: bool = start_pos.y > 0.08
	var exit_yaw: float = rotation.y
	var to_exit: Vector3 = end_pos - start_pos
	to_exit.y = 0.0
	if to_exit.length() > 0.08:
		exit_yaw = atan2(to_exit.x, to_exit.z)

	var duration: float = maxf(0.32 if need_hop else 0.24,
		start_pos.distance_to(end_pos) / maxf(1.2, _move_speed * walk_pace_scale))
	_tween_to_slot(start_pos, end_pos, exit_yaw, duration, 0.18 if need_hop else 0.0, func() -> void:
		if _interact_token != my_token:
			return
		if on_landed.is_valid():
			on_landed.call()
		else:
			_complete_furniture_exit()
	)


func _complete_furniture_exit(local_cb: Callable = Callable()) -> void:
	var pending: Callable = _pending_exit_callback
	_pending_exit_callback = Callable()
	_is_exiting_furniture = false
	release_furniture_if_any()
	_set_ground_collision(true)
	_use_fixed_interact_yaw = false
	_set_pose_mode("stand")
	if foot_contact_shadow != null:
		foot_contact_shadow.visible = true
		foot_contact_shadow.position.y = 0.014
	_play_idle_anim()
	if pending.is_valid():
		pending.call()
	if local_cb.is_valid() and local_cb != pending:
		local_cb.call()


func _celebrate_desk_dismount() -> void:
	if _is_moving or is_transitioning() or _rng.randf() >= 0.55:
		return
	if emote_fx != null:
		emote_fx.show_emote("twinkle", 1.6)
	if halo_ctrl != null:
		halo_ctrl.pulse_happy()
	play_oneshot_anim("cheer", "react", false)


func _choreography_scale() -> float:
	return clampf(choreography_pace_scale, 0.5, 3.0)


func _seated_height_correction() -> float:
	# The seat is fixed while the height of a character's folded hips scales with the model.
	return (1.02 - _body_height) * 0.28


func _tween_to_slot(
	from_pos: Vector3,
	to_pos: Vector3,
	target_yaw: float,
	duration: float,
	arc_height: float,
	on_complete: Callable,
	check_clearance: bool = false
) -> void:
	if _hop_tween != null and _hop_tween.is_valid():
		_hop_tween.kill()
		_hop_tween = null

	if not is_inside_tree() or duration <= 0.0:
		_is_transitioning = false
		global_position = to_pos
		rotation.y = target_yaw
		if on_complete.is_valid():
			on_complete.call()
		return

	_is_transitioning = true
	var scaled_duration: float = duration * _choreography_scale()
	var start_yaw: float = rotation.y
	var delta_yaw: float = angle_difference(start_yaw, target_yaw)

	_hop_tween = create_tween()
	_hop_tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_hop_tween.set_trans(Tween.TRANS_CUBIC)
	_hop_tween.set_ease(Tween.EASE_IN_OUT)
	_hop_tween.tween_method(func(t: float) -> void:
		var p: Vector3 = from_pos.lerp(to_pos, t)
		p.y += sin(t * PI) * arc_height
		if not check_clearance or _body_route_is_clear(global_position, p):
			global_position = p
		rotation.y = start_yaw + delta_yaw * t
	, 0.0, 1.0, scaled_duration)
	_hop_tween.finished.connect(func() -> void:
		_is_transitioning = false
		if not check_clearance or _body_route_is_clear(global_position, to_pos):
			global_position = to_pos
		rotation.y = target_yaw
		if on_complete.is_valid():
			on_complete.call()
	)


func set_idle() -> void:
	if is_being_held:
		return
	_pending_arrival_callback = Callable()
	_route_after_landing = Callable()
	if _navigation_landing_pending:
		_floor_landing_active = false
	if _is_exiting_furniture:
		_pending_exit_callback = Callable()
		_is_moving = false
		_release_reservation()
		return
	_is_moving = false
	_walk_speed_blend = 0.0
	_walk_last_horiz_speed = 0.0
	_release_reservation()
	_current_action = "idle"
	_current_target_id = ""
	_idle_stand_timer = 0.0
	velocity = Vector3.ZERO

	if _is_on_furniture or _engaged_furniture != null:
		_is_interacting = false
		exit_furniture_interaction()
	else:
		_is_interacting = false
		_use_fixed_interact_yaw = false
		_has_face_target = false
		_set_pose_mode("stand")
		if _walk_speed_norm > 0.001 or absf(_walk_turn_bank) > 0.001:
			_walk_rig_sync_active = true
		_hide_all_props()
		if face_ctrl != null:
			face_ctrl.set_clip_driven(false)
			face_ctrl.set_activity_mouth("none")
		_play_idle_anim()


func _resolve_rig_pose_mode(mode: String) -> String:
	match mode:
		"play_arcade":
			return "fridge_reach"
		"brew_coffee_prep", "read_book_pick", "whiteboard_study":
			return "fridge_open"
		"brew_coffee_sip":
			return "eat_pudding"
		"tea_party":
			return "sofa_drink_tea" if global_position.y > 0.08 else "eat_pudding"
		"read_book":
			return "fridge_close"
		"play_piano", "play_guitar", "paint_art", "tune_bike", "groom_vanity", "browse_shelf", "shop_checkout", "stretch_exercise":
			return mode
		_:
			return mode


func _set_pose_mode(mode: String) -> void:
	_interaction_pose_mode = mode
	if motion_rig != null:
		motion_rig.pose_mode = _resolve_rig_pose_mode(mode)
	_set_sleep_body_shadows_suppressed(mode == "sleep_bed")

	var h_scale: float = _body_height / 1.02
	if bubble_anchor != null:
		match mode:
			"sleep_bed", "bed_pull_quilt":
				bubble_anchor.position = Vector3(0.0, 0.72 * h_scale, -0.42)
			"sit_desk", "desk_write", "desk_drowse", "sit_sofa", "sofa_drink_tea", "play_phone", "sit_bed_edge", "stretch_wake", "play_piano", "groom_vanity":
				bubble_anchor.position = Vector3(0.0, 1.18 * h_scale, 0.0)
			"held_dangle":
				bubble_anchor.position = Vector3(0.0, 1.24 * h_scale, 0.0)
			_:
				bubble_anchor.position = Vector3(0.0, 1.28 * h_scale, 0.0)

	if emote_fx != null:
		match mode:
			"sleep_bed", "bed_pull_quilt":
				emote_fx.set_anchor_local(Vector3(0.10, 0.56, -0.46))
			_:
				emote_fx.set_anchor_local(Vector3(0.24, 0.98, 0.06))


func _hide_all_props() -> void:
	_snack_hold_mode = "hidden"
	if phone_prop != null:
		phone_prop.visible = false
	if snack_prop != null:
		snack_prop.visible = false
	if spoon_prop != null:
		spoon_prop.visible = false
	if pencil_prop != null:
		pencil_prop.visible = false
	if tea_mug_prop != null:
		tea_mug_prop.visible = false
	if book_prop != null:
		book_prop.visible = false
	if gamepad_prop != null:
		gamepad_prop.visible = false
	if guitar_prop != null:
		guitar_prop.visible = false
	if paintbrush_prop != null:
		paintbrush_prop.visible = false
	if palette_prop != null:
		palette_prop.visible = false
	if wrench_prop != null:
		wrench_prop.visible = false
	if basket_prop != null:
		basket_prop.visible = false
	if umbrella_prop != null and not _umbrella_active:
		umbrella_prop.visible = false


func set_umbrella_active(active: bool, custom_color: Color = Color.TRANSPARENT) -> void:
	_umbrella_active = active
	if motion_rig != null:
		motion_rig.walk_holding_umbrella = _umbrella_active
	if umbrella_prop == null:
		return
	if active:
		if custom_color.a > 0.001:
			_HandheldPropsLib.tint_umbrella_prop(umbrella_prop, custom_color)
		umbrella_prop.visible = true
		_sync_umbrella_prop_pose()
	else:
		umbrella_prop.visible = false


func is_umbrella_active() -> bool:
	return _umbrella_active


func _play_idle_anim() -> void:
	if face_ctrl != null:
		face_ctrl.set_clip_driven(false)
	if anim_player != null and not idle_anim_name.is_empty():
		if anim_player.current_animation != idle_anim_name or not anim_player.is_playing():
			anim_player.play(idle_anim_name, 0.22)
		anim_player.speed_scale = maxf(1.0, time_scale * 0.65)


func _play_walk_anim(ref_speed_override: float = -1.0) -> void:
	if face_ctrl != null:
		face_ctrl.set_clip_driven(false)
	if anim_player != null and not walk_anim_name.is_empty():
		if anim_player.current_animation != walk_anim_name or not anim_player.is_playing():
			anim_player.play(walk_anim_name, 0.16)
		var ref_speed: float = ref_speed_override
		if ref_speed < 0.0:
			ref_speed = (
				_walk_last_horiz_speed
				if _walk_last_horiz_speed > 0.02
				else _move_speed * maxf(0.15, walk_pace_scale) * maxf(_walk_speed_blend, 0.15) * maxf(time_scale, 0.5)
			)
		anim_player.speed_scale = clampf(ref_speed / 0.56, 0.72, 2.05)


func _play_pickup_anim() -> void:
	if anim_player == null:
		return
	var clip: String = pickup_anim_name if not pickup_anim_name.is_empty() else idle_anim_name
	if not clip.is_empty():
		anim_player.play(clip, 0.14)
		anim_player.speed_scale = 1.0


func _update_contact_shadow_height() -> void:
	if foot_contact_shadow == null:
		return
	if is_being_held:
		foot_contact_shadow.visible = true
		foot_contact_shadow.position = Vector3(0.0, -global_position.y + 0.014, 0.0)
		var shrink: float = clampf(1.0 - global_position.y * 0.45, 0.62, 1.0)
		foot_contact_shadow.scale = Vector3(shrink, 1.0, shrink)
	else:
		foot_contact_shadow.position = Vector3(0.0, 0.014, 0.0)
		foot_contact_shadow.scale = Vector3.ONE


# =============================================================================
# Frame Sync: Handheld Props + Locomotion + Friend Idle Awareness
# =============================================================================
func _process(_delta: float) -> void:
	_sync_held_props_to_live_hands()


func _sync_held_props_to_live_hands() -> void:
	var has_live_hands: bool = false
	var left_hand: Vector3 = Vector3.ZERO
	var right_hand: Vector3 = Vector3.ZERO
	if motion_rig != null:
		var hands: PackedVector3Array = motion_rig.get_synced_hand_positions()
		if hands.size() == 2:
			has_live_hands = true
			left_hand = hands[0]
			right_hand = hands[1]

	if umbrella_prop != null and umbrella_prop.visible:
		_sync_umbrella_prop_pose(has_live_hands, right_hand)

	if not has_live_hands:
		return
	var midpoint: Vector3 = (left_hand + right_hand) * 0.5

	var char_basis: Basis = global_transform.basis.orthonormalized()
	var left: Vector3 = char_basis.x
	var up: Vector3 = Vector3.UP
	var fwd: Vector3 = char_basis.z

	# 1. Glowing Pastel Smartphone between live palms, screen (-Z) pitched up +28 deg toward eyes
	if phone_prop != null and phone_prop.visible:
		phone_prop.global_position = midpoint + fwd * 0.08 + up * 0.03
		phone_prop.global_basis = char_basis * Basis.from_euler(Vector3(deg_to_rad(28.0), 0.0, 0.0))

	# 2. Caramel Pudding Plate kept strictly level in both hands or resting on left palm
	if snack_prop != null and snack_prop.visible:
		if _snack_hold_mode == "both_hands":
			snack_prop.global_position = midpoint + fwd * 0.05
		else:
			snack_prop.global_position = left_hand + fwd * 0.035 + up * 0.018
		snack_prop.global_basis = char_basis

	# 3. Silver Dessert Spoon in live right hand, bowl (+X) angled cleanly inward & forward toward mouth/pudding
	if spoon_prop != null and spoon_prop.visible:
		var scoop: float = (sin(_proc_time * 3.8) + 1.0) * 0.5
		var spoon_tilt_z: float = lerpf(-10.0, 16.0, scoop)
		spoon_prop.global_position = right_hand + fwd * 0.025 + up * 0.01
		spoon_prop.global_basis = char_basis * Basis.from_euler(Vector3(0.0, deg_to_rad(-24.0), deg_to_rad(spoon_tilt_z)))

	# 4. Study Pencil gripped in live right hand with graphite tip (-Y) angled forward-inward onto desk notebook
	if pencil_prop != null and pencil_prop.visible:
		pencil_prop.global_position = right_hand + fwd * 0.02 + up * 0.002
		pencil_prop.global_basis = char_basis * Basis.from_euler(Vector3(deg_to_rad(-36.0), 0.0, deg_to_rad(18.0)))

	# 5. Ceramic Tea Mug held upright in live right hand with handle oriented into right grip
	if tea_mug_prop != null and tea_mug_prop.visible:
		tea_mug_prop.global_position = right_hand + fwd * 0.034 + left * 0.018 - up * 0.008
		tea_mug_prop.global_basis = char_basis * Basis.from_euler(Vector3(deg_to_rad(-6.0), deg_to_rad(155.0), 0.0))

	# 6. Open Hardcover Book held cleanly between both hands angled up toward eyes
	if book_prop != null and book_prop.visible:
		book_prop.global_position = midpoint + fwd * 0.075 + up * 0.025
		book_prop.global_basis = char_basis * Basis.from_euler(Vector3(deg_to_rad(32.0), 0.0, 0.0))

	# 7. Millennium Gamepad gripped between both hands facing forward
	if gamepad_prop != null and gamepad_prop.visible:
		gamepad_prop.global_position = midpoint + fwd * 0.065 + up * 0.010
		gamepad_prop.global_basis = char_basis * Basis.from_euler(Vector3(deg_to_rad(18.0), 0.0, 0.0))

	# 8. Electric Bass slung diagonally across chest between right strumming & left fretting hands
	if guitar_prop != null and guitar_prop.visible:
		var groove_tilt: float = sin(_proc_time * 4.2) * 3.0
		guitar_prop.global_position = right_hand.lerp(left_hand, 0.36) + fwd * 0.085 - up * 0.015
		guitar_prop.global_basis = char_basis * Basis.from_euler(Vector3(deg_to_rad(-8.0), deg_to_rad(-10.0), deg_to_rad(22.0 + groove_tilt)))

	# 9. Artist Paintbrush in live right hand, cobalt tip (+Y) pointed cleanly forward onto canvas
	if paintbrush_prop != null and paintbrush_prop.visible:
		var brush_dab: float = sin(_proc_time * 5.6) * 5.0
		paintbrush_prop.global_position = right_hand + fwd * 0.024 + up * 0.008
		paintbrush_prop.global_basis = char_basis * Basis.from_euler(Vector3(deg_to_rad(68.0 + brush_dab), deg_to_rad(-10.0), deg_to_rad(-12.0)))

	# 10. Oval Paint Palette cradled gently on live left palm
	if palette_prop != null and palette_prop.visible:
		palette_prop.global_position = left_hand + fwd * 0.045 + left * 0.016 + up * 0.012
		palette_prop.global_basis = char_basis * Basis.from_euler(Vector3(deg_to_rad(14.0), deg_to_rad(18.0), deg_to_rad(-8.0)))

	# 11. Silver Miniature Wrench in live right hand twisting rhythmically against road bike
	if wrench_prop != null and wrench_prop.visible:
		var wrench_twist: float = sin(_proc_time * 4.8) * 16.0
		wrench_prop.global_position = right_hand + fwd * 0.028 + up * 0.005
		wrench_prop.global_basis = char_basis * Basis.from_euler(Vector3(deg_to_rad(78.0), 0.0, deg_to_rad(wrench_twist)))

	# 12. Angel 24 Sky-Blue Shopping Basket hanging naturally from live left hand
	if basket_prop != null and basket_prop.visible:
		var basket_sway: float = sin(_proc_time * 2.2) * 3.5
		var yaw_basis: Basis = Basis(Vector3.UP, rotation.y)
		basket_prop.global_position = left_hand - up * 0.015 + left * 0.020 + fwd * 0.020
		basket_prop.global_basis = yaw_basis * Basis.from_euler(Vector3(deg_to_rad(basket_sway), deg_to_rad(10.0), deg_to_rad(-4.0)))


func _sync_umbrella_prop_pose(has_live_hand: bool = false, right_hand_pos: Vector3 = Vector3.ZERO) -> void:
	if umbrella_prop == null or not umbrella_prop.visible or not is_inside_tree():
		return
	var yaw_basis: Basis = Basis(Vector3.UP, rotation.y)
	var up: Vector3 = Vector3.UP
	var left: Vector3 = yaw_basis.x
	var grip_pos: Vector3
	if has_live_hand:
		grip_pos = right_hand_pos + up * 0.04 + left * -0.02
	else:
		var live_right: Vector3 = Vector3.ZERO
		var got_live: bool = false
		if motion_rig != null:
			var live_hands: PackedVector3Array = motion_rig.get_synced_hand_positions()
			if live_hands.size() == 2:
				live_right = live_hands[1]
				got_live = true
		if got_live:
			grip_pos = live_right + up * 0.04 + left * -0.02
		else:
			grip_pos = global_position + yaw_basis * Vector3(-0.18, 0.48, 0.05)
	umbrella_prop.global_position = grip_pos
	# Keep umbrella shaft upright with character yaw and 6 deg gentle backward tilt.
	umbrella_prop.global_basis = yaw_basis * Basis.from_euler(Vector3(deg_to_rad(-6.0), 0.0, 0.0))


func _physics_process(delta: float) -> void:
	var scaled_dt: float = delta * time_scale
	_proc_time += scaled_dt
	if motion_rig != null:
		motion_rig.anim_time = _proc_time

	if _pat_bounce_timer > 0.0:
		_pat_bounce_timer = maxf(0.0, _pat_bounce_timer - delta)

	if _bed_settle_elapsed >= 0.0:
		if _interaction_pose_mode == "bed_pull_quilt" or _interaction_pose_mode == "sleep_bed":
			_bed_settle_elapsed += delta
			if _bed_settle_elapsed >= BED_SETTLE_DURATION:
				_bed_settle_elapsed = -1.0
				_bed_settle_offset_y = 0.0
			else:
				var u_s: float = _bed_settle_elapsed / BED_SETTLE_DURATION
				var fade_out: float = 1.0 - smoothstep(0.82, 1.0, u_s)
				_bed_settle_offset_y = (-0.022 / 0.49) * sin(u_s * PI * 1.65) * exp(-u_s * 2.6) * fade_out
		else:
			_bed_settle_elapsed = -1.0
			_bed_settle_offset_y = 0.0

	if is_being_held:
		if _walk_rig_sync_active:
			_walk_speed_norm = 0.0
			_walk_turn_bank = 0.0
			_walk_rig_sync_active = false
			_sync_motion_rig_walk_state()
		_apply_procedural_motion(delta)
		return

	if _is_transitioning:
		_pose_body.collision_layer = 0
		_decay_walk_gait_state(delta)
		_apply_procedural_motion(delta)
		return

	if _is_moving:
		_idle_stand_timer = 0.0
		_step_walk(delta)
	else:
		_decay_walk_gait_state(delta)
		if _use_fixed_interact_yaw:
			rotation.y = lerp_angle(rotation.y, _fixed_interact_yaw, clampf(delta * 9.0, 0.0, 1.0))
		elif _is_idle_standing():
			_update_friend_idle_awareness(delta)
		elif _has_face_target:
			var to_face: Vector3 = _face_target_pos - global_position
			to_face.y = 0.0
			if to_face.length() > 0.05:
				_smooth_face_direction(to_face.normalized(), delta * 8.0)

	_apply_procedural_motion(delta)
	if _is_on_furniture:
		_update_furniture_pose_collision()


func _sync_motion_rig_walk_state() -> void:
	if motion_rig == null:
		return
	motion_rig.walk_cycle_phase = _walk_cycle_phase
	motion_rig.walk_speed_norm = _walk_speed_norm
	motion_rig.walk_turn_bank = _walk_turn_bank
	motion_rig.walk_holding_umbrella = _umbrella_active


func _decay_walk_gait_state(delta: float) -> void:
	if _interaction_pose_mode == "walk" and not _is_interacting and not _is_on_furniture:
		_set_pose_mode("stand")
	if not _walk_rig_sync_active:
		return
	var decay: float = clampf(delta * 14.0, 0.0, 1.0)
	_walk_speed_norm = lerpf(_walk_speed_norm, 0.0, decay)
	if _walk_speed_norm < 0.002:
		_walk_speed_norm = 0.0
	_walk_turn_bank = lerpf(_walk_turn_bank, 0.0, decay)
	if absf(_walk_turn_bank) < 0.002:
		_walk_turn_bank = 0.0
	_walk_last_horiz_speed = 0.0
	_sync_motion_rig_walk_state()
	if _walk_speed_norm <= 0.0 and _walk_turn_bank == 0.0:
		_walk_rig_sync_active = false


func _step_walk(delta: float) -> void:
	if is_instance_valid(_reserved_furniture) and not _reserved_furniture.is_inside_tree():
		_finish_walk(false)
		return
	if _last_path_points.is_empty() and not _compute_navigation_path():
		_nav_stall_time += delta
		if _nav_stall_time > 1.25:
			_finish_walk(false)
		return

	var to_target: Vector3 = _nav_target_pos - global_position
	to_target.y = 0.0
	var target_distance: float = to_target.length()
	if target_distance <= ARRIVAL_DISTANCE and _path_waypoint_idx == _last_path_points.size() - 1 and _nav_detour.is_empty():
		_finish_walk(true)
		return
	var waypoint: Vector3 = _last_path_points[_path_waypoint_idx]
	if not _nav_detour.is_empty():
		if global_position.distance_to(_nav_detour[0]) <= 0.055:
			_nav_detour.remove_at(0)
		if not _nav_detour.is_empty():
			waypoint = _nav_detour[0]
	var remaining: Vector3 = waypoint - global_position
	remaining.y = 0.0
	if _nav_detour.is_empty() and remaining.length() <= 0.045 and _path_waypoint_idx < _last_path_points.size() - 1:
		_path_waypoint_idx += 1
		waypoint = _last_path_points[_path_waypoint_idx]
		remaining = waypoint - global_position
		remaining.y = 0.0
	var origin: Vector3 = global_position
	var target_blend: float = 1.0
	if _path_waypoint_idx == _last_path_points.size() - 1 and _nav_detour.is_empty():
		target_blend = lerpf(0.35, 1.0, smoothstep(ARRIVAL_DISTANCE, 0.38, target_distance))
	_walk_speed_blend = move_toward(_walk_speed_blend, target_blend, delta * 0.85 / 0.24)
	var effective_speed: float = _move_speed * maxf(0.15, walk_pace_scale) * _walk_speed_blend * maxf(0.0, time_scale)
	var step: Vector3 = remaining.limit_length(effective_speed * delta)
	var contact: KinematicCollision3D = move_and_collide(step)
	if contact != null:
		var collider: Node = contact.get_collider() as Node
		var blocker: ChibiAgent = collider as ChibiAgent
		if blocker == null and collider != null:
			blocker = collider.get_parent() as ChibiAgent
		if blocker != null and _nav_detour.is_empty() and _try_detour(blocker, remaining.normalized()):
			_play_walk_anim(effective_speed)
			return
		var slide: Vector3 = contact.get_remainder().slide(contact.get_normal())
		slide.y = 0.0
		if slide.length_squared() > 0.000001:
			move_and_collide(slide)
	var safe_dt: float = maxf(delta, 0.0001)
	var horiz_delta: Vector3 = global_position - origin
	horiz_delta.y = 0.0
	var horiz_dist: float = horiz_delta.length()
	velocity = (global_position - origin) / safe_dt
	var horiz_speed: float = horiz_dist / safe_dt
	_walk_last_horiz_speed = horiz_speed
	var ref_speed: float = horiz_speed if horiz_dist > 0.0005 else effective_speed
	_play_walk_anim(ref_speed)

	_walk_cycle_time += horiz_dist / _move_speed
	_walk_cycle_phase += (horiz_dist / WALK_STRIDE_CYCLE_METERS) * TAU
	if _walk_cycle_phase > 1000000.0:
		_walk_cycle_phase = fposmod(_walk_cycle_phase, TAU)

	var speed_ref_norm: float = maxf(0.85 * maxf(time_scale, 0.5), 0.25)
	var target_speed_norm: float = clampf(horiz_speed / speed_ref_norm, 0.0, 1.25)
	_walk_speed_norm = lerpf(_walk_speed_norm, target_speed_norm, clampf(delta * 12.0, 0.0, 1.0))

	var yaw_before: float = rotation.y
	if velocity.length_squared() > 0.01:
		_smooth_face_direction(velocity.slide(Vector3.UP).normalized(), delta * 10.0 * maxf(1.0, time_scale * 0.6))
	var yaw_rate: float = angle_difference(yaw_before, rotation.y) / safe_dt
	var target_bank: float = clampf(yaw_rate / 3.2, -1.0, 1.0) * clampf(_walk_speed_norm, 0.0, 1.0)
	_walk_turn_bank = lerpf(_walk_turn_bank, target_bank, clampf(delta * 10.0, 0.0, 1.0))

	if _interaction_pose_mode == "stand" and not _is_interacting and not _is_on_furniture:
		_set_pose_mode("walk")
	_walk_rig_sync_active = true
	_sync_motion_rig_walk_state()

	if (global_position - origin).dot(remaining.normalized()) < 0.002 and step.length_squared() > 0.000004:
		_nav_stall_time += delta
	else:
		_nav_stall_time = maxf(0.0, _nav_stall_time - delta)
	if _nav_stall_time > 1.25:
		_finish_walk(false)


func _try_detour(blocker: ChibiAgent, travel_dir: Vector3) -> bool:
	if travel_dir.is_zero_approx():
		return false
	var around: float = get_body_collision_radius() + blocker.get_body_collision_radius() + 0.08
	var center: Vector3 = blocker.global_position
	center.y = global_position.y
	var sideways: Vector3 = travel_dir.cross(Vector3.UP) * around
	for side: float in [1.0, -1.0]:
		var before: Vector3 = center + sideways * side - travel_dir * around
		var after: Vector3 = center + sideways * side + travel_dir * around
		if _body_route_is_clear(global_position, before) and _body_route_is_clear(before, after):
			_nav_detour = PackedVector3Array([before, after])
			_nav_stall_time = 0.0
			return true
	return false


func _finish_walk(reached: bool) -> void:
	_is_moving = false
	_walk_speed_blend = 0.0
	_walk_last_horiz_speed = 0.0
	velocity = Vector3.ZERO
	var callback: Callable = _pending_arrival_callback
	_pending_arrival_callback = Callable()
	if _interaction_pose_mode == "walk":
		_set_pose_mode("stand")
	_walk_rig_sync_active = true
	_sync_motion_rig_walk_state()
	_play_idle_anim()
	if reached:
		arrived_at_target.emit(_current_target_id, _current_action)
	else:
		_release_reservation()
		navigation_failed.emit(_current_target_id, _current_action)
	if callback.is_valid():
		if callback.get_argument_count() == 0:
			callback.call()
		else:
			callback.call(reached)


func _is_idle_standing() -> bool:
	if _is_moving or _is_on_furniture or is_transitioning() or is_being_held:
		return false
	if _is_interacting and _current_action != "wander" and _current_action != "idle":
		return false
	return true


func _update_friend_idle_awareness(delta: float) -> void:
	_idle_stand_timer += delta
	if _idle_stand_timer >= IDLE_FACE_PLAYER_DELAY:
		# Gently turn toward the camera / player after pausing for 1.2s
		var cam: Camera3D = get_viewport().get_camera_3d() if get_viewport() != null else null
		if cam != null:
			var to_cam: Vector3 = cam.global_position - global_position
			to_cam.y = 0.0
			if to_cam.length() > 0.25:
				_smooth_face_direction(to_cam.normalized(), delta * 3.8)
		else:
			rotation.y = lerp_angle(rotation.y, deg_to_rad(-6.0), clampf(delta * 3.8, 0.0, 1.0))

		# Low-frequency occasional friendly wave + music note emote
		if not _is_playing_oneshot:
			_idle_wave_cooldown -= delta
			if _idle_wave_cooldown <= 0.0:
				_idle_wave_cooldown = _rng.randf_range(16.0, 26.0)
				if emote_fx != null:
					emote_fx.show_emote("note", 1.8)
				if halo_ctrl != null:
					halo_ctrl.pulse_happy()
				play_oneshot_anim("greet", "react", false)
	elif _has_face_target:
		var to_face: Vector3 = _face_target_pos - global_position
		to_face.y = 0.0
		if to_face.length() > 0.05:
			_smooth_face_direction(to_face.normalized(), delta * 7.0)


func _smooth_face_direction(dir: Vector3, weight: float) -> void:
	var target_yaw: float = atan2(dir.x, dir.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, clampf(weight, 0.0, 1.0))


func _apply_procedural_motion(delta: float) -> void:
	if visual_bob_root == null:
		return

	var target_pos: Vector3 = Vector3.ZERO
	var target_rot: Vector3 = Vector3.ZERO
	var target_scale: Vector3 = Vector3.ONE

	if is_being_held:
		var sway: float = sin(_proc_time * 3.4) * 0.025
		target_pos.y = sin(_proc_time * 3.1) * 0.010
		target_rot = Vector3(0.0, 0.0, sway)
	elif _is_moving:
		var walk_amp: float = clampf(_walk_speed_norm, 0.0, 1.2)
		var step_wave: float = cos(_walk_cycle_phase * 2.0)
		var step_lift: float = (step_wave + 1.0) * 0.5
		var squash_wave: float = -cos(_walk_cycle_phase * 2.0 - 0.32)
		if use_procedural_walk:
			target_pos = Vector3(
				-cos(_walk_cycle_phase) * 0.016 * walk_amp,
				step_lift * 0.075 * walk_amp,
				0.0
			)
			target_rot = Vector3(
				deg_to_rad(4.5) * walk_amp,
				0.0,
				(sin(_walk_cycle_phase) * 0.070 - _walk_turn_bank * 0.080) * walk_amp
			)
			target_scale = Vector3(
				1.0 + squash_wave * 0.016 * walk_amp,
				1.0 - squash_wave * 0.028 * walk_amp,
				1.0 + squash_wave * 0.016 * walk_amp
			)
		else:
			target_pos = Vector3(
				-cos(_walk_cycle_phase) * 0.011 * walk_amp,
				step_lift * 0.028 * walk_amp,
				0.0
			)
			target_rot = Vector3(
				deg_to_rad(1.4) * walk_amp,
				0.0,
				(sin(_walk_cycle_phase) * 0.018 - _walk_turn_bank * 0.065) * walk_amp
			)
			target_scale = Vector3(
				1.0 + squash_wave * 0.011 * walk_amp,
				1.0 - squash_wave * 0.020 * walk_amp,
				1.0 + squash_wave * 0.011 * walk_amp
			)
	elif _is_interacting or _is_on_furniture:
		match _interaction_pose_mode:
			"sleep_bed":
				var breath: float = sin(_proc_time * 2.0)
				target_pos = Vector3(0.0, (breath * 0.5 + 0.5) * 0.006, 0.0)
				target_rot = Vector3(deg_to_rad(-81.0), 0.0, deg_to_rad(2.5 + sin(_proc_time * 0.9) * 1.2))
				target_scale = Vector3(1.0 + breath * 0.010, 1.0, 1.0 + breath * 0.012)
			"bed_pull_quilt":
				target_pos = Vector3.ZERO
				target_rot = Vector3(deg_to_rad(-81.0), 0.0, 0.0)
				target_scale = Vector3.ONE
			"sit_desk", "desk_write":
				var nod: float = sin(_proc_time * 4.2)
				target_rot = Vector3(deg_to_rad(4.0) + nod * 0.020, 0.0, sin(_proc_time * 2.4) * 0.012)
			"desk_drowse":
				var sway_d: float = sin(_proc_time * 1.4)
				target_rot = Vector3(deg_to_rad(5.0), 0.0, sway_d * 0.024)
			"sit_sofa", "sofa_drink_tea":
				var sway_s: float = sin(_proc_time * 2.0)
				target_rot = Vector3(deg_to_rad(-4.0), 0.0, sway_s * 0.024)
			"play_phone":
				var sway_p: float = sin(_proc_time * 2.6)
				target_rot = Vector3(deg_to_rad(2.0), 0.0, sway_p * 0.018)
			"fridge_reach":
				target_rot = Vector3(deg_to_rad(6.0), 0.0, 0.0)
			"eat_pudding":
				var happy: float = absf(sin(_proc_time * 3.8))
				target_pos.y = happy * 0.014
				target_rot = Vector3(0.0, 0.0, sin(_proc_time * 3.8) * 0.028)
			"window_gaze":
				var breeze: float = sin(_proc_time * 1.8)
				target_rot = Vector3(0.0, 0.0, breeze * 0.014)
				target_scale = Vector3(1.0 - breeze * 0.006, 1.0 + breeze * 0.012, 1.0 - breeze * 0.006)
			"play_arcade":
				var mash: float = sin(_proc_time * 7.5)
				target_pos.y = absf(sin(_proc_time * 5.8)) * 0.014
				target_rot = Vector3(deg_to_rad(4.0) + sin(_proc_time * 3.8) * 0.016, mash * 0.045, mash * 0.030)
			"brew_coffee_prep":
				var brew: float = sin(_proc_time * 3.6)
				target_rot = Vector3(deg_to_rad(3.0), brew * 0.024, brew * 0.018)
			"brew_coffee_sip", "tea_party":
				var enjoy: float = sin(_proc_time * 2.4)
				target_pos.y = absf(enjoy) * 0.008
				target_rot = Vector3(0.0, 0.0, enjoy * 0.022)
			"read_book_pick":
				target_rot = Vector3(deg_to_rad(-4.0), sin(_proc_time * 2.2) * 0.035, 0.0)
			"read_book":
				var page_sway: float = sin(_proc_time * 1.9)
				target_rot = Vector3(deg_to_rad(3.5), 0.0, page_sway * 0.016)
			"whiteboard_study":
				var write_nod: float = sin(_proc_time * 4.0)
				target_rot = Vector3(deg_to_rad(2.0) + write_nod * 0.018, sin(_proc_time * 1.8) * 0.030, sin(_proc_time * 2.6) * 0.014)
			"play_piano":
				var piano_sway: float = sin(_proc_time * 1.65)
				target_rot = Vector3(deg_to_rad(3.0) + sin(_proc_time * 3.3) * 0.014, piano_sway * 0.020, piano_sway * 0.032)
			"play_guitar":
				var riff_bounce: float = absf(sin(_proc_time * 4.2))
				target_pos.y = riff_bounce * 0.012
				target_rot = Vector3(deg_to_rad(2.5), sin(_proc_time * 2.1) * 0.035, sin(_proc_time * 2.1) * 0.030)
			"paint_art":
				var art_sway: float = sin(_proc_time * 1.9)
				target_rot = Vector3(deg_to_rad(2.0), art_sway * 0.024, art_sway * 0.016)
			"tune_bike":
				var tune_rhythm: float = sin(_proc_time * 4.8)
				target_rot = Vector3(deg_to_rad(5.0) + sin(_proc_time * 2.4) * 0.016, sin(_proc_time * 1.5) * 0.025, tune_rhythm * 0.014)
			"groom_vanity":
				var mirror_sway: float = sin(_proc_time * 1.35)
				target_rot = Vector3(0.0, mirror_sway * 0.026, mirror_sway * 0.022)
				target_scale = Vector3(1.0 - mirror_sway * 0.005, 1.0 + absf(mirror_sway) * 0.008, 1.0 - mirror_sway * 0.005)
			"browse_shelf":
				var shelf_scan: float = sin(_proc_time * 1.45)
				target_rot = Vector3(deg_to_rad(-2.0), shelf_scan * 0.034, shelf_scan * 0.014)
			"shop_checkout":
				var checkout_nod: float = maxf(0.0, sin(_proc_time * 2.4))
				target_rot = Vector3(deg_to_rad(2.5) + checkout_nod * 0.036, 0.0, sin(_proc_time * 1.3) * 0.012)
			"stretch_exercise":
				var ex_lift: float = 0.5 + 0.5 * sin(_proc_time * 1.85)
				var ex_side: float = sin(_proc_time * 1.25)
				target_pos.y = ex_lift * 0.018
				target_rot = Vector3(lerpf(deg_to_rad(1.5), deg_to_rad(-3.5), ex_lift), 0.0, ex_side * 0.055)
				target_scale = Vector3(1.0 - ex_lift * 0.010, 1.0 + ex_lift * 0.020, 1.0 - ex_lift * 0.010)
			_:
				var idle_b: float = sin(_proc_time * 2.6)
				target_scale = Vector3(1.0 - idle_b * 0.008, 1.0 + idle_b * 0.014, 1.0 - idle_b * 0.008)
	else:
		var idle_b: float = sin(_proc_time * 2.6)
		target_scale = Vector3(1.0 - idle_b * 0.008, 1.0 + idle_b * 0.014, 1.0 - idle_b * 0.008)

	# Elastic squash-stretch micro-bounce on head pat / poke / startled wake
	if _pat_bounce_timer > 0.0 and _interaction_pose_mode != "sleep_bed" and _interaction_pose_mode != "bed_pull_quilt":
		var u: float = _pat_bounce_timer / 0.36
		var bounce: float = sin(u * PI * 2.0) * u * 0.055
		target_scale.y *= (1.0 - bounce)
		target_scale.x *= (1.0 + bounce * 0.65)
		target_scale.z *= (1.0 + bounce * 0.65)

	var t_pos: float = clampf(delta * (18.0 if _is_moving else 11.0), 0.0, 1.0)
	var t_rot: float = clampf(delta * (12.0 if _is_moving else 9.0), 0.0, 1.0)
	var t_scale: float = clampf(delta * (16.0 if _is_moving else 9.0), 0.0, 1.0)
	_bob_base_pos = _bob_base_pos.lerp(target_pos, t_pos)
	visual_bob_root.position = _bob_base_pos + Vector3(0.0, _bed_settle_offset_y, 0.0)
	visual_bob_root.rotation = visual_bob_root.rotation.lerp(target_rot, t_rot)
	visual_bob_root.scale = visual_bob_root.scale.lerp(target_scale, t_scale)
