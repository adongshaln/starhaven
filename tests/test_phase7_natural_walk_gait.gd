extends SceneTree

const Catalog = preload("res://scripts/CharacterCatalog.gd")

const WALK_FLOOR_Z: float = 1.72
const MAX_FRAME_STEP: float = 0.14

var _baseline_nodes: int = 0
var _case_number: int = 0
var _failed_assertions: int = 0
var _spawned_nodes: Array[Node] = []
var _tracked_ids: Array[int] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(7001)
	_baseline_nodes = get_node_count()

	var cases: Array[Callable] = [
		_test_01_walk_pose_and_additive_leg_swing,
		_test_02_arm_counter_swing_and_umbrella_stabilization,
		_test_03_ground_speed_locked_phase_and_anim_speed_scale,
		_test_04_procedural_bounce_sway_springs_and_stop_settle,
		_test_05_walk_to_interaction_pose_clean_handoff,
		_test_06_continuous_trajectory_no_teleport_and_zero_leaks,
	]

	for test_fn: Callable in cases:
		_case_number += 1
		var before_fail: int = _failed_assertions
		await test_fn.call()
		if before_fail == _failed_assertions:
			print("[PHASE7_WALK %d/6] PASS %s" % [_case_number, test_fn.get_method()])
		else:
			printerr("[PHASE7_WALK %d/6] FAIL %s" % [_case_number, test_fn.get_method()])

	if _failed_assertions == 0:
		print("[PHASE7_WALK] 6/6 PASS")
	else:
		printerr("[PHASE7_WALK] %d failed assertions" % _failed_assertions)
	_cleanup_spawned()
	quit(0 if _failed_assertions == 0 else 1)


func _expect(cond: bool, msg: String) -> bool:
	if not cond:
		_failed_assertions += 1
		printerr("[PHASE7_WALK %d/6] FAIL %s" % [_case_number, msg])
	return cond


func _track_node(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if not _spawned_nodes.has(node):
		_spawned_nodes.append(node)
	var nid: int = node.get_instance_id()
	if not _tracked_ids.has(nid):
		_tracked_ids.append(nid)


func _collect_descendant_ids(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	var nid: int = node.get_instance_id()
	if not _tracked_ids.has(nid):
		_tracked_ids.append(nid)
	for child: Node in node.find_children("*", "", true, false):
		var cid: int = child.get_instance_id()
		if not _tracked_ids.has(cid):
			_tracked_ids.append(cid)


func _free_node_now(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	_collect_descendant_ids(node)
	_spawned_nodes.erase(node)
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	node.free()


func _cleanup_spawned() -> void:
	var list: Array[Node] = _spawned_nodes.duplicate()
	list.reverse()
	for node: Node in list:
		_free_node_now(node)
	_spawned_nodes.clear()


func _step_frames(count: int) -> void:
	for _i: int in range(count):
		await physics_frame
		await process_frame


func _build_room() -> RoomBuilder:
	var room: RoomBuilder = RoomBuilder.new()
	root.add_child(room)
	_track_node(room)
	room.build_room()
	await _step_frames(4)
	return room


func _spawn_actor(room: RoomBuilder, char_id: String, start_pos: Vector3, pace_scale: float = 0.44) -> ChibiAgent:
	var actor: ChibiAgent = ChibiAgent.new()
	actor.character_profile = Catalog.create_profile(char_id)
	actor.agent_id = char_id
	actor.position = start_pos
	actor.walk_pace_scale = pace_scale
	actor.choreography_pace_scale = 1.0
	room.add_child(actor)
	await _step_frames(4)
	return actor


func _limb_forward_angle_deg(actor: ChibiAgent, skel: Skeleton3D, root_idx: int, end_idx: int) -> float:
	if skel == null or root_idx < 0 or end_idx < 0:
		return 0.0
	var body_ref: Node3D = actor.visual_bob_root if actor.visual_bob_root != null else actor
	var inv_basis: Basis = body_ref.global_transform.basis.orthonormalized().inverse()
	var p_root: Vector3 = skel.global_transform * skel.get_bone_global_pose(root_idx).origin
	var p_end: Vector3 = skel.global_transform * skel.get_bone_global_pose(end_idx).origin
	var dir_local: Vector3 = (inv_basis * (p_end - p_root)).normalized()
	return rad_to_deg(atan2(dir_local.z, maxf(-dir_local.y, 0.001)))


func _knee_bend_deg(actor: ChibiAgent, skel: Skeleton3D, thigh_idx: int, calf_idx: int, foot_idx: int) -> float:
	if skel == null or thigh_idx < 0 or calf_idx < 0 or foot_idx < 0:
		return 0.0
	var body_ref: Node3D = actor.visual_bob_root if actor.visual_bob_root != null else actor
	var inv_basis: Basis = body_ref.global_transform.basis.orthonormalized().inverse()
	var p_t: Vector3 = skel.global_transform * skel.get_bone_global_pose(thigh_idx).origin
	var p_c: Vector3 = skel.global_transform * skel.get_bone_global_pose(calf_idx).origin
	var p_f: Vector3 = skel.global_transform * skel.get_bone_global_pose(foot_idx).origin
	var v_thigh: Vector3 = (inv_basis * (p_c - p_t)).normalized()
	var v_shin: Vector3 = (inv_basis * (p_f - p_c)).normalized()
	var t2: Vector2 = Vector2(v_thigh.y, v_thigh.z).normalized()
	var s2: Vector2 = Vector2(v_shin.y, v_shin.z).normalized()
	return rad_to_deg(atan2(t2.x * s2.y - t2.y * s2.x, t2.dot(s2)))


func _test_01_walk_pose_and_additive_leg_swing() -> void:
	var room: RoomBuilder = await _build_room()
	var start_pos: Vector3 = Vector3(-1.15, 0.0, WALK_FLOOR_Z)
	var actor: ChibiAgent = await _spawn_actor(room, "ako_dress", start_pos, 0.44)
	var rig: ChibiMotionRig = actor.motion_rig
	_expect(rig != null, "Actor must have a valid ChibiMotionRig")
	if rig == null:
		_free_node_now(room)
		return

	var skel: Skeleton3D = rig.get_skeleton()
	_expect(skel != null and rig._idx_l_thigh >= 0 and rig._idx_r_thigh >= 0
		and rig._idx_l_calf >= 0 and rig._idx_r_calf >= 0
		and rig._idx_l_foot >= 0 and rig._idx_r_foot >= 0,
		"Skeleton and leg core bones must be discovered")
	if skel == null:
		_free_node_now(room)
		return

	# Record idle/stand baseline bone rotations
	await _step_frames(6)
	var q_stand_l_th: Quaternion = skel.get_bone_pose_rotation(rig._idx_l_thigh).normalized()
	var q_stand_r_th: Quaternion = skel.get_bone_pose_rotation(rig._idx_r_thigh).normalized()
	var q_stand_l_ca: Quaternion = skel.get_bone_pose_rotation(rig._idx_l_calf).normalized()
	var q_stand_r_ca: Quaternion = skel.get_bone_pose_rotation(rig._idx_r_calf).normalized()

	var goal: Vector3 = Vector3(1.15, 0.0, WALK_FLOOR_Z)
	var arrived: Array[bool] = []
	actor.arrived_at_target.connect(func(_id: String, _act: String) -> void:
		arrived.append(true)
	)
	actor.move_to(goal, goal + Vector3.RIGHT, "walk_t1", "wander")

	var saw_walk_pose: bool = false
	var gaze_allowed_in_walk: bool = false
	var peak_walk_blend: float = 0.0
	var max_l_th_delta: float = 0.0
	var max_r_th_delta: float = 0.0
	var max_l_ca_delta: float = 0.0
	var max_r_ca_delta: float = 0.0
	var l_th_min: float = 999.0
	var l_th_max: float = -999.0
	var r_th_min: float = 999.0
	var r_th_max: float = -999.0
	var max_l_knee_bend: float = -999.0
	var max_r_knee_bend: float = -999.0
	var max_pos_phase_lr_diff: float = -999.0
	var max_neg_phase_rl_diff: float = -999.0

	for _f: int in range(360):
		await physics_frame
		await process_frame
		if actor._is_moving:
			if actor._interaction_pose_mode == "walk" and rig.pose_mode == "walk":
				saw_walk_pose = true
				gaze_allowed_in_walk = gaze_allowed_in_walk or rig._is_gaze_allowed_pose()
			peak_walk_blend = maxf(peak_walk_blend, rig.get_walk_blend())
			if rig.get_walk_blend() >= 0.70:
				await skel.skeleton_updated
				var ql_t: Quaternion = skel.get_bone_pose_rotation(rig._idx_l_thigh).normalized()
				var qr_t: Quaternion = skel.get_bone_pose_rotation(rig._idx_r_thigh).normalized()
				var ql_c: Quaternion = skel.get_bone_pose_rotation(rig._idx_l_calf).normalized()
				var qr_c: Quaternion = skel.get_bone_pose_rotation(rig._idx_r_calf).normalized()
				max_l_th_delta = maxf(max_l_th_delta, rad_to_deg(ql_t.angle_to(q_stand_l_th)))
				max_r_th_delta = maxf(max_r_th_delta, rad_to_deg(qr_t.angle_to(q_stand_r_th)))
				max_l_ca_delta = maxf(max_l_ca_delta, rad_to_deg(ql_c.angle_to(q_stand_l_ca)))
				max_r_ca_delta = maxf(max_r_ca_delta, rad_to_deg(qr_c.angle_to(q_stand_r_ca)))

				var l_th_deg: float = _limb_forward_angle_deg(actor, skel, rig._idx_l_thigh, rig._idx_l_calf)
				var r_th_deg: float = _limb_forward_angle_deg(actor, skel, rig._idx_r_thigh, rig._idx_r_calf)
				var l_kn_deg: float = _knee_bend_deg(actor, skel, rig._idx_l_thigh, rig._idx_l_calf, rig._idx_l_foot)
				var r_kn_deg: float = _knee_bend_deg(actor, skel, rig._idx_r_thigh, rig._idx_r_calf, rig._idx_r_foot)
				l_th_min = minf(l_th_min, l_th_deg)
				l_th_max = maxf(l_th_max, l_th_deg)
				r_th_min = minf(r_th_min, r_th_deg)
				r_th_max = maxf(r_th_max, r_th_deg)
				max_l_knee_bend = maxf(max_l_knee_bend, l_kn_deg)
				max_r_knee_bend = maxf(max_r_knee_bend, r_kn_deg)

				var s: float = sin(rig.walk_cycle_phase)
				if s > 0.65:
					max_pos_phase_lr_diff = maxf(max_pos_phase_lr_diff, l_th_deg - r_th_deg)
				elif s < -0.65:
					max_neg_phase_rl_diff = maxf(max_neg_phase_rl_diff, r_th_deg - l_th_deg)
		if not arrived.is_empty():
			break

	var l_th_span: float = l_th_max - l_th_min
	var r_th_span: float = r_th_max - r_th_min
	print("[PHASE7_WALK 1] walk_blend=%.2f th_delta=(%.1f,%.1f)deg th_span=(%.1f,%.1f)deg knee=(%.1f,%.1f)deg opp=(%.1f,%.1f)deg" % [
		peak_walk_blend, max_l_th_delta, max_r_th_delta, l_th_span, r_th_span,
		max_l_knee_bend, max_r_knee_bend, max_pos_phase_lr_diff, max_neg_phase_rl_diff,
	])
	_expect(not arrived.is_empty(), "Actor should complete walk across room")
	_expect(saw_walk_pose and peak_walk_blend >= 0.75, "Walking must activate 'walk' pose mode and smooth blend >= 0.75")
	_expect(gaze_allowed_in_walk, "Gaze tracking must be allowed during 'walk' pose mode")
	_expect(max_l_th_delta >= 14.0 and max_r_th_delta >= 14.0,
		"Additive thigh rotation deltas vs idle must be >= 14 deg (got L=%.1f R=%.1f)" % [max_l_th_delta, max_r_th_delta])
	_expect(max_l_ca_delta >= 16.0 and max_r_ca_delta >= 16.0,
		"Additive calf/knee rotation deltas vs idle must be >= 16 deg (got L=%.1f R=%.1f)" % [max_l_ca_delta, max_r_ca_delta])
	_expect(l_th_span >= 22.0 and r_th_span >= 22.0,
		"Left/Right thigh forward-back swing span must be >= 22 deg (got L=%.1f R=%.1f)" % [l_th_span, r_th_span])
	_expect(max_l_knee_bend >= 18.0 and max_r_knee_bend >= 18.0,
		"Swing knees must bend naturally backward >= 18 deg (got L=%.1f R=%.1f)" % [max_l_knee_bend, max_r_knee_bend])
	_expect(max_pos_phase_lr_diff >= 12.0 and max_neg_phase_rl_diff >= 12.0,
		"Left and right thighs must swing in opposite sagittal phases (pos L-R=%.1f, neg R-L=%.1f)" % [
			max_pos_phase_lr_diff, max_neg_phase_rl_diff,
		])

	await process_frame
	_free_node_now(room)


func _test_02_arm_counter_swing_and_umbrella_stabilization() -> void:
	var room: RoomBuilder = await _build_room()
	var start_pos: Vector3 = Vector3(-1.15, 0.0, WALK_FLOOR_Z)
	var actor: ChibiAgent = await _spawn_actor(room, "ako_dress", start_pos, 0.44)
	var rig: ChibiMotionRig = actor.motion_rig
	var skel: Skeleton3D = rig.get_skeleton() if rig != null else null
	_expect(rig != null and skel != null and rig._idx_l_uarm >= 0 and rig._idx_r_uarm >= 0
		and rig._idx_l_farm >= 0 and rig._idx_r_farm >= 0,
		"Rig and arm bones must exist")
	if rig == null or skel == null:
		_free_node_now(room)
		return

	# Phase A: Walk freely without umbrella and verify arm counter-swing vs legs
	actor.set_umbrella_active(false)
	var goal_a: Vector3 = Vector3(1.15, 0.0, WALK_FLOOR_Z)
	var reached_a: Array[bool] = []
	actor.arrived_at_target.connect(func(_id: String, _act: String) -> void:
		reached_a.append(true)
	)
	actor.move_to(goal_a, goal_a + Vector3.RIGHT, "arm_free", "wander")

	var free_l_min: float = 999.0
	var free_l_max: float = -999.0
	var free_r_min: float = 999.0
	var free_r_max: float = -999.0
	var counter_pos_rl_diff: float = -999.0
	var counter_neg_lr_diff: float = -999.0

	for _f: int in range(360):
		await physics_frame
		await process_frame
		if actor._is_moving and rig.get_walk_blend() >= 0.75:
			await skel.skeleton_updated
			var l_arm: float = _limb_forward_angle_deg(actor, skel, rig._idx_l_uarm, rig._idx_l_farm)
			var r_arm: float = _limb_forward_angle_deg(actor, skel, rig._idx_r_uarm, rig._idx_r_farm)
			free_l_min = minf(free_l_min, l_arm)
			free_l_max = maxf(free_l_max, l_arm)
			free_r_min = minf(free_r_min, r_arm)
			free_r_max = maxf(free_r_max, r_arm)
			var s: float = sin(rig.walk_cycle_phase)
			if s > 0.65:
				# Left leg forward -> right arm must swing ahead of left arm
				counter_pos_rl_diff = maxf(counter_pos_rl_diff, r_arm - l_arm)
			elif s < -0.65:
				# Right leg forward -> left arm must swing ahead of right arm
				counter_neg_lr_diff = maxf(counter_neg_lr_diff, l_arm - r_arm)
		if not reached_a.is_empty():
			break

	var free_l_span: float = free_l_max - free_l_min
	var free_r_span: float = free_r_max - free_r_min

	# Phase B: Equip umbrella and walk back; verify right arm stabilizes while left arm keeps swinging
	actor.set_umbrella_active(true, Color("#7EC4F8"))
	_expect(rig.walk_holding_umbrella, "set_umbrella_active(true) must drive motion_rig.walk_holding_umbrella")
	var goal_b: Vector3 = Vector3(-1.15, 0.0, WALK_FLOOR_Z)
	reached_a.clear()
	actor.move_to(goal_b, goal_b + Vector3.LEFT, "arm_umb", "wander")

	var umb_l_min: float = 999.0
	var umb_l_max: float = -999.0
	var umb_r_min: float = 999.0
	var umb_r_max: float = -999.0
	var min_upright_dot: float = 2.0
	var min_canopy_rim_y: float = 999.0
	var umb_samples: int = 0

	for _f2: int in range(360):
		await physics_frame
		await process_frame
		if actor._is_moving and rig.get_walk_blend() >= 0.75 and rig._walk_umbrella_blend >= 0.95 and rig._r_arm_rest_blend >= 0.82:
			await skel.skeleton_updated
			var l_arm_u: float = _limb_forward_angle_deg(actor, skel, rig._idx_l_uarm, rig._idx_l_farm)
			var r_arm_u: float = _limb_forward_angle_deg(actor, skel, rig._idx_r_uarm, rig._idx_r_farm)
			umb_l_min = minf(umb_l_min, l_arm_u)
			umb_l_max = maxf(umb_l_max, l_arm_u)
			umb_r_min = minf(umb_r_min, r_arm_u)
			umb_r_max = maxf(umb_r_max, r_arm_u)
			if actor.umbrella_prop != null and actor.umbrella_prop.visible:
				min_upright_dot = minf(min_upright_dot, actor.umbrella_prop.global_basis.y.normalized().dot(Vector3.UP))
				min_canopy_rim_y = minf(min_canopy_rim_y, actor.umbrella_prop.global_position.y + 0.595)
			umb_samples += 1
		if not reached_a.is_empty():
			break

	var umb_l_span: float = umb_l_max - umb_l_min
	var umb_r_span: float = umb_r_max - umb_r_min
	actor.set_umbrella_active(false)

	print("[PHASE7_WALK 2] free_arms=(L:%.1f R:%.1f)deg counter=(%.1f,%.1f)deg umb_arms=(L:%.1f R:%.1f)deg upright=%.4f rim_y=%.3fm" % [
		free_l_span, free_r_span, counter_pos_rl_diff, counter_neg_lr_diff,
		umb_l_span, umb_r_span, min_upright_dot, min_canopy_rim_y,
	])
	_expect(free_l_span >= 20.0 and free_r_span >= 20.0,
		"Free walk arm swing span must be >= 20 deg (got L=%.1f R=%.1f)" % [free_l_span, free_r_span])
	_expect(counter_pos_rl_diff >= 10.0 and counter_neg_lr_diff >= 10.0,
		"Arms must counter-swing opposite to legs (pos R-L=%.1f neg L-R=%.1f)" % [counter_pos_rl_diff, counter_neg_lr_diff])
	_expect(umb_samples >= 20, "Must collect steady umbrella-walk samples (got %d)" % umb_samples)
	_expect(umb_l_span >= 18.0, "Left arm must continue swinging naturally while holding umbrella (got %.1f deg)" % umb_l_span)
	_expect(umb_r_span <= 8.0 and umb_r_span < free_r_span * 0.35,
		"Right arm must remain rock-steady while holding umbrella (umb=%.1f deg vs free=%.1f deg)" % [umb_r_span, free_r_span])
	_expect(min_upright_dot > 0.95 and min_canopy_rim_y > 1.05,
		"Umbrella must stay upright above head/halo while walking (dot=%.4f rim_y=%.3f)" % [min_upright_dot, min_canopy_rim_y])
	_expect(not rig.walk_holding_umbrella, "Disabling umbrella must clear motion_rig.walk_holding_umbrella")

	await process_frame
	_free_node_now(room)


func _test_03_ground_speed_locked_phase_and_anim_speed_scale() -> void:
	_expect(is_equal_approx(ChibiAgent.WALK_STRIDE_CYCLE_METERS, 0.62),
		"WALK_STRIDE_CYCLE_METERS must equal 0.62m (got %.4f)" % ChibiAgent.WALK_STRIDE_CYCLE_METERS)

	var room: RoomBuilder = await _build_room()
	var start_pos: Vector3 = Vector3(-1.15, 0.0, WALK_FLOOR_Z)
	# Tune walk_pace_scale so cruise speed sits right around ~0.85 m/s stroll speed
	var actor: ChibiAgent = await _spawn_actor(room, "ako_dress", start_pos, 0.42)
	var rig: ChibiMotionRig = actor.motion_rig
	_expect(rig != null and actor.anim_player != null, "Actor must have motion_rig and anim_player")
	if rig == null or actor.anim_player == null:
		_free_node_now(room)
		return

	var goal: Vector3 = Vector3(1.15, 0.0, WALK_FLOOR_Z)
	var arrived: Array[bool] = []
	actor.arrived_at_target.connect(func(_id: String, _act: String) -> void:
		arrived.append(true)
	)
	actor.move_to(goal, goal + Vector3.RIGHT, "phase_lock", "wander")

	var prev_pos: Vector3 = actor.global_position
	var total_horiz_dist: float = 0.0
	var cruise_min_scale: float = 999.0
	var cruise_max_scale: float = 0.0
	var min_walk_scale: float = 999.0
	var cruise_speed_sum: float = 0.0
	var cruise_samples: int = 0

	for _f: int in range(360):
		await physics_frame
		await process_frame
		var cur_pos: Vector3 = actor.global_position
		var d_xz: Vector3 = cur_pos - prev_pos
		d_xz.y = 0.0
		var step_dist: float = d_xz.length()
		total_horiz_dist += step_dist
		prev_pos = cur_pos

		if actor._is_moving:
			var sc: float = actor.anim_player.speed_scale
			min_walk_scale = minf(min_walk_scale, sc)
			var inst_speed: float = Vector2(actor.velocity.x, actor.velocity.z).length()
			if actor._walk_speed_blend >= 0.95 and inst_speed >= 0.70:
				cruise_min_scale = minf(cruise_min_scale, sc)
				cruise_max_scale = maxf(cruise_max_scale, sc)
				cruise_speed_sum += inst_speed
				cruise_samples += 1
		if not arrived.is_empty():
			break

	var avg_cruise_speed: float = cruise_speed_sum / float(maxi(cruise_samples, 1))
	var expected_phase: float = (total_horiz_dist / ChibiAgent.WALK_STRIDE_CYCLE_METERS) * TAU
	var actual_phase: float = rig.walk_cycle_phase
	var phase_err: float = absf(actual_phase - expected_phase)

	print("[PHASE7_WALK 3] dist=%.3fm cruise_v=%.3fm/s anim_scale=[%.2f, %.2f] min_any=%.2f phase=%.3f expected=%.3f err=%.4f" % [
		total_horiz_dist, avg_cruise_speed, cruise_min_scale, cruise_max_scale, min_walk_scale,
		actual_phase, expected_phase, phase_err,
	])
	_expect(not arrived.is_empty() and total_horiz_dist >= 1.9, "Actor must cover full stroll distance (got %.3fm)" % total_horiz_dist)
	_expect(cruise_samples >= 20 and avg_cruise_speed >= 0.75 and avg_cruise_speed <= 0.98,
		"Expected steady ~0.85 m/s cruise stroll (got %.3f m/s over %d samples)" % [avg_cruise_speed, cruise_samples])
	_expect(phase_err <= 0.15,
		"walk_cycle_phase must lock to (dist / 0.62) * TAU (actual=%.3f expected=%.3f err=%.4f)" % [
			actual_phase, expected_phase, phase_err,
		])
	_expect(min_walk_scale >= 0.70,
		"Walk anim speed_scale must never fall back to old 0.48x slow-motion clamp (min=%.2f)" % min_walk_scale)
	_expect(cruise_min_scale >= 1.05 and cruise_max_scale <= 2.05,
		"Cruise anim_player.speed_scale must stay inside [1.05, 2.05] (got [%.2f, %.2f])" % [
			cruise_min_scale, cruise_max_scale,
		])

	_free_node_now(room)


func _test_04_procedural_bounce_sway_springs_and_stop_settle() -> void:
	var room: RoomBuilder = await _build_room()
	var start_pos: Vector3 = Vector3(-1.15, 0.0, WALK_FLOOR_Z)
	var actor: ChibiAgent = await _spawn_actor(room, "ako_dress", start_pos, 0.44)
	var rig: ChibiMotionRig = actor.motion_rig
	_expect(rig != null and rig.discovered_spring_bone_count > 0,
		"Character model must have active spring bones for hair/skirt response")
	if rig == null:
		_free_node_now(room)
		return

	var goal: Vector3 = Vector3(1.15, 0.0, WALK_FLOOR_Z)
	var arrived: Array[bool] = []
	actor.arrived_at_target.connect(func(_id: String, _act: String) -> void:
		arrived.append(true)
	)
	actor.move_to(goal, goal + Vector3.RIGHT, "bounce_test", "wander")

	var min_bob_y: float = 999.0
	var max_bob_y: float = -999.0
	var min_bob_x: float = 999.0
	var max_bob_x: float = -999.0
	var min_scale_y: float = 999.0
	var max_scale_y: float = -999.0
	var peak_spring_rad: float = 0.0

	for _f: int in range(360):
		await physics_frame
		await process_frame
		if actor._is_moving and actor._walk_speed_blend >= 0.85:
			var bp: Vector3 = actor.visual_bob_root.position
			var bs: Vector3 = actor.visual_bob_root.scale
			min_bob_y = minf(min_bob_y, bp.y)
			max_bob_y = maxf(max_bob_y, bp.y)
			min_bob_x = minf(min_bob_x, bp.x)
			max_bob_x = maxf(max_bob_x, bp.x)
			min_scale_y = minf(min_scale_y, bs.y)
			max_scale_y = maxf(max_scale_y, bs.y)
			for sb: ChibiMotionRig.SpringBone in rig._spring_bones:
				peak_spring_rad = maxf(peak_spring_rad, sb.angle.length())
		if not arrived.is_empty():
			break

	# Let walk-to-stand settle cleanly after arrival
	await _step_frames(45)

	var bounce_span: float = max_bob_y - min_bob_y
	var scale_span: float = max_scale_y - min_scale_y
	var settled_pos: Vector3 = actor.visual_bob_root.position
	var settled_rot_z: float = absf(actor.visual_bob_root.rotation.z)

	print("[PHASE7_WALK 4] bounce=[%.4f, %.4f]m sway=[%.4f, %.4f]m scale_span=%.4f spring=%.4frad settled_pos=%s walk_blend=%.4f" % [
		min_bob_y, max_bob_y, min_bob_x, max_bob_x, scale_span, peak_spring_rad, str(settled_pos), rig.get_walk_blend(),
	])
	_expect(not arrived.is_empty(), "Actor must finish walk before settle check")
	_expect(bounce_span >= 0.012 and min_bob_y >= -0.003 and max_bob_y <= 0.038,
		"Walking must exhibit grounded double-step bounce ~0.028m (got [%.4f, %.4f]m)" % [min_bob_y, max_bob_y])
	_expect(max_bob_x >= 0.004 and min_bob_x <= -0.004 and maxf(absf(min_bob_x), absf(max_bob_x)) <= 0.018,
		"Walking must exhibit subtle lateral weight sway ~0.011m (got [%.4f, %.4f]m)" % [min_bob_x, max_bob_x])
	_expect(scale_span >= 0.010,
		"Walking must include subtle landing squash/stretch elasticity (span=%.4f)" % scale_span)
	_expect(peak_spring_rad >= 0.015,
		"Walking motion must excite hair/skirt spring bones (peak=%.4f rad)" % peak_spring_rad)
	_expect(actor._interaction_pose_mode == "stand" and rig.pose_mode == "stand",
		"Stopping must transition cleanly from 'walk' back to 'stand' (got %s / %s)" % [
			actor._interaction_pose_mode, rig.pose_mode,
		])
	_expect(rig.get_walk_blend() <= 0.005 and rig.walk_speed_norm <= 0.005,
		"Walk blend & speed_norm must decay to zero after stopping (blend=%.4f norm=%.4f)" % [
			rig.get_walk_blend(), rig.walk_speed_norm,
		])
	_expect(absf(settled_pos.x) <= 0.003 and absf(settled_pos.y) <= 0.003 and settled_rot_z <= 0.008,
		"Procedural bob/sway/roll must cleanly settle back to zero on stand (pos=%s rot_z=%.4f)" % [
			str(settled_pos), settled_rot_z,
		])

	_free_node_now(room)


func _test_05_walk_to_interaction_pose_clean_handoff() -> void:
	var room: RoomBuilder = await _build_room()
	var sofa: InteractableFurniture = room.get_furniture("Sofa_01")
	_expect(sofa != null, "Default room must have Sofa_01")
	if sofa == null:
		_free_node_now(room)
		return

	var actor: ChibiAgent = await _spawn_actor(room, "ako_dress", Vector3(1.10, 0.0, WALK_FLOOR_Z), 0.44)
	var rig: ChibiMotionRig = actor.motion_rig
	var skel: Skeleton3D = rig.get_skeleton() if rig != null else null
	_expect(rig != null and skel != null, "Actor must have valid rig and skeleton")
	if rig == null or skel == null:
		_free_node_now(room)
		return

	actor.arrived_at_target.connect(func(target_id: String, action: String) -> void:
		var furn: InteractableFurniture = room.get_furniture(target_id)
		if furn != null:
			actor.enter_furniture_interaction(furn, action)
	)
	var moved: bool = actor.move_to_furniture(sofa, "rest")
	_expect(moved, "move_to_furniture(Sofa_01, rest) must succeed")

	var saw_walk: bool = false
	var peak_walk_blend: float = 0.0
	var seated_reached: bool = false
	for _f: int in range(480):
		await physics_frame
		await process_frame
		if actor._is_moving and rig.pose_mode == "walk":
			saw_walk = true
			peak_walk_blend = maxf(peak_walk_blend, rig.get_walk_blend())
		if (actor._interaction_pose_mode == "sit_sofa" or actor._interaction_pose_mode == "sofa_drink_tea") and not actor.is_transitioning():
			seated_reached = true
			break

	# Let seated pose stabilize
	await _step_frames(30)

	var sit_pose_kept: bool = (
		(rig.pose_mode == "sit_sofa" or rig.pose_mode == "sofa_drink_tea")
		and actor._interaction_pose_mode == rig.pose_mode
	)
	var l_th_min: float = 999.0
	var l_th_max: float = -999.0
	var r_th_min: float = 999.0
	var r_th_max: float = -999.0
	var l_knee_avg: float = 0.0
	var r_knee_avg: float = 0.0
	var sample_n: int = 16
	for _s: int in range(sample_n):
		await physics_frame
		await process_frame
		await skel.skeleton_updated
		var lt: float = _limb_forward_angle_deg(actor, skel, rig._idx_l_thigh, rig._idx_l_calf)
		var rt: float = _limb_forward_angle_deg(actor, skel, rig._idx_r_thigh, rig._idx_r_calf)
		l_th_min = minf(l_th_min, lt)
		l_th_max = maxf(l_th_max, lt)
		r_th_min = minf(r_th_min, rt)
		r_th_max = maxf(r_th_max, rt)
		l_knee_avg += _knee_bend_deg(actor, skel, rig._idx_l_thigh, rig._idx_l_calf, rig._idx_l_foot)
		r_knee_avg += _knee_bend_deg(actor, skel, rig._idx_r_thigh, rig._idx_r_calf, rig._idx_r_foot)
	l_knee_avg /= float(sample_n)
	r_knee_avg /= float(sample_n)

	var sit_thigh_jitter: float = maxf(l_th_max - l_th_min, r_th_max - r_th_min)
	print("[PHASE7_WALK 5] peak_walk=%.2f seated_pose=%s walk_blend=%.4f sit_blend=%.2f thigh_L=[%.1f,%.1f] thigh_R=[%.1f,%.1f] knee=(%.1f,%.1f)" % [
		peak_walk_blend, rig.pose_mode, rig.get_walk_blend(), rig._sit_blend,
		l_th_min, l_th_max, r_th_min, r_th_max, l_knee_avg, r_knee_avg,
	])
	_expect(saw_walk and peak_walk_blend >= 0.55,
		"Actor must actively walk before sitting (saw_walk=%s peak_blend=%.2f)" % [str(saw_walk), peak_walk_blend])
	_expect(seated_reached and sit_pose_kept,
		"Walking into Sofa_01 must transition into seated pose without overwriting it (got %s)" % rig.pose_mode)
	_expect(rig.get_walk_blend() <= 0.002 and rig._sit_blend >= 0.90,
		"Seated pose must cleanly zero walk overlay (walk_blend=%.4f sit_blend=%.2f)" % [rig.get_walk_blend(), rig._sit_blend])
	_expect(l_th_min >= 50.0 and r_th_min >= 50.0 and l_knee_avg >= 45.0 and r_knee_avg >= 45.0,
		"Seated thigh/knee geometry must remain intact and uncorrupted (th=%.1f/%.1f kn=%.1f/%.1f)" % [
			l_th_min, r_th_min, l_knee_avg, r_knee_avg,
		])
	_expect(sit_thigh_jitter <= 3.0,
		"Walk oscillation must not leak into seated thighs (jitter=%.2f deg)" % sit_thigh_jitter)

	# Dismount cleanly before freeing
	actor.set_idle()
	for _df: int in range(180):
		await physics_frame
		await process_frame
		if not actor.is_exiting_furniture() and not actor.is_transitioning() and not actor.is_engaged_on_furniture():
			break

	await process_frame
	_free_node_now(room)


func _test_06_continuous_trajectory_no_teleport_and_zero_leaks() -> void:
	var room: RoomBuilder = await _build_room()
	var start_pos: Vector3 = Vector3(-1.15, 0.0, WALK_FLOOR_Z)
	var actor: ChibiAgent = await _spawn_actor(room, "mika", start_pos, 0.44)
	var rig: ChibiMotionRig = actor.motion_rig
	_expect(rig != null, "Mika actor must have a valid ChibiMotionRig")
	if rig == null:
		_free_node_now(room)
		return

	var waypoints: Array[Vector3] = [
		Vector3(1.10, 0.0, WALK_FLOOR_Z),
		Vector3(1.10, 0.0, 0.90),
		Vector3(-0.40, 0.0, 0.85),
	]
	var leg_done: Array[bool] = []
	actor.arrived_at_target.connect(func(_id: String, _act: String) -> void:
		leg_done.append(true)
	)

	var prev_pos: Vector3 = actor.global_position
	var max_step: float = 0.0
	var max_abs_y: float = 0.0
	var peak_turn_bank: float = 0.0
	var total_dist: float = 0.0
	var all_finite: bool = true

	for leg_idx: int in range(waypoints.size()):
		var wp: Vector3 = waypoints[leg_idx]
		leg_done.clear()
		actor.move_to(wp, wp + Vector3.FORWARD, "leg_%d" % leg_idx, "wander")
		for _f: int in range(420):
			await physics_frame
			var cur: Vector3 = actor.global_position
			if not cur.is_finite() or not actor.visual_bob_root.position.is_finite():
				all_finite = false
			var step_len: float = prev_pos.distance_to(cur)
			max_step = maxf(max_step, step_len)
			total_dist += step_len
			max_abs_y = maxf(max_abs_y, absf(cur.y))
			peak_turn_bank = maxf(peak_turn_bank, absf(rig.walk_turn_bank))
			prev_pos = cur
			if not leg_done.is_empty():
				break
		_expect(not leg_done.is_empty(), "Multi-leg walk must reach waypoint %d" % leg_idx)

	print("[PHASE7_WALK 6] multi-leg dist=%.3fm max_step=%.4fm max_y=%.4fm peak_bank=%.3f" % [
		total_dist, max_step, max_abs_y, peak_turn_bank,
	])
	_expect(all_finite, "All trajectory and visual bob coordinates must remain finite")
	_expect(max_step <= MAX_FRAME_STEP,
		"Continuous walk must have zero teleport spikes (max_step=%.4fm <= %.2fm)" % [max_step, MAX_FRAME_STEP])
	_expect(max_abs_y <= 0.04,
		"Floor walk must stay grounded (max_abs_y=%.4fm <= 0.04m)" % max_abs_y)
	_expect(peak_turn_bank >= 0.02,
		"Turning corners must drive non-zero walk_turn_bank (peak=%.4f)" % peak_turn_bank)

	# Full teardown & zero-leak verification across ALL 6 tests
	_cleanup_spawned()
	await _step_frames(2)

	for nid: int in _tracked_ids:
		_expect(not is_instance_id_valid(nid), "Leaked node instance id=%d after teardown" % nid)
	_expect(get_node_count() == _baseline_nodes,
		"SceneTree node count must return to baseline (%d == %d)" % [get_node_count(), _baseline_nodes])
