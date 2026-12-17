extends SceneTree

const Profile = preload("res://scripts/ChibiProfile.gd")
const Relations = preload("res://scripts/sim/RelationshipGraph.gd")
const Resident = preload("res://scripts/sim/ResidentLifeState.gd")
const Evaluator = preload("res://scripts/sim/ComplianceEvaluator.gd")
const Planner = preload("res://scripts/sim/LightAIPlanner.gd")
const EngineUnderTest = preload("res://scripts/sim/LifeSimEngine.gd")

const AKO: String = "ako_dress"
const HINA: String = "hina_dress"
const PLAYER: String = Relations.PLAYER_ID
const SAVE_PATH: String = "user://test_life_sim_v2_roundtrip.json"
const STUDY: String = "去学习写作业"

var engine: EngineUnderTest
var _engines: Array[EngineUnderTest] = []
var _original_save: PackedByteArray = []
var _had_original_save: bool = false
var _save_touched: bool = false
var _test_number: int = 0


func _initialize() -> void:
	engine = _make_engine()
	_run.call_deferred()


func _run() -> void:
	var cases: Array[Callable] = [
		_test_relationship_tiers, _test_overnight_decay, _test_close_accepts, _test_close_overwork,
		_test_friendly_compliance, _test_negotiation, _test_negation, _test_distant_compliance,
		_test_attitude_and_sanitizer, _test_direct_action, _test_verbal_repair, _test_evening_reflection,
		_test_late_reflection, _test_due_plan, _test_night_protection, _test_concurrency_and_social,
		_test_pause_and_abort, _test_save_roundtrip,
	]
	for index: int in cases.size():
		_test_number = index + 1
		if index > 0:
			_free_engine(engine)
			engine = _make_engine()
		var test: Callable = cases[index]
		var passed: bool = await test.call()
		if not passed:
			_finish(1)
			return
		print("[%02d/18] PASS %s" % [_test_number, test.get_method()])
	print("18/18 PASS")
	_finish(0)


func _expect(condition: bool, message: String) -> bool:
	if not condition:
		printerr("[%02d/18] FAIL %s" % [_test_number, message])
	return condition


func _make_engine() -> EngineUnderTest:
	var instance: EngineUnderTest = EngineUnderTest.new()
	root.add_child(instance)
	_engines.append(instance)
	return instance


func _free_engine(instance: EngineUnderTest) -> void:
	_engines.erase(instance)
	instance.remove_child(instance.planner)
	instance.planner.free()
	root.remove_child(instance)
	instance.free()


func _finish(exit_code: int) -> void:
	for instance: EngineUnderTest in _engines.duplicate():
		_free_engine(instance)
	if _save_touched:
		if _had_original_save:
			var original: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
			if original == null or not original.store_buffer(_original_save):
				printerr("Could not restore the pre-existing test save.")
				exit_code = 1
		elif FileAccess.file_exists(SAVE_PATH):
			if DirAccess.remove_absolute(SAVE_PATH) != OK:
				printerr("Could not remove the temporary test save.")
				exit_code = 1
	quit(exit_code)


func _ako(affinity: float = 35.0) -> Resident:
	var state: Resident = engine.register_resident(AKO, Profile.create_ako_dress_default())
	engine.rel_graph.set_affinity(PLAYER, AKO, affinity)
	return state


func _affinity() -> float:
	return engine.rel_graph.get_affinity(PLAYER, AKO)


func _near(actual: float, expected: float) -> bool:
	return absf(actual - expected) < 0.000001


func _test_relationship_tiers() -> bool:
	var cases: Dictionary = {
		-100.0: "hostile", -60.1: "hostile", -60.0: "guarded", -20.1: "guarded",
		-20.0: "distant", 0.0: "distant", 19.9: "distant", 20.0: "friendly",
		59.9: "friendly", 60.0: "close", 100.0: "close",
	}
	for affinity: float in cases:
		if not _expect(Relations.get_tier_id(affinity) == cases[affinity], "Unexpected tier at %s" % affinity):
			return false
	var graph: Relations = engine.rel_graph
	graph.set_affinity(PLAYER, AKO, 130.0)
	var change: Dictionary = graph.adjust_affinity(AKO, PLAYER, -300.0, "下限")
	if not _expect(change["old"] == 100.0 and change["delta"] == -200.0 and _affinity() == -100.0 and graph.get_affinity(AKO, PLAYER) == -100.0,
			"Symmetric affinity and both clamps must preserve the actual delta"):
		return false
	for index: int in range(8):
		graph.set_affinity(PLAYER, AKO, 0.0, "理由 %d" % index)
	var reasons: Array[String] = graph.get_recent_reasons(AKO, PLAYER)
	var custom: Profile = Profile.create_custom({"display_name": "小林", "stubbornness": 9.0, "initial_player_affinity": -300.0,
		"wake_hour": "invalid", "home_space_id": "room_demo"})
	return _expect(reasons.size() == 6 and reasons[0] == "理由 2" and not graph.has_relation(AKO, AKO) and graph.get_affinity(AKO, AKO) == 0.0
		and Relations.get_tier_cn(-60.0) == "戒备反感" and Relations.get_tier_cn(60.0) == "信赖挚友"
		and custom.stubbornness == 1.4 and custom.initial_player_affinity == -100.0 and custom.wake_hour == 7.5
		and custom.home_space_id == "room_demo" and custom.core_persona_trait.contains("小林")
		and Profile.create_ako_uniform().core_persona_trait == Profile.create_ako_dress_default().core_persona_trait,
		"Reason retention, self relations, tier text, or backward-compatible life profile defaults failed")


func _test_overnight_decay() -> bool:
	var graph: Relations = engine.rel_graph
	graph.set_affinity(PLAYER, AKO, -25.0)
	graph.set_affinity(PLAYER, HINA, 35.0)
	var first: Array[Dictionary] = graph.apply_overnight_decay(2)
	var second: Array[Dictionary] = graph.apply_overnight_decay(3)
	var third: Array[Dictionary] = graph.apply_overnight_decay(4)
	return _expect(first.size() == 1 and first[0]["new"] == -22.0 and second.size() == 1 and third.is_empty()
		and _affinity() == -20.0 and Relations.get_tier_id(_affinity()) == "distant" and graph.get_affinity(PLAYER, HINA) == 35.0,
		"Overnight repair must stop at -20.0 and leave positive relationships unchanged")


func _test_close_accepts() -> bool:
	var state: Resident = _ako(75.0)
	state.energy = 78.0
	var assigned: Array[Dictionary] = []
	engine.resident_task_assigned.connect(func(_id: String, task: Dictionary, _mode: String) -> void: assigned.append(task))
	var decision: Dictionary = engine.submit_user_message(AKO, STUDY, true)
	return _expect(decision["verdict"] == "accept" and assigned.size() == 1 and assigned[0]["target"] == "Desk_01"
		and state.active_task["action"] == "study", "Rested close resident should accept a valid study task")


func _test_close_overwork() -> bool:
	var state: Resident = _ako(75.0)
	state.energy = 15.0
	var first: Dictionary = engine.submit_user_message(AKO, STUDY, true)
	state.stress = 85.0
	state.mood = 20.0
	engine.rel_graph.set_affinity(PLAYER, AKO, 75.0)
	var second: Dictionary = engine.submit_user_message(AKO, STUDY, true)
	return _expect(first["verdict"] == "negotiate" and second["verdict"] == "negotiate"
		and not state.pending_negotiation.is_empty(), "Close attitude must protect negotiation under maximum demanding-state penalties")


func _test_friendly_compliance() -> bool:
	var state: Resident = _ako()
	state.energy = 78.0
	var accepted: Dictionary = engine.submit_user_message(AKO, STUDY, true)
	state.energy = 32.0
	var tired: Dictionary = engine.submit_user_message(AKO, STUDY, true)
	return _expect(accepted["verdict"] == "accept" and tired["verdict"] == "negotiate" and tired["compliance_score"] < accepted["compliance_score"],
		"Friendly compliance should fall from accept to negotiate with fatigue")


func _test_negotiation() -> bool:
	var state: Resident = _ako()
	state.energy = 32.0
	var closed: Array[String] = []
	engine.resident_negotiation_closed.connect(func(_id: String, resolution: String) -> void: closed.append(resolution))
	var expected: Dictionary = {"accept_rest": 4.5, "compromise_short": 1.0, "force_obey": -5.0}
	for choice: String in expected:
		engine.submit_user_message(AKO, STUDY, true)
		if not _expect(state.pending_negotiation.get("options") == Planner.NEGOTIATION_OPTIONS, "Negotiation must publish all three canonical choices"):
			return false
		var old: float = _affinity()
		var resolved: Dictionary = engine.resolve_negotiation_choice(AKO, choice)
		if not _expect(state.pending_negotiation.is_empty() and _near(_affinity() - old, expected[choice]) and resolved["choice_id"] == choice,
				"Negotiation choice did not close or applied the wrong delta: %s" % choice):
			return false
		match choice:
			"accept_rest":
				if not _expect(state.active_task.get("action") == "rest", "Accepting rest must assign rest"):
					return false
			"compromise_short":
				if not _expect(state.active_task.get("duration") == 6.5 and state.task_queue.size() == 1 and state.task_queue[0]["action"] == "rest",
						"Compromise must queue a 6.5 second task followed by rest"):
					return false
			"force_obey":
				if not _expect(state.current_emotion == "angry" and state.active_task.get("action") == "study", "Forcing a willing-enough resident should show anger"):
					return false
	engine.submit_user_message(AKO, STUDY, true)
	engine.submit_user_message(AKO, "你好", true)
	if not _expect(closed.back() == "superseded" and state.pending_negotiation.is_empty(), "A new message must close an existing negotiation"):
		return false
	engine.submit_user_message(AKO, STUDY, true)
	engine.set_resident_paused(AKO, true, "held")
	engine.step(30.0, 0.0)
	if not _expect(not state.pending_negotiation.is_empty(), "Negotiation expires only after 60 game minutes"):
		return false
	engine.step(0.5, 0.0)
	return _expect(closed.back() == "expired" and state.pending_negotiation.is_empty(), "Expired negotiation must close while paused")


func _test_negation() -> bool:
	var state: Resident = _ako()
	state.energy = 15.0
	var comfort: Dictionary = engine.submit_user_message(AKO, "太累了就别学习了，快去休息吧", true)
	var greeting: Dictionary = engine.submit_user_message(AKO, "今天工作辛苦啦", true)
	var english: Dictionary = Evaluator.classify_user_intent("Don't work, just rest")
	var mixed: Dictionary = Evaluator.classify_user_intent("辛苦啦，不过请把笔记整理一下")
	return _expect(comfort["intent_kind"] == "pleasant" and comfort["suggested_action"] == "rest" and comfort["is_apology_or_kind"]
		and greeting["intent_kind"] == "chat_only" and greeting["is_apology_or_kind"]
		and comfort["immediate_affinity_delta"] >= 0.0 and greeting["immediate_affinity_delta"] >= 0.0
		and english["suggested_action"] == "rest" and mixed["kind"] == "demanding",
		"Negation, kind-only text, and explicit requests were not distinguished")


func _test_distant_compliance() -> bool:
	var state: Resident = _ako(0.0)
	var replies: Array[Dictionary] = []
	engine.planner.user_response_ready.connect(func(_id: int, _agent: String, result: Dictionary, _online: bool, _note: String) -> void: replies.append(result))
	var study: Dictionary = engine.submit_user_message(AKO, STUDY, true)
	var snack: Dictionary = engine.submit_user_message(AKO, "去吃个布丁吧", true)
	return _expect(study["verdict"] == "refuse" and replies[0]["schedule"].is_empty()
		and snack["verdict"] == "accept" and state.active_task["target"] == "Fridge_01",
		"Distant resident should refuse work and accept a pudding")


func _test_attitude_and_sanitizer() -> bool:
	_ako(-45.0)
	var guarded: Dictionary = engine.submit_user_message(AKO, STUDY, true)
	engine.rel_graph.set_affinity(PLAYER, AKO, -80.0)
	var hostile: Dictionary = engine.submit_user_message(AKO, STUDY, true)
	var hostile_snack: Dictionary = engine.submit_user_message(AKO, "去吃个布丁吧", true)
	var forged: Dictionary = {"verdict": "accept", "reply": "好的我去学习", "emotion": "invalid",
		"schedule": [{"action": "study", "target": "Desk_01", "duration": 12}], "negotiate_options": [{"id": "inject"}]}
	var clean: Dictionary = engine.planner.sanitize_user_response(forged, guarded)
	var cold: Dictionary = engine.planner.sanitize_user_response(forged, hostile)
	if not _expect(guarded["verdict"] == "refuse" and hostile["verdict"] == "ignore_cold" and hostile_snack["verdict"] == "ignore_cold"
			and clean["verdict"] == "refuse" and clean["schedule"].is_empty() and clean["negotiate_options"].is_empty()
			and Planner.VALID_EMOTIONS.has(clean["emotion"]) and cold["schedule"].is_empty(),
			"Tier gates or sanitizer allowed an unauthorized task"):
		return false

	var accepted: Dictionary = {"verdict": "accept", "suggested_action": "study", "suggested_target": "Desk_01"}
	var fallback: Dictionary = engine.planner.sanitize_user_response({"schedule": [{"action": "study", "target": "Bed_01"}]}, accepted)
	var messy_plan: Array = [
		{"hour": 23.0, "action": "sleep", "target": "Bed_01", "duration": 900, "done": true},
		{"hour": 9.0, "action": "study", "target": "Desk_01", "duration": 1},
		{"hour": 9.0, "action": "rest", "target": "Sofa_01"},
		{"hour": 10.0, "action": "fly", "target": "Balcony"},
	]
	var reflection: Dictionary = engine.planner.sanitize_sleep_reflection({"next_day_plan": messy_plan}, {})
	var plan: Array[Dictionary] = reflection["next_day_plan"]
	var last_hour: float = -1.0
	for item: Dictionary in plan:
		if not _expect(float(item["hour"]) > last_hour and not item["done"] and Resident.is_allowed_action(item["action"], item["target"])
				and item["duration"] >= 6.0 and item["duration"] <= 18.0, "Reflection sanitizer produced an invalid time block"):
			return false
		last_hour = item["hour"]
	return _expect(fallback["schedule"].size() == 1 and fallback["schedule"][0]["target"] == "Desk_01"
		and plan.size() >= 3 and plan.size() <= 5 and plan.back()["duration"] == 18.0, "Legal schedule/reflection fallback failed")


func _test_direct_action() -> bool:
	var state: Resident = _ako(-55.0)
	var rejected: Array[String] = []
	var assigned: Array[String] = []
	engine.resident_action_rejected.connect(func(_id: String, _target: String, action: String, _verdict: String, _bubble: String) -> void: rejected.append(action))
	engine.resident_task_assigned.connect(func(_id: String, task: Dictionary, _mode: String) -> void: assigned.append(task["action"]))
	var capsule: Dictionary = engine.submit_direct_action(AKO, "Desk_01", "study")
	var dropped: Dictionary = engine.submit_direct_action(AKO, "Desk_01", "study", "drag_drop")
	if not _expect(capsule["verdict"] == "ignore_cold" and dropped["verdict"] == "ignore_cold" and rejected == ["study", "study"]
			and _affinity() == -58.0 and assigned.is_empty() and state.active_task.is_empty(), "Furniture popup/drag must use the same attitude gate"):
		return false
	engine.rel_graph.set_affinity(PLAYER, AKO, 35.0)
	state.energy = 32.0
	var compromise: Dictionary = engine.submit_direct_action(AKO, "Desk_01", "study", "drag_drop")
	return _expect(compromise["verdict"] == "negotiate" and state.active_task["duration"] == 6.5 and state.pending_negotiation.is_empty(),
		"Negotiated drag/drop should assign the short compromise immediately")


func _test_verbal_repair() -> bool:
	var state: Resident = _ako(-40.0)
	var pat: Dictionary = engine.notify_player_interaction(AKO, "headpat")
	if not _expect(pat["rejected"] and _near(_affinity(), -42.5), "A guarded resident should reject a head pat"):
		return false
	var second_pat: Dictionary = engine.notify_player_interaction(AKO, "headpat")
	if not _expect(second_pat["rejected"] and second_pat["affinity_delta"] == 0.0, "Repeated negative head pats must be debounced"):
		return false
	var before: float = _affinity()
	engine.submit_user_message(AKO, "对不起，刚才太急了", true)
	var after: float = _affinity()
	for index: int in range(10):
		engine.submit_user_message(AKO, "对不起", true)
	if not _expect(after > before and _affinity() == after, "Only the first apology should count during verbal cooldown"):
		return false
	engine.set_resident_paused(AKO, true, "test")
	for index: int in range(5):
		engine.step(22.5, 0.0)
		engine.submit_user_message(AKO, "对不起", true)
	return _expect(_near(_affinity() - before, 10.0) and state.social >= 0.0, "Daily verbal gain should stop at +10.0")


func _test_evening_reflection() -> bool:
	var state: Resident = _ako()
	engine.jump_to_hour(21.5)
	state.record_event("20:42", "整理了一整盒绿色便签")
	var old_plan: Array[Dictionary] = state.day_plan.duplicate(true)
	engine.notify_sleep_entered(AKO)
	engine.step(4.0, 4.0, {}, true)
	if not _expect(state.diary_entries.size() == 1 and state.long_term_memories.size() == 1 and not state.pending_tomorrow_plan.is_empty()
			and state.day_plan == old_plan and String(state.diary_entries[0]["summary"]).contains("绿色便签"),
			"Evening reflection must record the day and keep today's plan intact"):
		return false
	var next_plan: Array[Dictionary] = state.pending_tomorrow_plan.duplicate(true)
	engine.jump_to_hour(0.0)
	return _expect(engine.current_day == 2 and state.day_plan == next_plan and state.pending_tomorrow_plan.is_empty(),
		"Only midnight should promote the evening plan")


func _test_late_reflection() -> bool:
	var state: Resident = _ako()
	state.record_event("21:00", "读完了湖边观测手册")
	engine.jump_to_hour(20.0)
	engine.jump_to_hour(20.0 / 60.0)
	state.record_event("00:20", "今天刚开始的随手记录")
	var yesterday: Array[String] = state.last_day_events_backup.duplicate()
	engine.notify_sleep_entered(AKO)
	engine.step(4.0, 4.0, {}, true)
	if not _expect(engine.current_day == 2 and state.last_reflected_day == 1 and state.diary_entries[0]["day"] == 1
			and String(state.diary_entries[0]["summary"]).contains("湖边观测手册")
			and not String(state.diary_entries[0]["summary"]).contains("随手记录") and state.last_day_events_backup == yesterday
			and state.pending_tomorrow_plan.is_empty() and state.day_plan.size() >= 3,
			"Late sleep should read Day 1's backup and activate Day 2's plan"):
		return false

	var deferred: EngineUnderTest = _make_engine()
	deferred.planner.api_key = ""
	var sleeper: Resident = deferred.register_resident(AKO, Profile.create_ako_dress_default())
	sleeper.record_event("23:32", "看见了流星")
	deferred.jump_to_hour(23.8)
	deferred.notify_sleep_entered(AKO)
	deferred.step(4.0, 4.0)
	if not _expect(sleeper.reflection_in_flight_day == 1, "Reflection must guard an outstanding request"):
		return false
	deferred.jump_to_hour(0.1)
	await process_frame
	return _expect(sleeper.last_reflected_day == 1 and sleeper.pending_tomorrow_plan.is_empty()
		and String(sleeper.diary_entries[0]["summary"]).contains("流星"), "A response arriving after midnight must activate the current plan")


func _test_due_plan() -> bool:
	var state: Resident = _ako()
	state.day_plan = [Resident.make_plan_item(10.0, "room_ako", "study", "Desk_01", 6.0, "预定学习")]
	engine.jump_to_hour(8.5)
	state.idle_decision_timer = 0.0
	engine.step(0.1, 0.1, {}, true)
	if not _expect(state.pick_next_due_plan_item(8.5) == -1 and int(state.active_task.get("plan_index", -1)) == -1,
			"The 10:00 plan must not trigger at 08:30"):
		return false
	engine.notify_task_aborted(AKO, "reset")
	engine.jump_to_hour(10.0)
	state.idle_decision_timer = 0.0
	engine.step(0.1, 0.1, {}, true)
	if not _expect(state.active_task["plan_index"] == 0 and state.active_task["target"] == "Desk_01", "The due plan must dispatch at 10:00"):
		return false
	engine.step(6.0, 6.0, {}, true)
	if not _expect(state.day_plan[0]["done"], "Completing a plan task must mark it done"):
		return false
	state.day_plan = [Resident.make_plan_item(23.8, "room_ako", "rest", "Sofa_01", 15.0, "午夜前休息")]
	engine.jump_to_hour(23.98)
	state.energy = 100.0
	state.idle_decision_timer = 0.0
	engine.step(0.1, 0.1, {}, true)
	engine.step(15.0, 15.0, {}, true)
	return _expect(engine.current_day == 2 and not state.day_plan[0]["done"], "A task started yesterday must not mark today's plan done")


func _test_night_protection() -> bool:
	var state: Resident = _ako()
	engine.jump_to_hour(23.5)
	state.day_plan = [Resident.make_plan_item(23.5, "room_ako", "study", "Desk_01", 10.0, "深夜安排")]
	var profile: Profile = engine.profiles[AKO]
	var no_bed: Dictionary = {"Bed_01": {"free_slots": 0}, "Desk_01": {"free_slots": 1},
		"Sofa_01": {"free_slots": 1, "occupants": []}, "Room": {"free_slots": 1}}
	var nobody: Array[String] = []
	for index: int in range(6):
		state.energy = 65.0
		var quiet: Dictionary = state.pick_autonomous_task(23.5, profile, no_bed, nobody, engine.rel_graph)
		if not _expect(quiet["action"] == "rest", "At night a full bed should send the resident to rest"):
			return false
		state.idle_decision_timer = 0.0
		engine.step(0.1, 0.1, {}, true)
		if not _expect(state.active_task.get("action") == "sleep", "Night autonomy must prioritize available sleep"):
			return false
		engine.notify_task_aborted(AKO, "reset")
	state.energy = 100.0
	var high_energy: Dictionary = state.pick_autonomous_task(23.5, profile, no_bed, nobody, engine.rel_graph)
	return _expect(not high_energy.get("action") in ["study", "work"], "A rested resident still must not autonomously study at night")


func _test_concurrency_and_social() -> bool:
	var ako: Resident = _ako()
	var hina: Resident = engine.register_resident(HINA, Profile.create_hina_dress())
	if not _expect(hina.home_space_id == "room_hina" and engine.rel_graph.get_affinity(AKO, HINA) == 68.0, "Ako–Hina initial relationship and home space"):
		return false
	var sofa_task: Dictionary = Resident.make_task("rest", "Sofa_01", 12.0, "", "external")
	engine.notify_task_moving(AKO, sofa_task)
	engine.notify_task_moving(HINA, sofa_task)
	engine.notify_resident_arrived(AKO, "Sofa_01")
	engine.notify_resident_arrived(HINA, "Sofa_01")
	var snapshot: Dictionary = {"room_ako": {"Sofa_01": {"free_slots": 2, "occupants": []}}}
	engine.step(2.0, 2.0, snapshot, true)
	if not _expect(_near(ako.social, 73.6) and _near(hina.social, 73.6) and snapshot["room_ako"]["Sofa_01"]["occupants"].is_empty(),
			"Sharing a sofa should add +1.80 social/s for both without mutating the supplied snapshot"):
		return false
	hina.current_space_id = "room_hina"
	engine.step(2.0, 2.0, {}, true)
	if not _expect(_near(ako.social, 73.04) and _near(hina.social, 73.04), "Separate rooms must produce solo social decay"):
		return false

	hina.current_space_id = "room_ako"
	engine.notify_task_aborted(HINA, "new plan")
	hina.day_plan = [Resident.make_plan_item(10.0, "room_hina", "study", "Desk_01", 8.0, "旅行日程")]
	hina.idle_decision_timer = 0.0
	engine.jump_to_hour(10.0)
	engine.step(0.1, 0.1, {}, true)
	if not _expect(hina.active_task["plan_index"] == 0 and hina.active_task["target"] == "Desk_01" and hina.current_space_id == "room_ako",
			"Visiting Hina must execute her home plan in the current room when a target is free"):
		return false

	engine.notify_task_aborted(AKO, "slot test")
	engine.notify_task_aborted(HINA, "slot test")
	ako.hunger = 15.0
	hina.hunger = 15.0
	ako.idle_decision_timer = 0.0
	hina.idle_decision_timer = 0.0
	engine.step(0.1, 0.1, {}, true)
	if not _expect(ako.active_task.get("target") == "Fridge_01" and hina.active_task.get("target") != "Fridge_01",
			"The first autonomous assignment must reserve the last fridge slot in the same step"):
		return false

	engine.planner.api_key = ""
	var delivered: Array[int] = []
	engine.planner.user_response_ready.connect(func(id: int, _agent: String, _result: Dictionary, _online: bool, _note: String) -> void: delivered.append(id))
	var decision: Dictionary = {"verdict": "chat", "tier_id": "friendly"}
	var old: int = engine.planner.request_user_response(AKO, "旧消息", {}, decision)
	var other: int = engine.planner.request_user_response(HINA, "另一位居民的消息", {}, decision)
	var fresh: int = engine.planner.request_user_response(AKO, "新消息", {}, decision, true)
	await process_frame
	return _expect(old < other and other < fresh and delivered == [fresh, other], "Only the superseded same-resident response should be dropped")


func _test_pause_and_abort() -> bool:
	var state: Resident = _ako(75.0)
	engine.submit_direct_action(AKO, "Desk_01", "study")
	engine.step(2.0, 2.0, {}, true)
	var original_task: Dictionary = state.active_task.duplicate(true)
	var elapsed: float = state.task_elapsed
	engine.set_resident_paused(AKO, true, "held")
	engine.step(20.0, 20.0, {}, true)
	if not _expect(state.task_elapsed == elapsed and state.active_task == original_task and state.pause_reason == "held", "Paused work must not run or be replaced"):
		return false
	engine.notify_task_aborted(AKO, "slot_full")
	state.idle_decision_timer = 0.0
	engine.step(1.0, 1.0, {}, true)
	if not _expect(state.task_phase == "idle" and state.active_task.is_empty() and state.task_elapsed == 0.0, "Abort must reset to idle and paused idle must not dispatch"):
		return false
	engine.set_resident_paused(AKO, false)
	engine.submit_direct_action(AKO, "Desk_01", "study")
	var current: Dictionary = state.active_task.duplicate(true)
	engine.notify_task_moving(AKO, current)
	engine.step(1.0, 1.0, {}, true)
	if not _expect(state.task_phase == "moving" and state.task_elapsed == 0.0, "Explicit movement must hold interacting progress"):
		return false
	engine.notify_resident_arrived(AKO, "Desk_01")
	engine.notify_task_completed(AKO, original_task)
	return _expect(state.task_phase == "interacting" and state.active_task == current, "A stale completion must not complete a new assignment")


func _test_save_roundtrip() -> bool:
	var state: Resident = _ako(-33.125)
	var hina: Resident = engine.register_resident(HINA, Profile.create_hina_dress())
	engine.jump_to_hour(7.0)
	engine.jump_to_hour(21.5827)
	engine.rel_graph.set_affinity(PLAYER, AKO, -33.125, "负向关系", engine.current_day)
	engine.rel_graph.set_affinity(PLAYER, HINA, 74.875, "正向关系", engine.current_day)
	engine.rel_graph.mark_cooldown("global_test", engine.get_total_game_minutes())
	engine.rel_graph.consume_daily_positive_quota(AKO, PLAYER, "verbal_kind", 6.25, 10.0, engine.current_day)
	state.energy = 61.234567890123
	state.hunger = 22.125
	state.mood = 54.875
	state.stress = 64.375
	state.social = 77.12345
	hina.social = 18.125
	state.record_event("21:15", "归档了测试记录")
	state.last_day_events_backup = ["23:00 昨天做了晚间整理"]
	state.add_long_term_memory("保留一条长期记忆")
	state.add_diary_entry(1, "原始手账", "准备写入下一页")
	state.add_diary_entry(1, "更新过的手账", "准备写入下一页")
	state.apply_reflected_plan([Resident.make_plan_item(9.0, "room_ako", "study", "Desk_01", 8.0, "明天开始复习")], true)
	state.day_plan[0]["done"] = true
	state.last_reflected_day = 1
	engine.submit_direct_action(AKO, "Desk_01", "study")
	hina.energy = 32.0
	engine.rel_graph.set_affinity(PLAYER, HINA, 35.0)
	engine.submit_direct_action(HINA, "Desk_01", "study")
	engine.rel_graph.set_affinity(PLAYER, HINA, 74.875, "恢复测试好感", engine.current_day)
	var live_state: Dictionary = state.to_dict()
	var live_hina: Dictionary = hina.to_dict()
	var live_graph: Dictionary = engine.rel_graph.to_dict()
	_had_original_save = FileAccess.file_exists(SAVE_PATH)
	if _had_original_save:
		_original_save = FileAccess.get_file_as_bytes(SAVE_PATH)
	_save_touched = true
	if not _expect(engine.save_to_file(SAVE_PATH), "Failed to write round-trip save"):
		return false
	var loaded: EngineUnderTest = _make_engine()
	if not _expect(loaded.load_from_file(SAVE_PATH), "Fresh engine failed to load round-trip save"):
		return false
	if not _expect(loaded.current_day == engine.current_day and loaded.game_minutes == engine.game_minutes
			and loaded.get_resident(AKO).to_dict() == live_state and loaded.get_resident(HINA).to_dict() == live_hina
			and loaded.rel_graph.to_dict() == live_graph and loaded.registered_spaces == engine.registered_spaces
			and loaded.profiles[HINA].daily_intention_pool == engine.profiles[HINA].daily_intention_pool,
			"Round trip must exactly preserve clock, five needs, plans, diary, memory, negotiations, profiles and relationships"):
		return false
	var available: float = loaded.rel_graph.consume_daily_positive_quota(PLAYER, AKO, "verbal_kind", 10.0, 10.0, loaded.current_day)
	return _expect(available == 3.75 and not loaded.rel_graph.can_trigger_cooldown("global_test", 45.0, loaded.get_total_game_minutes())
		and loaded.rel_graph.get_affinity(PLAYER, AKO) == -33.125 and loaded.rel_graph.get_affinity(HINA, PLAYER) == 74.875,
		"Restored relations must preserve both affinity signs and enforce the saved quota/cooldown")
