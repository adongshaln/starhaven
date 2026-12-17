extends SceneTree

const EngineUnderTest = preload("res://scripts/sim/LifeSimEngine.gd")
const Catalog = preload("res://scripts/CharacterCatalog.gd")
const World = preload("res://scripts/world/WorldCatalog.gd")
const ResState = preload("res://scripts/sim/ResidentLifeState.gd")
const MIKA: String = "mika"
const CAFE: String = "shop_cafe"
const MAX_FRAME_STEP: float = 0.14
const WALK_FLOOR_Z: float = 1.72

var _room: RoomBuilder
var _actor: ChibiAgent
var _engine: EngineUnderTest


class MotionSamples:
	var previous: Vector3
	var distance: float = 0.0
	var max_step: float = 0.0
	var first_step: float = 0.0
	var frames: int = 0

	func _init(start: Vector3) -> void:
		previous = start

	func sample(position: Vector3) -> void:
		var step_m: float = previous.distance_to(position)
		if first_step <= 0.0 and step_m > 0.0001:
			first_step = step_m
		distance += step_m
		max_step = maxf(max_step, step_m)
		previous = position
		frames += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(4501)
	var cases: Array[Callable] = [
		_test_stagger_and_capacity, _test_return_home, _test_arrival_hold,
		_test_bed_to_desk, _test_slow_walk, _test_sofa_to_door,
	]
	var passed: int = 0
	for test_case: Callable in cases:
		var ok: bool = await test_case.call()
		_free_case_nodes()
		if ok:
			passed += 1
			print("[PHASE45] PASS %s" % test_case.get_method())
		else:
			printerr("[PHASE45] FAIL %s" % test_case.get_method())

	print("[PHASE45] %d/%d PASS" % [passed, cases.size()])
	quit(0 if passed == cases.size() else 1)


func _free_case_nodes() -> void:
	if is_instance_valid(_actor):
		_actor.free()
		_actor = null
	if is_instance_valid(_room):
		_room.free()
		_room = null
	if is_instance_valid(_engine):
		_engine.free()
		_engine = null


func _expect(condition: bool, detail: String) -> bool:
	if not condition:
		printerr("[PHASE45] " + detail)
	return condition


func _make_engine(populate: bool) -> EngineUnderTest:
	_engine = EngineUnderTest.new()
	root.add_child(_engine)
	_engine.planner.api_key = ""
	_engine.enable_world_simulation(populate)
	return _engine


func _step_minutes(minutes: float) -> void:
	_engine.step(minutes / EngineUnderTest.GAME_MINUTES_PER_SCALED_SEC, 0.0, {}, true)


func _register_mika() -> ResState:
	return _engine.register_resident(MIKA, Catalog.create_profile(MIKA), World.get_home_space_for_character(MIKA))


func _test_stagger_and_capacity() -> bool:
	var engine: EngineUnderTest = _make_engine(true)
	if not _expect(engine.residents.size() == 16, "Expected all 16 residents"):
		return false
	var residential_at_0805: int = 0
	var home_at_1030: int = 0
	var outdoors_at_1030: int = 0
	var peak_away: int = 0
	var peaks: Dictionary = {}
	var current_minute: int = 480
	for minute: int in [480, 485] + range(490, 661, 10):
		_step_minutes(float(minute - current_minute))
		current_minute = minute
		var at_home: int = 0
		var residential_home: int = 0
		var away: int = 0
		var counts: Dictionary = {}
		for state: ResState in engine.residents.values():
			if not state.is_commuting and state.current_space_id == state.home_space_id:
				at_home += 1
				if World.get_district_for_space(state.home_space_id) == World.RESIDENTIAL:
					residential_home += 1
			else:
				away += 1
			var space_id: String = state.commute_target_space if state.is_commuting else state.current_space_id
			counts[space_id] = int(counts.get(space_id, 0)) + 1
		for space_id: String in EngineUnderTest.SPACE_SOFT_CAPS:
			var count: int = int(counts.get(space_id, 0))
			peaks[space_id] = maxi(int(peaks.get(space_id, 0)), count)
			if not _expect(count <= int(EngineUnderTest.SPACE_SOFT_CAPS[space_id]),
					"Minute %d: %s has %d residents present or inbound" % [minute, space_id, count]):
				return false
		peak_away = maxi(peak_away, away)
		if minute == 485:
			residential_at_0805 = residential_home
		if minute == 630:
			home_at_1030 = at_home
			outdoors_at_1030 = away
	print("[PHASE45] 08:05 residential homes=%d; 10:30 home=%d away=%d; peak away=%d; space peaks=%s" %
		[residential_at_0805, home_at_1030, outdoors_at_1030, peak_away, str(peaks)])
	return _expect(residential_at_0805 >= 6 and home_at_1030 > 0 and outdoors_at_1030 > 0
		and peak_away <= EngineUnderTest.MAX_CONCURRENT_OUTSIDE_RESIDENTS, "Staggered outings and citywide cap")


func _test_return_home() -> bool:
	var engine: EngineUnderTest = _make_engine(false)
	var state: ResState = _register_mika()
	state.day_plan.clear()
	engine.jump_to_hour(10.0)
	if not _expect(engine.start_resident_commute(MIKA, CAFE), "Expected a café commute"):
		return false
	_step_minutes(state.commute_total_min)
	if not _expect(not state.is_commuting and state.current_space_id == CAFE, "Expected café arrival"):
		return false

	engine.set_resident_paused(MIKA, true, "test_stay")
	_step_minutes(116.0)
	engine.set_resident_paused(MIKA, false)
	if not _expect(state.task_phase == "idle" and state.current_space_id == CAFE, "Expected an idle café visit"):
		return false
	_step_minutes(1.0)
	if not _expect(state.is_commuting and state.commute_target_space == state.home_space_id
			and state.commute_reason.contains("逛得差不多了"), "Idle visitor should go home after the stay"):
		return false
	_step_minutes(state.commute_remaining_min)
	return _expect(not state.is_commuting and state.current_space_id == state.home_space_id
		and is_equal_approx(state.outing_cooldown_until_min,
			engine.get_total_game_minutes() + EngineUnderTest.OUTING_COOLDOWN_MIN), "Home arrival starts a new cooldown")


func _test_arrival_hold() -> bool:
	var engine: EngineUnderTest = _make_engine(false)
	var state: ResState = _register_mika()
	var arrivals: Array[String] = []
	engine.resident_space_changed.connect(func(_id: String, _from: String, target: String) -> void:
		arrivals.append(target)
	)
	if not _expect(engine.start_resident_commute(MIKA, CAFE), "Expected a held café commute"):
		return false
	engine.set_commute_arrival_hold(MIKA, true)
	_step_minutes(state.commute_total_min + 12.0)
	if not _expect(state.is_commuting and state.commute_remaining_min <= 0.001 and arrivals.is_empty()
			and engine.get_residents_in_space(CAFE).is_empty(), "A held commuter must stay on the street"):
		return false
	if not _expect(engine.complete_held_commute(MIKA) and not state.is_commuting
			and state.current_space_id == CAFE and arrivals == [CAFE]
			and not engine.complete_held_commute(MIKA), "Physical handoff emits exactly one arrival"):
		return false
	if not _expect(engine.start_resident_commute(MIKA, state.home_space_id), "Expected a second held commute"):
		return false
	engine.set_commute_arrival_hold(MIKA, true)
	_step_minutes(state.commute_total_min + 4.0)
	engine.set_commute_arrival_hold(MIKA, false)
	return _expect(not state.is_commuting and state.current_space_id == state.home_space_id
		and arrivals == [CAFE, state.home_space_id], "Releasing the hold settles an elapsed commute")


func _build_room() -> void:
	_room = RoomBuilder.new()
	root.add_child(_room)
	_room.build_room()
	for frame: int in range(4):
		await physics_frame


func _spawn_actor(start: Vector3) -> ChibiAgent:
	_actor = ChibiAgent.new()
	_actor.position = start
	_actor.walk_pace_scale = 0.44
	_actor.choreography_pace_scale = 1.4
	_room.add_child(_actor)
	await physics_frame
	return _actor


func _observe_until(actor: ChibiAgent, samples: MotionSamples, complete: Callable, max_frames: int) -> bool:
	for frame: int in range(max_frames):
		await physics_frame
		samples.sample(actor.global_position)
		if complete.call():
			return true
	return false


func _test_bed_to_desk() -> bool:
	await _build_room()
	var actor: ChibiAgent = await _spawn_actor(Vector3(-1.15, 0.0, WALK_FLOOR_Z))
	var bed: InteractableFurniture = _room.get_furniture("Bed_01")
	var desk: InteractableFurniture = _room.get_furniture("Desk_01")
	if not _expect(bed != null and desk != null, "Default room must have a bed and desk"):
		return false
	actor.arrived_at_target.connect(func(target_id: String, action: String) -> void:
		actor.enter_furniture_interaction(_room.get_furniture(target_id), action)
	)
	var samples: MotionSamples = MotionSamples.new(actor.global_position)
	if not _expect(actor.move_to_furniture(bed, "sleep"), "Expected bed navigation"):
		return false
	var asleep: bool = await _observe_until(actor, samples, func() -> bool:
		return actor._interaction_pose_mode == "sleep_bed"
	, 720)
	if not _expect(asleep, "Expected to walk onto Bed_01 and fall asleep"):
		return false

	actor.set_idle()
	var exit_token: int = actor._interact_token
	for frame: int in range(15):
		if frame > 0:
			actor.set_idle()
		await physics_frame
		samples.sample(actor.global_position)
		if not _expect(actor.is_exiting_furniture() and actor.is_transitioning()
				and actor._interact_token == exit_token and not actor._is_interacting,
				"Repeated set_idle() must preserve the in-flight dismount"):
			return false

	if not _expect(actor.move_to_furniture(desk, "study") and actor.is_exiting_furniture() and desk.has_free_slot(),
			"New desk task should queue until the bed dismount ends"):
		return false
	var crossed_floor: bool = false
	var writing: bool = false
	for frame: int in range(900):
		await physics_frame
		samples.sample(actor.global_position)
		crossed_floor = crossed_floor or (actor._is_moving and absf(actor.global_position.y) <= 0.04
			and not actor.is_exiting_furniture() and bed.has_free_slot())
		if actor._interaction_pose_mode == "desk_write":
			writing = true
			break
	print("[PHASE45] bed to desk: max step=%.4f m; frames=%d" % [samples.max_step, samples.frames])
	return _expect(crossed_floor and writing and samples.max_step <= MAX_FRAME_STEP,
		"Expected a continuous dismount, floor walk and desk_write pose")


func _test_slow_walk() -> bool:
	await _build_room()
	var start: Vector3 = Vector3(-1.10, 0.0, WALK_FLOOR_Z)
	var actor: ChibiAgent = await _spawn_actor(start)
	var goal: Vector3 = start + Vector3.RIGHT * 2.2
	var reached: Array[String] = []
	actor.arrived_at_target.connect(func(id: String, _action: String) -> void: reached.append(id))
	var samples: MotionSamples = MotionSamples.new(actor.global_position)
	var peak_anim_speed: float = 0.0
	actor.move_to(goal, goal + Vector3.RIGHT, "slow_walk", "wander")
	for frame: int in range(360):
		await physics_frame
		samples.sample(actor.global_position)
		if actor._is_moving and actor.anim_player != null:
			peak_anim_speed = maxf(peak_anim_speed, actor.anim_player.speed_scale)
		if not reached.is_empty():
			break
	var physics_hz: float = float(Engine.physics_ticks_per_second)
	var average_speed: float = samples.distance * physics_hz / float(samples.frames)
	var peak_speed: float = samples.max_step * physics_hz
	var first_speed: float = samples.first_step * physics_hz
	print("[PHASE45] 2.2 m route: actual=%.3f m; average=%.3f m/s; peak=%.3f m/s; first=%.3f m/s; anim peak=%.2f" %
		[samples.distance, average_speed, peak_speed, first_speed, peak_anim_speed])
	return _expect(reached == ["slow_walk"] and actor.global_position.distance_to(goal) <= ChibiAgent.ARRIVAL_DISTANCE
		and average_speed >= 0.65 and average_speed <= 1.10 and peak_speed <= 1.25
		and first_speed > 0.0 and first_speed < peak_speed * 0.45 and peak_anim_speed >= 1.05 and peak_anim_speed <= 2.10,
		"Expected a measured slow walk with a smooth start and matched animation")


func _test_sofa_to_door() -> bool:
	await _build_room()
	var sofa: InteractableFurniture = _room.get_furniture("Sofa_01")
	if not _expect(sofa != null, "Default room must have a sofa"):
		return false
	var actor: ChibiAgent = await _spawn_actor(sofa.get_interact_global_position_for_slot(0))
	if not _expect(actor.enter_furniture_interaction(sofa, "rest"), "Expected to rest on Sofa_01"):
		return false
	var samples: MotionSamples = MotionSamples.new(actor.global_position)
	var seated: bool = await _observe_until(actor, samples, func() -> bool:
		return actor._interaction_pose_mode == "sit_sofa" or actor._interaction_pose_mode == "sofa_drink_tea"
	, 180)
	if not _expect(seated, "Expected a seated actor"):
		return false

	var door: Vector3 = Vector3(3.15, 0.0, 1.65)
	var arrivals: Array[bool] = []
	var start: Vector3 = actor.global_position
	var issued: bool = actor.walk_to_point_and_callback(door, door + Vector3.RIGHT,
		func(reached: bool) -> void: arrivals.append(reached))
	if not _expect(issued and arrivals.is_empty() and actor.is_exiting_furniture(), "Door walk must start with a dismount"):
		return false
	var walked_on_floor: bool = false
	for frame: int in range(900):
		await physics_frame
		samples.sample(actor.global_position)
		walked_on_floor = walked_on_floor or (actor._is_moving and sofa.has_free_slot()
			and not actor.is_exiting_furniture() and absf(actor.global_position.y) <= 0.04)
		if not arrivals.is_empty():
			break
	var door_distance: float = actor.global_position.distance_to(door)
	print("[PHASE45] sofa to door: max step=%.4f m; door distance=%.3f m; frames=%d" %
		[samples.max_step, door_distance, samples.frames])
	if not _expect(arrivals == [true] and walked_on_floor and door_distance <= 0.24
			and actor.global_position.distance_to(start) > 1.0 and samples.max_step <= MAX_FRAME_STEP,
			"Door callback must follow a continuous floor route to the entrance"):
		return false
	var landing_samples: MotionSamples = MotionSamples.new(actor.global_position)
	actor._tween_to_slot(actor.global_position, actor.global_position + Vector3.UP * 0.30,
		actor.rotation.y, 0.3, 0.0, Callable())
	var elevated: bool = await _observe_until(actor, landing_samples, func() -> bool:
		return actor.global_position.y >= 0.12 and actor.is_transitioning()
	, 45)
	if not _expect(elevated, "Expected a floor transition at an elevated position"):
		return false
	var no_arg_calls: Array[bool] = []
	var next_point: Vector3 = door + Vector3.LEFT * 0.70
	actor.walk_to_point_and_callback(next_point, door, func() -> void: no_arg_calls.append(true))
	var called: bool = await _observe_until(actor, landing_samples, func() -> bool: return not no_arg_calls.is_empty(), 180)
	await physics_frame
	return _expect(called and no_arg_calls == [true] and arrivals == [true] and landing_samples.max_step <= MAX_FRAME_STEP
		and absf(actor.global_position.y) < 0.04, "A route interrupt should land smoothly and fire a no-argument callback once")
