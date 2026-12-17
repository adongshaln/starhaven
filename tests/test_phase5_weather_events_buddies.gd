extends SceneTree

const Sim = preload("res://scripts/sim/LifeSimEngine.gd")
const Planner = preload("res://scripts/sim/LightAIPlanner.gd")
const Resident = preload("res://scripts/sim/ResidentLifeState.gd")
const Characters = preload("res://scripts/CharacterCatalog.gd")
const World = preload("res://scripts/world/WorldCatalog.gd")
const Events = preload("res://scripts/world/WorldEventCatalog.gd")
const CAFE: String = "shop_cafe"
const FAIR: String = "cafe_dessert_fair"
const PARK: String = "outdoor_park"
const PICNIC: String = "park_sakura_picnic"
const BOOKSHOP: String = "shop_bookshop"
const YUUKA: String = "yuuka_pajama"
const NOA: String = "noa_pajama"

var _engines: Array[Sim] = []
var _save_path: String = ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(5001)
	_save_path = "user://test_phase5_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	var cases: Array[Callable] = [
		_test_weather_catalog_and_rollover, _test_rain_and_shelter, _test_town_event_lifecycle,
		_test_buddy_outings, _test_weather_event_save, _test_ai_world_context,
	]
	var passed: int = 0
	for test_case: Callable in cases:
		var success: bool = test_case.call()
		for engine: Sim in _engines:
			engine.free()
		_engines.clear()
		passed += int(success)
		print("[PHASE5] %s %s" % ["PASS" if success else "FAIL", test_case.get_method()])
	if FileAccess.file_exists(_save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_save_path))
	print("[PHASE5] %d/%d PASS" % [passed, cases.size()])
	quit(0 if passed == cases.size() else 1)


func _expect(condition: bool, detail: String) -> bool:
	if not condition:
		printerr("[PHASE5] " + detail)
	return condition


func _new_engine(world_mode: bool = true, populate: bool = false) -> Sim:
	var engine: Sim = Sim.new()
	root.add_child(engine)
	engine.planner.api_key = ""
	_engines.append(engine)
	if world_mode:
		engine.enable_world_simulation(populate)
	return engine


func _register(engine: Sim, id: String) -> Resident:
	var state: Resident = engine.register_resident(id, Characters.create_profile(id), World.get_home_space_for_character(id))
	state.day_plan.clear()
	state.idle_decision_timer = 100.0
	return state


func _step_minutes(engine: Sim, minutes: float) -> void:
	engine.step(minutes / Sim.GAME_MINUTES_PER_SCALED_SEC, 0.0, {}, true)


func _schedule_valid(events: Array[Dictionary], weather: String) -> bool:
	if events.size() != 2 or events[0]["end_hour"] > events[1]["start_hour"]:
		return false
	for event: Dictionary in events:
		var filter: PackedStringArray = event["weather_filter"]
		if not filter.is_empty() and not filter.has(weather):
			return false
	return true


func _capacity_ok(engine: Sim) -> bool:
	if not _expect(engine._count_away_from_home_residents() <= Sim.MAX_CONCURRENT_OUTSIDE_RESIDENTS, "Citywide outing limit exceeded"):
		return false
	for space: String in Sim.SPACE_SOFT_CAPS:
		if not _expect(engine._count_space_occupants_and_inbound(space) <= int(Sim.SPACE_SOFT_CAPS[space]), "Capacity exceeded at " + space):
			return false
	return true


func _has_note(state: Resident, phrase: String) -> bool:
	for entry: String in state.today_events:
		if entry.contains(phrase):
			return true
	return false


func _test_weather_catalog_and_rollover() -> bool:
	var weather_ids: PackedStringArray = Events.get_all_weather_ids()
	if not _expect(weather_ids == PackedStringArray(["sunny", "cloudy", "rainy", "sakura"])
			and Events.get_weather_spec("unknown") == Events.get_weather_spec("sunny")
			and Events.get_all_events().size() == 7, "Four ordered weather IDs and seven town events"):
		return false
	for event: Dictionary in Events.get_all_events():
		var venue: Dictionary = World.get_space(event["venue_space_id"])
		if not _expect(venue["building_id"] == event["venue_building_id"]
				and float(venue["open_hour"]) <= float(event["start_hour"])
				and float(venue["close_hour"]) >= float(event["end_hour"])
				and Resident.ACTION_RATES.has(event["featured_action"]), "Catalog venue, hours or action are invalid"):
			return false
		for id: String in event["preferred_chars"]:
			if not _expect(Characters.get_all_character_ids().has(id), "Unknown preferred character " + id):
				return false
	var last_weather: String = ""
	var scheduled_ids: Dictionary = {}
	for day: int in range(1, 37):
		var weather: String = Events.pick_daily_weather(day)
		if not _expect(Events.is_valid_weather(weather) and not (weather == "rainy" and last_weather == "rainy"), "No consecutive rainy days"):
			return false
		last_weather = weather
		for candidate: String in weather_ids:
			var events: Array[Dictionary] = Events.plan_daily_events(day, candidate)
			if not _expect(_schedule_valid(events, candidate) and events == Events.plan_daily_events(day, candidate),
					"Daily planning is deterministic, weather-compatible and non-overlapping"):
				return false
			if candidate == weather:
				for event: Dictionary in events:
					scheduled_ids[event["event_id"]] = true
	if not _expect(scheduled_ids.size() == Events.get_all_events().size(), "The automatic weather cycle gives all seven events a date"):
		return false

	var engine: Sim = _new_engine()
	var changes: Array[Array] = []
	engine.weather_changed.connect(func(old: String, weather: String, reason: String) -> void:
		changes.append([old, weather, reason]))
	if not _expect(engine.get_weather_id() == "sunny" and _schedule_valid(engine.get_daily_town_events(), "sunny")
			and not engine.set_weather("unknown") and engine.set_weather("sunny") and changes.is_empty(), "Initial sunny weather and validation"):
		return false
	for weather: String in ["cloudy", "rainy", "sakura", "sunny"]:
		var before: String = engine.get_weather_id()
		if not _expect(engine.cycle_weather() == weather and changes.back()[0] == before and changes.back()[1] == weather, "HUD cycle order and signal"):
			return false
	engine.jump_to_hour(23.95)
	_step_minutes(engine, 4.0)
	return _expect(engine.current_day == 2 and engine.get_weather_id() == Events.pick_daily_weather(2)
		and _schedule_valid(engine.get_daily_town_events(), engine.get_weather_id()) and changes.size() == 5
		and changes.back()[2] == "新一天的天气", "Midnight updates weather and plans two new events")


func _test_rain_and_shelter() -> bool:
	var engine: Sim = _new_engine()
	var mika: Resident = _register(engine, "mika")
	var hoshino: Resident = _register(engine, "hoshino")
	engine.jump_to_hour(10.0)
	if not _expect(engine.trigger_town_event_now(PICNIC) and engine.start_resident_commute(mika.agent_id, PARK, "", true),
			"Set up a picnic and a park visitor"):
		return false
	var ended: Array[Dictionary] = []
	engine.town_event_ended.connect(func(event: Dictionary) -> void: ended.append(event))
	hoshino.outing_cooldown_until_min = 0.0
	if not _expect(engine.set_weather("rainy") and engine.get_active_town_event().is_empty()
			and ended.size() == 1 and ended[0]["event_id"] == PICNIC and ended[0]["status"] == "ended",
			"Rain ends the current outdoor event once"):
		return false
	for event: Dictionary in Events.plan_daily_events(2, "rainy") + engine.get_daily_town_events():
		if not _expect(event["venue_space_id"] != PARK or event.get("status") == "ended", "Rain excludes outdoor events"):
			return false
	_step_minutes(engine, 1.0)
	var shelter: String = mika.commute_target_space
	if not _expect(mika.is_commuting and shelter in [CAFE, "shop_angel24", mika.home_space_id]
			and hoshino.commute_target_space != PARK and _capacity_ok(engine), "Idle residents seek shelter and other outings skip the park"):
		return false
	_step_minutes(engine, mika.commute_remaining_min)
	print("[PHASE5] Park visitor took shelter at %s" % mika.current_space_id)
	return _expect(not mika.is_commuting and mika.current_space_id == shelter, "The park visitor reaches shelter")


func _test_town_event_lifecycle() -> bool:
	var engine: Sim = _new_engine()
	var events: Array[Dictionary] = engine.get_daily_town_events()
	var first: Dictionary = events[0]
	var timeline: Array[Array] = []
	engine.town_event_started.connect(func(event: Dictionary) -> void:
		timeline.append([event["event_id"], event["status"]]))
	engine.town_event_ended.connect(func(event: Dictionary) -> void:
		timeline.append([event["event_id"], event["status"]]))
	_step_minutes(engine, float(first["start_hour"]) * 60.0 - engine.game_minutes - 1.0)
	if not _expect(timeline.is_empty() and engine.get_active_town_event().is_empty(), "Event remains upcoming before its start"):
		return false
	_step_minutes(engine, 1.0)
	if not _expect(engine.get_active_town_event().get("event_id") == first["event_id"], "Event activates at its exact start"):
		return false
	_step_minutes(engine, float(first["end_hour"]) * 60.0 - engine.game_minutes)
	if not _expect(timeline == [[first["event_id"], "active"], [first["event_id"], "ended"]]
			and engine.get_active_town_event().is_empty(), "Event ends at its exact end"):
		return false
	var second: Dictionary = events[1]
	_step_minutes(engine, float(second["end_hour"]) * 60.0 - engine.game_minutes + 1.0)
	if not _expect(timeline.slice(2) == [[second["event_id"], "active"], [second["event_id"], "ended"]],
			"A long step spanning an entire event emits both signals"):
		return false

	var town: Sim = _new_engine(true, true)
	town.jump_to_hour(10.75)
	var preferred: PackedStringArray = Events.get_event(FAIR)["preferred_chars"]
	for state: Resident in town.residents.values():
		state.day_plan.clear()
		state.idle_decision_timer = 100.0
		state.outing_cooldown_until_min = 0.0
		if not preferred.has(state.agent_id):
			town.set_resident_paused(state.agent_id, true)
	if not _expect(town.trigger_town_event_now(FAIR), "Force the café event during a morning outing"):
		return false
	var peak: int = 0
	for minute: int in range(17):
		_step_minutes(town, 1.0)
		if not _capacity_ok(town):
			return false
		peak = maxi(peak, town._count_space_occupants_and_inbound(CAFE))
	var attendance: int = 0
	for id: String in town.get_residents_in_space(CAFE):
		if _has_note(town.get_resident(id), "参加了街角甜品咖啡馆的限定草莓松饼特卖"):
			attendance += 1
	print("[PHASE5] Café peak=%d, diary attendance=%d, automatic lifecycle=%s" % [peak, attendance, str(timeline)])
	return _expect(peak == Sim.SPACE_SOFT_CAPS[CAFE] and attendance == peak, "Fair attracts visitors up to capacity and records their attendance")


func _test_buddy_outings() -> bool:
	var engine: Sim = _new_engine()
	var yuuka: Resident = _register(engine, YUUKA)
	var noa: Resident = _register(engine, NOA)
	engine.rel_graph.set_affinity(YUUKA, NOA, 80.0)
	var groups: Array[Array] = []
	engine.buddy_outing_formed.connect(func(leader: String, partner: String, target: String, group: String, reason: String) -> void:
		groups.append([leader, partner, target, group, reason]))
	_step_minutes(engine, 5.0)
	if not _expect(groups.is_empty() and not yuuka.is_commuting and not noa.is_commuting, "Buddies respect the opening stagger"):
		return false
	engine.jump_to_hour(13.0)
	_step_minutes(engine, 1.0)
	var group: Dictionary = engine.get_buddy_group_for_resident(YUUKA)
	if not _expect(groups.size() == 1 and not group.is_empty() and groups[0][0] == YUUKA
			and groups[0][1] == NOA and groups[0][2] == BOOKSHOP and groups[0][3] == group["group_id"]
			and group == engine.get_buddy_group_for_resident(NOA)
			and noa.commute_target_space == yuuka.commute_target_space
			and noa.commute_remaining_min == yuuka.commute_remaining_min and _capacity_ok(engine), "Both friends reserve seats and depart together"):
		return false
	var commuters: Array[Dictionary] = engine.get_commuting_residents()
	if not _expect(commuters.size() == 2 and commuters[0]["agent_id"] == NOA
			and commuters[0]["buddy_partner_id"] == YUUKA and commuters[1]["buddy_partner_id"] == NOA
			and commuters[0]["buddy_group_id"] == group["group_id"] and commuters[1]["buddy_group_id"] == group["group_id"],
			"Street snapshot includes group and partner IDs"):
		return false
	engine.set_commute_arrival_hold(NOA, true)
	_step_minutes(engine, yuuka.commute_remaining_min)
	if not _expect(not yuuka.is_commuting and noa.is_commuting and engine.active_buddy_groups.size() == 1
			and _capacity_ok(engine), "Hold keeps the group until the second arrival"):
		return false
	engine.set_commute_arrival_hold(NOA, false)
	if not _expect(engine.active_buddy_groups.is_empty() and engine.get_residents_in_space(BOOKSHOP) == [NOA, YUUKA]
			and _has_note(yuuka, "一起前往") and _has_note(noa, "一起前往") and _capacity_ok(engine), "Buddy group clears after arrival and both diaries record the outing"):
		return false

	var limited: Sim = _new_engine()
	var leader: Resident = _register(limited, YUUKA)
	var partner: Resident = _register(limited, NOA)
	var guest: Resident = _register(limited, "kisaki")
	limited.rel_graph.set_affinity(YUUKA, NOA, 80.0)
	limited.jump_to_hour(13.0)
	limited.start_resident_commute(guest.agent_id, BOOKSHOP, "", true)
	limited.set_resident_paused(guest.agent_id, true)
	_step_minutes(limited, 1.0)
	print("[PHASE5] Buddy group %s reached %s and cleared" % [group["group_id"], BOOKSHOP])
	return _expect(leader.commute_target_space == BOOKSHOP and partner.commute_target_space != BOOKSHOP
		and limited.active_buddy_groups.is_empty() and _capacity_ok(limited), "One free seat permits a solo outing only")


func _test_weather_event_save() -> bool:
	var engine: Sim = _new_engine()
	engine.set_weather("sakura")
	engine.jump_to_hour(15.0)
	var before: Array[Dictionary] = engine.get_daily_town_events()
	var active: Dictionary = engine.get_active_town_event()
	if not _expect(active.get("event_id") == FAIR and engine.save_to_file(_save_path), "Save sakura and an active café event"):
		return false
	var loaded: Sim = _new_engine(false)
	if not _expect(loaded.load_from_file(_save_path) and loaded.get_weather_id() == "sakura"
			and loaded.get_daily_town_events() == before and loaded.get_active_town_event() == active,
			"V2 round trip restores event statuses and native catalog field types"):
		return false
	_step_minutes(loaded, 90.0)
	if not _expect(loaded.get_active_town_event().is_empty() and loaded.get_daily_town_events().back()["status"] == "ended",
			"Restored active event still ends on schedule"):
		return false
	var legacy: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_save_path))
	for field: String in ["current_weather", "daily_town_events", "active_town_event"]:
		legacy.erase(field)
	var file: FileAccess = FileAccess.open(_save_path, FileAccess.WRITE)
	if not _expect(file != null, "Open the legacy-save fixture"):
		return false
	file.store_string(JSON.stringify(legacy))
	file.close()
	if not _expect(loaded.load_from_file(_save_path) and loaded.get_weather_id() == "sunny"
			and loaded.get_active_town_event().is_empty() and loaded.get_daily_town_events().is_empty(),
			"Old V2 fields default safely"):
		return false
	_step_minutes(loaded, 0.0)
	return _expect(_schedule_valid(loaded.get_daily_town_events(), "sunny"), "Legacy world rebuilds its schedule on the next step")


func _test_ai_world_context() -> bool:
	var engine: Sim = _new_engine()
	var state: Resident = _register(engine, YUUKA)
	var planner: Planner = engine.planner
	var answers: Array[Dictionary] = []
	var reflections: Array[Dictionary] = []
	planner.user_response_ready.connect(func(_id: int, _agent: String, response: Dictionary, online: bool, _note: String) -> void:
		if not online:
			answers.append(response))
	planner.sleep_reflection_ready.connect(func(_id: int, _agent: String, _day: int, result: Dictionary, online: bool, _note: String) -> void:
		if not online:
			reflections.append(result))
	engine.jump_to_hour(14.0)
	engine.set_weather("rainy")
	var context: Dictionary = engine._make_context(state)
	var decision: Dictionary = {"verdict": "chat", "tier_id": "friendly"}
	if not _expect(context["weather_id"] == "rainy" and context["weather_name"] == "细雨绵绵"
			and not str(context["weather_hint"]).is_empty() and context["active_event_title"] == "限定草莓松饼特卖"
			and context["active_event_venue"] == "街角甜品咖啡馆", "Engine passes weather and current event context"):
		return false
	planner.request_user_response(YUUKA, "外面在下雨吗？", context, decision, true)
	planner.request_user_response(YUUKA, "今天有什么活动？", context, decision, true)
	engine.set_weather("sakura")
	planner.request_user_response(YUUKA, "今天过得怎么样？", engine._make_context(state), decision, true)
	if not _expect(answers.size() == 3 and str(answers[0]["reply"]).contains("细雨")
			and str(answers[1]["reply"]).contains("限定草莓松饼特卖") and str(answers[2]["reply"]).contains("樱花"),
			"Offline chat mentions rain, the requested event and sakura"):
		return false
	for answer: Dictionary in answers:
		var decoded: Variant = JSON.parse_string(JSON.stringify(answer))
		if not _expect(decoded is Dictionary and decoded["verdict"] == "chat" and decoded["schedule"].is_empty()
				and str(decoded["reply"]).length() <= 48 and str(decoded["reply"]).contains("重点"), "Chat JSON keeps its schema and Yuuka's voice"):
			return false
	for day: int in [0, 1]:
		var messages: Array[Dictionary] = planner._build_messages({"context": context, "reflected_day": day, "decision": decision}, "镇上怎么样？")
		var payload: Dictionary = JSON.parse_string(messages[1]["content"])
		if not _expect(str(payload["world_background"]).contains("细雨绵绵")
				and str(payload["world_background"]).contains("街角甜品咖啡馆正在举行「限定草莓松饼特卖」"), "Online chat and reflection include current town context"):
			return false
	state.record_event("13:00", "约了诺亚一起前往街角甜品咖啡馆")
	state.record_event("13:16", "参加了街角甜品咖啡馆的限定草莓松饼特卖")
	state.record_event("17:00", "在桌上贴了绿色便签")
	state.record_event("18:00", "准备回家")
	planner.request_sleep_reflection(YUUKA, 1, engine._make_context(state), true)
	if not _expect(reflections.size() == 1, "Offline reflection completed"):
		return false
	var summary: String = reflections[0]["day_summary"]
	engine.start_resident_commute(YUUKA, PARK, "", true)
	var mood: float = state.mood
	_step_minutes(engine, 2.0)
	return _expect(summary.contains("一起前往") and summary.contains("限定草莓松饼特卖") and summary.contains("绿色便签")
		and is_equal_approx(state.mood, mood + 0.2), "Reflection retains outing highlights and sakura gently improves outdoor mood")
