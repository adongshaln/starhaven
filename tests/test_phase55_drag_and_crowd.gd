extends SceneTree

const Sim = preload("res://scripts/sim/LifeSimEngine.gd")
const Resident = preload("res://scripts/sim/ResidentLifeState.gd")
const Catalog = preload("res://scripts/CharacterCatalog.gd")
const World = preload("res://scripts/world/WorldCatalog.gd")

const CAFE: String = "shop_cafe"
const ANGEL24: String = "shop_angel24"
const PARK: String = "outdoor_park"
const FAIR: String = "cafe_dessert_fair"

var _room: RoomBuilder = null
var _actors: Array[ChibiAgent] = []
var _extra_nodes: Array[Node] = []
var _engines: Array[Sim] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(5501)
	var cases: Array[Callable] = [
		_test_drag_responsiveness_and_parallax,
		_test_drag_over_fridge_fast_no_penetration,
		_test_normal_afternoon_cafe_cap,
		_test_cafe_fair_allows_three,
		_test_friend_home_visits_and_dispersion,
		_test_rainy_park_shelter_dispersion,
	]
	var passed: int = 0
	for test_case: Callable in cases:
		var ok: bool = await test_case.call()
		_cleanup_case()
		if ok:
			passed += 1
			print("[PHASE55] PASS %s" % test_case.get_method())
		else:
			printerr("[PHASE55] FAIL %s" % test_case.get_method())
	print("[PHASE55] %d/%d PASS" % [passed, cases.size()])
	quit(0 if passed == cases.size() else 1)


func _expect(condition: bool, detail: String) -> bool:
	if not condition:
		printerr("[PHASE55] " + detail)
	return condition


func _physics_frames(count: int) -> void:
	for _i: int in range(count):
		await physics_frame


func _build_room() -> void:
	_room = RoomBuilder.new()
	root.add_child(_room)
	_room.build_room()
	await _physics_frames(4)


func _add_actor(profile: ChibiProfile, at: Vector3) -> ChibiAgent:
	var agent: ChibiAgent = ChibiAgent.new()
	agent.character_profile = profile
	agent.agent_id = profile.character_id
	agent.position = at
	root.add_child(agent)
	_actors.append(agent)
	return agent


func _new_engine(populate: bool) -> Sim:
	var engine: Sim = Sim.new()
	root.add_child(engine)
	engine.planner.api_key = ""
	engine.enable_world_simulation(populate)
	_engines.append(engine)
	return engine


func _disable_daily_events(engine: Sim) -> void:
	engine.active_town_event = {}
	for event: Dictionary in engine.daily_town_events:
		event["status"] = "ended"


func _step_minutes(engine: Sim, minutes: float) -> void:
	engine.step(minutes / Sim.GAME_MINUTES_PER_SCALED_SEC, 0.0, {}, true)


func _overlaps(agent: ChibiAgent, target: CollisionObject3D) -> bool:
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = agent.body_collider.shape
	query.transform = agent.body_collider.global_transform
	query.exclude = [agent.get_rid()]
	for hit: Dictionary in _room.get_world_3d().direct_space_state.intersect_shape(query):
		if hit.get("collider") == target:
			return true
	return false


func _cleanup_case() -> void:
	for node: Node in _extra_nodes:
		if is_instance_valid(node):
			if node.get_parent() != null:
				node.get_parent().remove_child(node)
			node.free()
	_extra_nodes.clear()
	for agent: ChibiAgent in _actors:
		if is_instance_valid(agent):
			if agent.get_parent() != null:
				agent.get_parent().remove_child(agent)
			agent.free()
	_actors.clear()
	if is_instance_valid(_room):
		if _room.get_parent() != null:
			_room.get_parent().remove_child(_room)
		_room.free()
		_room = null
	for engine: Sim in _engines:
		if is_instance_valid(engine):
			if engine.get_parent() != null:
				engine.get_parent().remove_child(engine)
			engine.free()
	_engines.clear()


func _test_drag_responsiveness_and_parallax() -> bool:
	await _build_room()
	var start_pos: Vector3 = Vector3(-1.05, 0.0, 1.60)
	var target_pos: Vector3 = Vector3(0.95, 0.0, 1.60)
	var actor: ChibiAgent = _add_actor(ChibiProfile.create_ako_dress_default(), start_pos)
	await _physics_frames(3)

	actor.begin_gentle_pickup()
	var converged_frame: int = -1
	var final_xz_err: float = INF
	for frame: int in range(1, 26):
		actor.update_gentle_drag(target_pos, 1.0 / 60.0)
		await physics_frame
		final_xz_err = Vector2(actor.global_position.x - target_pos.x, actor.global_position.z - target_pos.z).length()
		if converged_frame < 0 and final_xz_err < 0.08:
			converged_frame = frame

	if not _expect(converged_frame > 0 and converged_frame <= 25 and final_xz_err < 0.08,
			"2.0m drag must converge within <=25 frames (<0.08m), got frame=%d err=%.4fm" % [converged_frame, final_xz_err]):
		return false

	# Perspective camera (-19.5 deg pitch) grab parallax test
	var camera_rig: CameraRig = CameraRig.new()
	root.add_child(camera_rig)
	_extra_nodes.append(camera_rig)
	var controller: PlayerInteractionController = PlayerInteractionController.new()
	controller.setup(camera_rig, _room, null)
	root.add_child(controller)
	_extra_nodes.append(controller)

	var stand_pos: Vector3 = Vector3(0.10, 0.0, 0.65)
	var grab_actor: ChibiAgent = _add_actor(ChibiProfile.create_hina_dress(), stand_pos)
	await _physics_frames(3)

	var chest_world: Vector3 = stand_pos + Vector3(0.0, grab_actor.get_body_height() * 0.62, 0.0)
	var head_world: Vector3 = stand_pos + Vector3(0.0, grab_actor.get_body_height() * 0.78, 0.0)
	var chest_screen: Vector2 = camera_rig.camera.unproject_position(chest_world)
	var head_screen: Vector2 = camera_rig.camera.unproject_position(head_world)

	# Measure legacy y=0 floor parallax for diagnostic contrast
	var old_floor_hit: Dictionary = controller._ray_plane_y(head_screen, 0.0)
	var old_floor_pos: Vector3 = old_floor_hit.get("pos", Vector3.ZERO) as Vector3
	var old_parallax_m: float = Vector2(old_floor_pos.x - stand_pos.x, old_floor_pos.z - stand_pos.z).length()

	# Grab chest and measure initial displacement on first drag ticks
	controller._begin_drag_for_agent(grab_actor, chest_screen)
	var chest_sample: Dictionary = controller._compute_drag_floor_point(chest_screen, grab_actor)
	var chest_floor: Vector3 = chest_sample.get("pos", Vector3.INF) as Vector3
	grab_actor.update_gentle_drag(chest_floor, 1.0 / 60.0)
	var chest_jump_m: float = Vector2(grab_actor.global_position.x - stand_pos.x, grab_actor.global_position.z - stand_pos.z).length()
	controller._cancel_drag_state()
	await _physics_frames(2)

	# Reset position and grab head
	grab_actor.is_being_held = false
	grab_actor.global_position = stand_pos
	await _physics_frames(2)
	controller._begin_drag_for_agent(grab_actor, head_screen)
	var head_sample: Dictionary = controller._compute_drag_floor_point(head_screen, grab_actor)
	var head_floor: Vector3 = head_sample.get("pos", Vector3.INF) as Vector3
	grab_actor.update_gentle_drag(head_floor, 1.0 / 60.0)
	var head_jump_m: float = Vector2(grab_actor.global_position.x - stand_pos.x, grab_actor.global_position.z - stand_pos.z).length()
	controller._cancel_drag_state()

	print("[PHASE55] 2.0m drag converged in %d frames (err=%.4fm); grab jump chest=%.4fm head=%.4fm (old y=0 parallax=%.2fm)" % [
		converged_frame, final_xz_err, chest_jump_m, head_jump_m, old_parallax_m
	])
	return _expect(bool(chest_sample.get("hit", false)) and bool(head_sample.get("hit", false))
		and chest_jump_m <= 0.05 and head_jump_m <= 0.05 and old_parallax_m > 1.5,
		"Grab jump under -19.5deg pitch must be <=0.05m (chest=%.4fm, head=%.4fm)" % [chest_jump_m, head_jump_m])


func _test_drag_over_fridge_fast_no_penetration() -> bool:
	await _build_room()
	var fridge: InteractableFurniture = _room.get_furniture("Fridge_01")
	if not _expect(fridge != null, "Default room must have Fridge_01"):
		return false
	var start_pos: Vector3 = Vector3(2.25, 0.0, 0.50)
	var far_side_pos: Vector3 = Vector3(3.05, 0.0, -1.95)
	var actor: ChibiAgent = _add_actor(ChibiProfile.create_hoshino_default(), start_pos)
	await _physics_frames(3)

	actor.begin_gentle_pickup()
	var clear_every_frame: bool = true
	var max_height_y: float = 0.0
	var arrived_frame: int = -1
	var final_xz_err: float = INF
	for frame: int in range(1, 56):
		actor.update_gentle_drag(far_side_pos, 1.0 / 60.0)
		clear_every_frame = clear_every_frame and not _overlaps(actor, fridge.collider_body)
		max_height_y = maxf(max_height_y, actor.global_position.y)
		final_xz_err = Vector2(actor.global_position.x - far_side_pos.x, actor.global_position.z - far_side_pos.z).length()
		if arrived_frame < 0 and final_xz_err < 0.12:
			arrived_frame = frame
		await physics_frame

	print("[PHASE55] Diagonal fridge crossing: arrived_frame=%d/55 max_y=%.3fm final_err=%.4fm zero_penetration=%s" % [
		arrived_frame, max_height_y, final_xz_err, str(clear_every_frame)
	])
	return _expect(clear_every_frame and max_height_y > 1.70 and arrived_frame > 0 and arrived_frame <= 55 and final_xz_err < 0.12,
		"Diagonal drag over Fridge_01 must have 0 penetration, climb >1.70m and arrive in <=55 frames")


func _test_normal_afternoon_cafe_cap() -> bool:
	var engine: Sim = _new_engine(true)
	engine.set_weather("sunny")
	_disable_daily_events(engine)
	for state: Resident in engine.residents.values():
		state.day_plan.clear()
		state.idle_decision_timer = 100.0
	engine.jump_to_hour(13.0)
	_disable_daily_events(engine)

	var cafe_peak: int = 0
	var away_peak: int = 0
	var cafe_samples: Array[int] = []
	for step_idx: int in range(24):
		_step_minutes(engine, 10.0)
		var cafe_count: int = engine._count_space_occupants_and_inbound(CAFE)
		var away_count: int = engine._count_away_from_home_residents()
		cafe_peak = maxi(cafe_peak, cafe_count)
		away_peak = maxi(away_peak, away_count)
		cafe_samples.append(cafe_count)
		if not _expect(engine._get_effective_space_cap(CAFE) == 2 and cafe_count <= 2,
				"Normal afternoon sample %d exceeded cafe cap 2: count=%d" % [step_idx, cafe_count]):
			return false
		if not _expect(away_count <= Sim.MAX_CONCURRENT_OUTSIDE_RESIDENTS,
				"Citywide outing cap exceeded: away=%d" % away_count):
			return false

	print("[PHASE55] Normal afternoon (13:00-17:00) cafe_peak=%d away_peak=%d samples=%s" % [
		cafe_peak, away_peak, str(cafe_samples)
	])
	return _expect(cafe_peak <= 2 and away_peak > 0 and away_peak <= Sim.MAX_CONCURRENT_OUTSIDE_RESIDENTS,
		"Normal afternoon must keep shop_cafe strictly <=2 while keeping town active")


func _test_cafe_fair_allows_three() -> bool:
	var engine: Sim = _new_engine(true)
	engine.jump_to_hour(14.0)
	for state: Resident in engine.residents.values():
		state.day_plan.clear()
		state.idle_decision_timer = 100.0
		state.outing_cooldown_until_min = 0.0
	if not _expect(engine.trigger_town_event_now(FAIR), "Must trigger cafe_dessert_fair"):
		return false
	var effective_cap: int = engine._get_effective_space_cap(CAFE)
	if not _expect(effective_cap == 3, "Effective cap during cafe_dessert_fair must be 3, got %d" % effective_cap):
		return false

	var peak_cafe: int = 0
	for _min: int in range(25):
		_step_minutes(engine, 1.0)
		var count: int = engine._count_space_occupants_and_inbound(CAFE)
		peak_cafe = maxi(peak_cafe, count)
		if not _expect(count <= int(Sim.SPACE_SOFT_CAPS[CAFE]), "Cafe exceeded event cap 3: %d" % count):
			return false

	print("[PHASE55] Cafe dessert fair: effective_cap=%d peak_cafe=%d" % [effective_cap, peak_cafe])
	return _expect(peak_cafe == 3, "Cafe dessert fair must attract up to 3 residents, got peak=%d" % peak_cafe)


func _test_friend_home_visits_and_dispersion() -> bool:
	var engine: Sim = _new_engine(true)
	engine.set_weather("sunny")
	_disable_daily_events(engine)
	for state: Resident in engine.residents.values():
		state.day_plan.clear()
		state.idle_decision_timer = 100.0

	var friend_visits: Array[Dictionary] = []
	var visited_spaces: Dictionary = {}
	engine.resident_commute_started.connect(func(agent_id: String, from_space: String, to_space: String, _travel: float, reason: String) -> void:
		visited_spaces[to_space] = int(visited_spaces.get(to_space, 0)) + 1
		var resident: Resident = engine.get_resident(agent_id)
		var space_info: Dictionary = World.get_space(to_space)
		if reason.contains("串门") and str(space_info.get("space_kind", "")) == "residence" and resident != null and to_space != resident.home_space_id:
			friend_visits.append({
				"clock": engine._clock_text(),
				"agent_id": agent_id,
				"from": from_space,
				"to": to_space,
				"reason": reason,
			})
	)

	var peak_away: int = 0
	var peak_cafe: int = 0
	# Step from 08:00 to 17:00 (540 game minutes)
	for _tick: int in range(54):
		_step_minutes(engine, 10.0)
		peak_away = maxi(peak_away, engine._count_away_from_home_residents())
		peak_cafe = maxi(peak_cafe, engine._count_space_occupants_and_inbound(CAFE))
		if not _expect(peak_away <= Sim.MAX_CONCURRENT_OUTSIDE_RESIDENTS, "Peak away exceeded 8: %d" % peak_away):
			return false
		if not _expect(peak_cafe <= 2, "Normal day cafe exceeded 2: %d" % peak_cafe):
			return false

	print("[PHASE55] Ordinary day (08:00-17:00): friend_visits=%d distinct_spaces=%d peak_away=%d peak_cafe=%d" % [
		friend_visits.size(), visited_spaces.size(), peak_away, peak_cafe
	])
	for i: int in range(mini(5, friend_visits.size())):
		var entry: Dictionary = friend_visits[i]
		print("[PHASE55]   Visit #%d [%s]: %s (%s -> %s) %s" % [
			i + 1, str(entry["clock"]), str(entry["agent_id"]), str(entry["from"]), str(entry["to"]), str(entry["reason"])
		])
	return _expect(friend_visits.size() >= 1 and visited_spaces.size() >= 5 and peak_away <= Sim.MAX_CONCURRENT_OUTSIDE_RESIDENTS and peak_cafe <= 2,
		"Expected >=1 cross-home friend visit, >=5 distinct spaces, peak_away<=8, peak_cafe<=2")


func _test_rainy_park_shelter_dispersion() -> bool:
	var engine: Sim = _new_engine(false)
	var park_ids: PackedStringArray = PackedStringArray(["mika", "hoshino", "mari_idol"])
	var park_residents: Array[Resident] = []
	for cid: String in park_ids:
		var st: Resident = engine.register_resident(cid, Catalog.create_profile(cid), World.get_home_space_for_character(cid))
		st.day_plan.clear()
		st.idle_decision_timer = 100.0
		park_residents.append(st)

	engine.jump_to_hour(14.0)
	_disable_daily_events(engine)
	for st: Resident in park_residents:
		if not _expect(engine.start_resident_commute(st.agent_id, PARK, "", true), "Move %s to park" % st.agent_id):
			return false

	engine.set_weather("rainy", "午后阵雨")
	_disable_daily_events(engine)
	_step_minutes(engine, 1.0)

	var targets: Dictionary = {}
	for st: Resident in park_residents:
		if not _expect(st.is_commuting and st.commute_target_space in [CAFE, ANGEL24, st.home_space_id],
				"%s must shelter in cafe, angel24, or home; got %s" % [st.agent_id, st.commute_target_space]):
			return false
		targets[st.agent_id] = st.commute_target_space

	var cafe_count: int = engine._count_space_occupants_and_inbound(CAFE)
	var angel_count: int = engine._count_space_occupants_and_inbound(ANGEL24)
	print("[PHASE55] Rainy park shelter targets=%s (cafe=%d angel24=%d)" % [str(targets), cafe_count, angel_count])
	if not _expect(cafe_count <= 2 and angel_count <= 2 and cafe_count + angel_count <= 3 and angel_count >= 1,
			"3 park visitors must split across angel24 and cafe without crowding cafe >2"):
		return false

	# Also verify full-shelter fallback to home when both shops already have 2 occupants
	var full_engine: Sim = _new_engine(false)
	var fillers: PackedStringArray = PackedStringArray(["ako_dress", "hina_dress", "aru_dress", "kisaki"])
	var shelter_dests: PackedStringArray = PackedStringArray([CAFE, CAFE, ANGEL24, ANGEL24])
	for idx: int in range(fillers.size()):
		var f_id: String = fillers[idx]
		var f_st: Resident = full_engine.register_resident(f_id, Catalog.create_profile(f_id), World.get_home_space_for_character(f_id))
		f_st.day_plan.clear()
		f_st.idle_decision_timer = 100.0
		full_engine.start_resident_commute(f_id, shelter_dests[idx], "", true)
		full_engine.set_resident_paused(f_id, true)
	var lone: Resident = full_engine.register_resident("kazusa_band", Catalog.create_profile("kazusa_band"), World.get_home_space_for_character("kazusa_band"))
	lone.day_plan.clear()
	lone.idle_decision_timer = 100.0
	full_engine.jump_to_hour(14.0)
	_disable_daily_events(full_engine)
	full_engine.start_resident_commute(lone.agent_id, PARK, "", true)
	full_engine.set_weather("rainy", "暴雨")
	_disable_daily_events(full_engine)
	_step_minutes(full_engine, 1.0)
	return _expect(lone.is_commuting and lone.commute_target_space == lone.home_space_id,
		"When both shops have 2 occupants, rainy park visitor must head home; got %s" % lone.commute_target_space)
