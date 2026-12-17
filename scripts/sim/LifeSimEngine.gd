class_name LifeSimEngine
extends Node

signal day_changed(new_day: int)
signal resident_task_assigned(agent_id: String, task: Dictionary, mode: String)
signal resident_action_rejected(agent_id: String, target_id: String, action_name: String, verdict: String, bubble: String)
signal resident_spoke(agent_id: String, text: String, emotion: String, verdict: String)
signal resident_negotiation_offered(agent_id: String, prompt_text: String, options: Array[Dictionary])
signal resident_negotiation_closed(agent_id: String, resolution: String)
signal resident_reflection_ready(agent_id: String, reflected_day: int, reflection: Dictionary)
signal relationship_changed(id_a: String, id_b: String, new_affinity: float, tier_id: String, reason: String)
signal sim_log_emitted(tag: String, message: String, color_hex: String)
signal resident_commute_started(agent_id: String, from_space: String, to_space: String, travel_minutes: float, reason: String)
signal resident_space_changed(agent_id: String, old_space: String, new_space: String)
signal space_layout_changed(space_id: String, layout: Dictionary)
signal weather_changed(old_weather: String, new_weather: String, reason: String)
signal town_event_started(event_data: Dictionary)
signal town_event_ended(event_data: Dictionary)
signal buddy_outing_formed(leader_id: String, partner_id: String, target_space: String, group_id: String, reason: String)

const Valley = preload("res://scripts/sim/ValleyState.gd")
var valley := Valley.new()
var valley_active := false

const SaveArchive = preload("res://scripts/settlement/SaveArchive.gd")
const FourSeasons = preload("res://scripts/settlement/Town.gd")
var township: FourSeasons = null

const Journal = preload("res://scripts/sim/TownJournal.gd")
var journal := Journal.new()

const Profile = preload("res://scripts/ChibiProfile.gd")
const Catalog = preload("res://scripts/CharacterCatalog.gd")
const Relations = preload("res://scripts/sim/RelationshipGraph.gd")
const Resident = preload("res://scripts/sim/ResidentLifeState.gd")
const Evaluator = preload("res://scripts/sim/ComplianceEvaluator.gd")
const Planner = preload("res://scripts/sim/LightAIPlanner.gd")
const World = preload("res://scripts/world/WorldCatalog.gd")
const WorldEvents = preload("res://scripts/world/WorldEventCatalog.gd")
const Furniture = preload("res://scripts/FurnitureCatalog.gd")

const GAME_MINUTES_PER_SCALED_SEC: float = 2.0
const MINUTES_PER_DAY: float = 1440.0
const REFLECTION_EVENING_MIN: float = 20.5 * 60.0
const REFLECTION_MORNING_MIN: float = 4.0 * 60.0
const PLAYER_ID: String = Relations.PLAYER_ID
const WORLD_STEP_SECONDS: float = 3.0
const OUTING_COOLDOWN_MIN: float = 90.0
const ENCOUNTER_COOLDOWN_MIN: float = 120.0
const SPACE_SOFT_CAPS: Dictionary = {
	"outdoor_park": 3,
	"shop_cafe": 3,
	"shop_bookshop": 2,
	"shop_angel24": 2,
	"club_gamedev": 3,
	"club_prefect": 3,
}
const NORMAL_SPACE_CAPS: Dictionary = {
	"outdoor_park": 3,
	"shop_cafe": 2,
	"shop_bookshop": 2,
	"shop_angel24": 2,
	"club_gamedev": 3,
	"club_prefect": 2,
}
const HOME_VISIT_SOFT_CAP: int = 3
const FRIEND_VISIT_MIN_AFFINITY: float = 48.0
const CROWD_DISPERSION_MIN_RESIDENTS: int = 4
const MAX_CONCURRENT_OUTSIDE_RESIDENTS: int = 8

var current_day: int = 1
var game_minutes: float = 480.0
var registered_spaces: Dictionary = {"room_ako": true}
var space_whitelists: Dictionary = {"room_ako": Resident.DEFAULT_SPACE_WHITELIST.duplicate(true)}
var rel_graph: Relations = Relations.new()
var evaluator: Evaluator = Evaluator.new()
var planner: Planner
var residents: Dictionary = {}
var profiles: Dictionary = {}
var world_mode_enabled: bool = false
var active_view_space_id: String = "room_ako"
var space_layouts: Dictionary = {}
var current_weather: String = "sunny"
var daily_town_events: Array[Dictionary] = []
var active_town_event: Dictionary = {}
var active_buddy_groups: Dictionary = {}

var _user_decisions: Dictionary = {}
var _next_task_token: int = 0
var _world_furniture_slots: Dictionary = {}
var _away_since_total_min: Dictionary = {}
var _initial_stagger_ready: Dictionary = {}
var _commute_arrival_holds: Dictionary = {}
var _next_buddy_group: int = 0


func _init() -> void:
	valley.action.connect(_on_valley_action)
	planner = Planner.new()
	planner.name = "LightAIPlanner"
	planner.user_response_ready.connect(_on_user_response)
	planner.sleep_reflection_ready.connect(_on_sleep_reflection)
	add_child(planner)


func get_total_game_minutes() -> float:
	return float(current_day - 1) * MINUTES_PER_DAY + game_minutes


func enable_world_simulation(populate_all_16_residents: bool = true) -> void:
	var entering_world: bool = not world_mode_enabled
	world_mode_enabled = true
	_initialize_world_spaces()
	if populate_all_16_residents:
		for character_id: String in Catalog.get_all_character_ids():
			if not residents.has(character_id):
				register_resident(character_id, Catalog.create_profile(character_id),
					World.get_home_space_for_character(character_id))
	for state: Resident in residents.values():
		var profile: Profile = profiles[state.agent_id]
		var home: String = World.get_home_space_for_character(profile.character_id)
		if home.is_empty():
			home = state.home_space_id if not World.get_district_for_space(state.home_space_id).is_empty() else "room_ako"
		_set_world_home(state, home)
		state.in_room = true
		var needs_relocation: bool = entering_world or World.get_district_for_space(state.current_space_id).is_empty()
		if needs_relocation and not state.is_commuting and state.current_space_id != home:
			var previous_cooldown: float = state.outing_cooldown_until_min
			start_resident_commute(state.agent_id, home, "入住归属住址", true)
			state.outing_cooldown_until_min = previous_cooldown
		_initialize_outing_stagger(state, profile.character_id)
	if daily_town_events.is_empty():
		_plan_town_events()
		_sync_town_events()


## Seed a new town only. The normal commute lifecycle owns departure, arrival,
## capacity and persistence. Never reset a continuing game to this arrangement.
func start_morning_rounds() -> void:
	if not world_mode_enabled or current_day != 1 or not is_equal_approx(game_minutes, 480.0):
		return
	var departures := {
		"ako_uniform": ["club_prefect", "送值班表到风纪委员会"],
		"shiroko_riding": ["outdoor_park", "到街心公园晨练"],
		"yuuka_pajama": ["shop_angel24", "去便利店买早餐"],
		"midori_maid": ["club_gamedev", "给社团送画稿"],
		"mika": ["outdoor_park", "去公园散步"],
	}
	for aid: String in departures:
		var state := get_resident(aid)
		if state == null or state.is_paused or state.is_commuting or not state.task_queue.is_empty() or state.task_phase != "idle":
			continue
		var trip: Array = departures[aid]
		var destination: String = trip[0]
		if current_weather == "rainy" and destination == "outdoor_park":
			continue
		if _has_outing_capacity(state, destination) and _count_away_from_home_residents() < MAX_CONCURRENT_OUTSIDE_RESIDENTS:
			state.record_event(_clock_text(), trip[1])
			start_resident_commute(aid, destination, trip[1])
	for state: Resident in residents.values():
		if not state.is_commuting:
			state.outing_cooldown_until_min = minf(state.outing_cooldown_until_min,
				get_total_game_minutes() + 8.0 + float(state.agent_id.hash() % 69))


func begin_four_seasons(world_seed: int, town_name := "星穗镇", copy_legacy := false) -> void:
	enable_world_simulation(true)
	township = FourSeasons.new()
	township.new_game(self, world_seed, town_name, copy_legacy)
	set_weather(township.street_weather(), "新学期")


func _at_valley(state: Resident) -> bool:
	if township != null:
		return state.agent_id in township.staff.pupils and (valley_active or township.staff.is_busy(state.agent_id))
	return valley_active and Valley.CREW.has(state.agent_id)


func _on_valley_action(kind: String, details: Dictionary) -> void:
	if kind == "wish":
		var resident := get_resident(details.recipient)
		if resident != null:
			resident.mood += 10.0
			resident.stress -= 5.0
			resident.record_event(_clock_text(), details.reply)
			resident.add_long_term_memory("老师为我留了%s。%s" % [Valley.CROPS[details.crop].name,details.reply])
			_change_player_affinity(resident.agent_id, 4.0, "星穗镇的心愿")
			sim_log_emitted.emit("小镇心愿", resident.display_name+"  "+str(details.reply),"#267961")
		return
	if kind == "team":
		for aid: String in Valley.CREW:
			var helper := get_resident(aid)
			if helper != null: helper.record_event(_clock_text(),"和老师一起整理了农田。")
		return
	if kind not in ["build", "meal", "offer"]:
		return
	var note: String = details.message
	if kind == "offer":
		note = "老师在星穗祭坛献上了%s，换来了 %d 点。" % [Valley.CROPS[details.crop].name, details.earned]
	elif kind == "meal":
		note = "大家一起吃了老师做的%s料理。" % Valley.CROPS[details.crop].name
	for state: Resident in residents.values():
		var aid := state.agent_id
		if kind == "meal":
			state.hunger += 12.0
			state.stress -= 6.0
			state.mood += 5.0
		elif kind == "build":
			state.mood += 4.0
			state.add_long_term_memory("我们一起建好了%s。" % Valley.PLANS[details.key].name)
		if not Valley.CREW.has(aid): continue
		state.record_event(_clock_text(), note)
		if kind == "build" or (aid == valley.leader and kind == "meal"):
			_change_player_affinity(aid, 2.0, "一起建设星穗镇")
	sim_log_emitted.emit("星穗镇", note, "#267961")


func deliver_parcel(job: String, aid: String) -> Dictionary:
	var state := get_resident(aid)
	if state == null or not journal.parcels.has(job):
		return {}
	var reply: String = journal.letter(job)[2]
	var reward := journal.hand_over(job, aid)
	if reward == 0:
		return {}
	var item: String = Journal.JOBS[job].name
	var note := "收到了老师送来的「%s」。%s" % [item, reply]
	state.record_event(_clock_text(), note)
	state.add_long_term_memory(note)
	state.mood += 8.0
	state.social += 6.0
	state.stress -= 5.0
	if job == "griddle":
		state.hunger += 14.0
	var old := rel_graph.get_affinity(PLAYER_ID, aid)
	var now := _change_player_affinity(aid, 3.0 + reward, "小镇委托")
	if township != null:
		township.flags.mail = current_day
		township.book.note("parcel/" + job + "/" + aid, current_day, "来自街区的回信", state.display_name + "　" + reply)
	_speak(state, reply, "happy", "chat", 4.0)
	return {"reply":reply, "reward":reward, "affinity":now - old}


func send_postcard(aid: String, key: String) -> bool:
	var state := get_resident(aid)
	if state == null or not Journal.POSTCARDS.has(key) or aid in journal.mail or journal.stamps < 1:
		return false
	journal.stamps -= 1
	journal.mail[aid] = key
	var note := "老师寄来了「%s」明信片。上面写着“%s”" % [Journal.POSTCARDS[key][0], Journal.POSTCARDS[key][1]]
	state.record_event(_clock_text(), note)
	state.add_long_term_memory(note)
	var thoughtful := (key == "rest" and state.stress >= 50) or (key == "company" and state.social < 50) or (key == "joy" and state.mood < 50)
	match key:
		"rest": state.stress -= 15.0
		"company": state.social += 15.0
		"joy": state.mood += 15.0
	_change_player_affinity(aid, 4.0 if thoughtful else 2.0, "收到明信片")
	sim_log_emitted.emit("明信片", "%s收到了「%s」。" % [state.display_name, Journal.POSTCARDS[key][0]], "#167965")
	return true


func greet_on_street(aid: String) -> String:
	var state := get_resident(aid)
	if state == null:
		return ""
	var goal := state.commute_target_space if state.is_commuting else state.current_space_id
	var venue := str(World.get_space(goal).get("display_name", "长街"))
	if _take_cooldown(aid, "street_wave", 30.0):
		state.mood += 2.0
		state.social += 3.0
		state.record_event(_clock_text(), "在街上和老师挥了挥手。")
		_change_player_affinity(aid, 1.0, "街头问候")
	if current_weather == "rainy":
		return "路面有点滑，记得带伞喔。"
	if goal == "outdoor_park":
		return "去公园看看吧，喷泉那边很凉快。"
	return "我正要去%s，要一起吗？" % venue


func set_weather(weather_id: String, reason: String = "天气变化") -> bool:
	if not WorldEvents.is_valid_weather(weather_id):
		return false
	if weather_id == current_weather:
		return true
	var old_weather: String = current_weather
	current_weather = weather_id
	if township == null:
		valley.advance(0.0, current_weather)
	if world_mode_enabled:
		if not active_town_event.is_empty() and not _event_matches_weather(active_town_event):
			var venue: Dictionary = World.get_space(active_town_event["venue_space_id"])
			if venue.get("space_kind") == "outdoor":
				sim_log_emitted.emit("town_event", "天气转变，%s提前结束" % active_town_event["title"], "#63729A")
				_end_town_event(true)
		_refresh_upcoming_town_events()
	weather_changed.emit(old_weather, current_weather, reason)
	sim_log_emitted.emit("weather", "%s · %s" % [get_weather_spec()["display_name"], reason], "#63729A")
	return true


func cycle_weather() -> String:
	set_weather(WorldEvents.get_next_weather_cycle(current_weather), "手动切换天气")
	return current_weather


func get_weather_id() -> String:
	return current_weather


func get_weather_spec() -> Dictionary:
	return WorldEvents.get_weather_spec(current_weather)


func get_active_town_event() -> Dictionary:
	return active_town_event.duplicate(true)


func get_daily_town_events() -> Array[Dictionary]:
	return daily_town_events.duplicate(true)


func trigger_town_event_now(event_id: String) -> bool:
	var event: Dictionary = WorldEvents.get_event(event_id)
	if event.is_empty():
		return false
	var hour: float = game_minutes / 60.0
	if hour < float(event["start_hour"]) or hour >= float(event["end_hour"]):
		event["end_hour"] = minf(24.0, hour + float(event["end_hour"]) - float(event["start_hour"]))
	event["start_hour"] = hour
	_end_town_event(true)
	for scheduled: Dictionary in daily_town_events.duplicate():
		if scheduled["event_id"] == event_id or (scheduled["status"] == "upcoming"
				and float(scheduled["start_hour"]) < float(event["end_hour"])):
			daily_town_events.erase(scheduled)
	event["status"] = "active"
	daily_town_events.append(event)
	_refresh_upcoming_town_events()
	_start_town_event(event)
	return true


func get_buddy_group_for_resident(agent_id: String) -> Dictionary:
	var state: Resident = get_resident(agent_id)
	if state != null and state.in_room and state.is_commuting:
		for group: Dictionary in active_buddy_groups.values():
			if group["target_space"] == state.commute_target_space and group["members"].has(agent_id):
				return group.duplicate(true)
	return {}


func set_active_view_space(space_id: String) -> void:
	active_view_space_id = space_id


func get_space_layout(space_id: String) -> Dictionary:
	var layout: Dictionary = space_layouts.get(space_id, {})
	return layout.duplicate(true)


func set_space_layout(space_id: String, layout: Dictionary, whitelist: Dictionary = {}) -> void:
	var clean_space: String = space_id.strip_edges()
	if clean_space.is_empty():
		return
	var resolved_layout: Dictionary = layout.duplicate(true)
	space_layouts[clean_space] = resolved_layout
	_update_world_furniture_slots(clean_space, resolved_layout)
	var space: Dictionary = World.get_space(clean_space)
	var resolved_whitelist: Dictionary = whitelist
	if resolved_whitelist.is_empty():
		resolved_whitelist = World.build_whitelist_for_layout(resolved_layout, str(space.get("space_kind", "residence")))
	set_space_whitelist(clean_space, resolved_whitelist)
	space_layout_changed.emit(clean_space, resolved_layout.duplicate(true))


func start_resident_commute(agent_id: String, target_space_id: String, reason: String = "", instant: bool = false) -> bool:
	var state: Resident = get_resident(agent_id)
	if not world_mode_enabled or state == null or state.is_commuting or state.current_space_id == target_space_id:
		return false
	if World.get_district_for_space(target_space_id).is_empty():
		return false
	_begin_resident_commute(state, target_space_id, reason)
	_announce_resident_commute(state, instant)
	return true


func _begin_resident_commute(state: Resident, target_space_id: String, reason: String) -> void:
	var from: String = state.current_space_id
	var travel_min: float = World.get_travel_minutes(from, target_space_id)
	state.is_commuting = true
	state.commute_from_space = from
	state.commute_target_space = target_space_id
	state.commute_remaining_min = travel_min
	state.commute_total_min = travel_min
	state.commute_reason = reason
	if target_space_id != state.home_space_id:
		state.outing_cooldown_until_min = get_total_game_minutes() + OUTING_COOLDOWN_MIN
	_reset_task(state)
	state.task_queue.clear()
	state.is_paused = false
	state.pause_reason = ""
	state.reflection_in_flight_day = 0
	_user_decisions.erase(state.agent_id)
	planner.invalidate_resident_requests(state.agent_id, true)
	_close_negotiation(state, "commuting")


func _announce_resident_commute(state: Resident, instant: bool = false) -> void:
	if instant or state.commute_total_min <= 0.0:
		_finish_resident_commute(state)
	else:
		resident_commute_started.emit(state.agent_id, state.commute_from_space, state.commute_target_space,
			state.commute_total_min, state.commute_reason)


func invite_resident_to_space(agent_id: String, target_space_id: String, instant: bool = false) -> Dictionary:
	var state: Resident = get_resident(agent_id)
	if not world_mode_enabled or state == null or World.get_district_for_space(target_space_id).is_empty():
		return {"accepted": false, "verdict": "refuse", "reason": "无法安排这次邀请"}
	var affinity: float = rel_graph.get_affinity(PLAYER_ID, agent_id)
	if affinity < -20.0:
		return {"accepted": false, "verdict": "ignore_cold" if affinity < -60.0 else "refuse", "reason": "目前想独处"}
	if state.is_commuting:
		return {"accepted": false, "verdict": "refuse", "reason": "正在前往另一处空间"}
	var reason: String = "应玩家邀请前往"
	var started: bool = start_resident_commute(agent_id, target_space_id, reason, instant)
	return {"accepted": true, "verdict": "accept", "reason": reason if started else "已经在受邀地点",
		"commute_started": started, "target_space_id": target_space_id}


func set_commute_arrival_hold(agent_id: String, held: bool) -> void:
	var state: Resident = get_resident(agent_id)
	if state == null:
		return
	if held:
		_commute_arrival_holds[agent_id] = true
	elif _commute_arrival_holds.erase(agent_id) and state.is_commuting and state.commute_remaining_min <= 0.000001:
		_finish_resident_commute(state)


func complete_held_commute(agent_id: String) -> bool:
	var state: Resident = get_resident(agent_id)
	if state == null or not state.is_commuting or not _commute_arrival_holds.has(agent_id):
		return false
	_finish_resident_commute(state)
	return true


func get_residents_in_space(space_id: String) -> Array[String]:
	var ids: Array[String] = []
	for state: Resident in residents.values():
		if state.in_room and not state.is_commuting and state.current_space_id == space_id:
			ids.append(state.agent_id)
	ids.sort()
	return ids


func get_commuting_residents() -> Array[Dictionary]:
	var commuters: Array[Dictionary] = []
	var ids: Array = residents.keys()
	ids.sort()
	for id: String in ids:
		var state: Resident = residents[id]
		if state.is_commuting:
			var group: Dictionary = get_buddy_group_for_resident(id)
			var partner_id: String = ""
			if not group.is_empty():
				var members: Array[String] = group["members"]
				partner_id = members[1] if members[0] == id else members[0]
			commuters.append({
				"agent_id": state.agent_id, "from_space": state.commute_from_space, "to_space": state.commute_target_space,
				"remaining_min": state.commute_remaining_min, "total_min": state.commute_total_min, "reason": state.commute_reason,
				"progress": 1.0 - state.commute_remaining_min / state.commute_total_min if state.commute_total_min > 0.0 else 1.0,
				"buddy_group_id": str(group.get("group_id", "")), "buddy_partner_id": partner_id,
			})
	return commuters


func get_district_occupancy_summary(district_id: String) -> Dictionary:
	var buildings: Array[Dictionary] = []
	var total_residents: int = 0
	var commuting_count: int = 0
	for building: Dictionary in World.get_enterable_buildings(district_id):
		var units: Array[Dictionary] = []
		var building_count: int = 0
		for space_id: String in building["unit_space_ids"]:
			var snapshots: Array[Dictionary] = []
			for id: String in get_residents_in_space(space_id):
				snapshots.append(get_resident_snapshot(id))
			units.append({"space_id": space_id, "residents": snapshots, "total_residents": snapshots.size()})
			building_count += snapshots.size()
		buildings.append({"building_id": building["building_id"], "units": units, "total_residents": building_count})
		total_residents += building_count
	# Attribute each commuter to the destination district so district counts can be summed.
	for state: Resident in residents.values():
		if state.is_commuting and World.get_district_for_space(state.commute_target_space) == district_id:
			commuting_count += 1
	return {"district_id": district_id, "buildings": buildings, "total_residents": total_residents, "commuting_count": commuting_count}


func register_resident(agent_id: String, profile: Profile, space_id: String = "room_ako") -> Resident:
	if agent_id.is_empty() or agent_id == PLAYER_ID or profile == null:
		return null
	var existing: Resident = get_resident(agent_id)
	if existing != null:
		return existing
	var state: Resident = Resident.new()
	state.init_from_profile(profile, current_day, space_id)
	state.agent_id = agent_id
	if world_mode_enabled:
		var home: String = World.get_home_space_for_character(profile.character_id)
		if not home.is_empty():
			_set_world_home(state, home)
		_initialize_outing_stagger(state, profile.character_id)
	residents[agent_id] = state
	profiles[agent_id] = profile
	registered_spaces[state.current_space_id] = true
	registered_spaces[state.home_space_id] = true
	if not rel_graph.has_relation(PLAYER_ID, agent_id):
		rel_graph.set_affinity(PLAYER_ID, agent_id, profile.initial_player_affinity, "", current_day)
	for other_id: String in profiles:
		if other_id == agent_id:
			continue
		var other: Profile = profiles[other_id]
		if not rel_graph.has_relation(agent_id, other_id):
			var preset_affinity: float = Catalog.get_preset_pair_affinity(profile.character_id, other.character_id)
			rel_graph.set_affinity(agent_id, other_id, preset_affinity, "", current_day)
	return state


func set_space_whitelist(space_id: String, whitelist: Dictionary) -> void:
	var clean_space: String = space_id.strip_edges()
	if clean_space.is_empty():
		return
	var normalized: Dictionary = _normalize_whitelist(whitelist)
	space_whitelists[clean_space] = normalized
	registered_spaces[clean_space] = true
	for id: String in residents.keys():
		var state: Resident = get_resident(id)
		if state == null or state.current_space_id != clean_space:
			continue
		if not state.active_task.is_empty():
			var act: String = str(state.active_task.get("action", ""))
			var tgt: String = str(state.active_task.get("target", ""))
			if not Resident.is_allowed_action(act, tgt, normalized):
				notify_task_aborted(id, "家具布局已更新")
		if not state.task_queue.is_empty():
			var kept: Array[Dictionary] = []
			for q_task: Dictionary in state.task_queue:
				var q_act: String = str(q_task.get("action", ""))
				var q_tgt: String = str(q_task.get("target", ""))
				if Resident.is_allowed_action(q_act, q_tgt, normalized):
					kept.append(q_task)
			state.task_queue = kept


func get_space_whitelist(space_id: String) -> Dictionary:
	var raw: Variant = space_whitelists.get(space_id, null)
	if raw is Dictionary:
		return (raw as Dictionary).duplicate(true)
	return Resident.DEFAULT_SPACE_WHITELIST.duplicate(true)


func set_resident_in_room(agent_id: String, active: bool) -> void:
	var state: Resident = get_resident(agent_id)
	if state == null:
		return
	if not active:
		_reset_task(state)
		state.task_queue.clear()
		_close_negotiation(state, "left_room")
		planner.invalidate_resident_requests(agent_id, world_mode_enabled)
		_user_decisions.erase(agent_id)
		state.reflection_in_flight_day = 0
		state.is_paused = false
		state.pause_reason = ""
		state.in_room = false
		_prune_buddy_groups()
	else:
		state.in_room = true
		state.idle_decision_timer = 3.0


func get_in_room_resident_ids(space_id: String = "") -> Array[String]:
	var result: Array[String] = []
	for id: String in residents.keys():
		var state: Resident = get_resident(id)
		if state == null or not state.in_room:
			continue
		if not (world_mode_enabled and state.is_commuting) and (space_id.is_empty() or state.current_space_id == space_id):
			result.append(id)
	return result


func unregister_resident(agent_id: String) -> void:
	var state: Resident = get_resident(agent_id)
	if state == null:
		return
	planner.invalidate_resident_requests(agent_id, world_mode_enabled)
	_user_decisions.erase(agent_id)
	_away_since_total_min.erase(agent_id)
	_initial_stagger_ready.erase(agent_id)
	_commute_arrival_holds.erase(agent_id)
	residents.erase(agent_id)
	profiles.erase(agent_id)
	_prune_buddy_groups()
	_close_negotiation(state, "unregistered")


func get_resident(agent_id: String) -> Resident:
	return residents.get(agent_id) as Resident


func step(scaled_dt: float, real_dt: float, space_furniture_snapshot: Dictionary = {}, instant_mock_ai: bool = false) -> void:
	var elapsed_real: float = maxf(0.0, real_dt) if is_finite(real_dt) else 0.0
	for state: Resident in residents.values():
		if state.in_room:
			state.special_emotion_timer = maxf(0.0, state.special_emotion_timer - elapsed_real)
	if world_mode_enabled:
		_prune_buddy_groups()
		if daily_town_events.is_empty():
			_plan_town_events()
		_sync_town_events()
	if scaled_dt <= 0.0 or not is_finite(scaled_dt):
		for state: Resident in residents.values():
			if state.in_room:
				_expire_negotiation(state)
		return

	var remaining: float = scaled_dt
	while remaining > 0.0:
		var start_minute: float = game_minutes
		var until_midnight: float = maxf(0.0, MINUTES_PER_DAY - start_minute) / GAME_MINUTES_PER_SCALED_SEC
		var duration: float = minf(remaining, until_midnight)
		var commuters: Array[Resident] = []
		if world_mode_enabled and duration > 0.0:
			duration = minf(duration, WORLD_STEP_SECONDS)
			duration = minf(duration, _minutes_until_town_event_boundary() / GAME_MINUTES_PER_SCALED_SEC)
			_record_world_encounters(_companions_by_space())
			if not active_town_event.is_empty():
				var preferred_chars: PackedStringArray = active_town_event.get("preferred_chars", PackedStringArray())
				for state: Resident in residents.values():
					if get_resident(state.agent_id) != state:
						continue
					var prof: Profile = profiles.get(state.agent_id) as Profile
					if prof != null and preferred_chars.has(prof.character_id) and state.in_room and not state.is_commuting:
						_try_world_movement(state)
			for state: Resident in residents.values():
				if get_resident(state.agent_id) != state:
					continue
				if state.in_room and not state.is_commuting:
					_try_world_movement(state)
			for state: Resident in residents.values():
				if state.is_commuting:
					commuters.append(state)
					if state.commute_remaining_min > 0.0:
						duration = minf(duration, state.commute_remaining_min / GAME_MINUTES_PER_SCALED_SEC)
		var rolls_over: bool = duration >= until_midnight
		if duration > 0.0:
			var end_minute: float = start_minute + duration * GAME_MINUTES_PER_SCALED_SEC
			if township != null:
				township.pass_time(MINUTES_PER_DAY if rolls_over else end_minute)
			else:
				valley.advance(duration * GAME_MINUTES_PER_SCALED_SEC, current_weather)
			game_minutes = minf(end_minute, MINUTES_PER_DAY - 0.000000001)
			if world_mode_enabled:
				_sync_town_events()
			_step_residents(duration, start_minute, space_furniture_snapshot, instant_mock_ai)
			var mood_per_minute: float = float(get_weather_spec()["mood_bonus_per_min"]) if world_mode_enabled else 0.0
			for state: Resident in commuters:
				if get_resident(state.agent_id) == state and state.is_commuting:
					if township == null or not _at_valley(state):
						state.step_needs(duration, false, false)
						state.mood += mood_per_minute * duration * GAME_MINUTES_PER_SCALED_SEC
					state.commute_remaining_min = maxf(0.0, state.commute_remaining_min - duration * GAME_MINUTES_PER_SCALED_SEC)
					if state.commute_remaining_min <= 0.000000001:
						state.commute_remaining_min = 0.0
						if not _commute_arrival_holds.has(state.agent_id):
							_finish_resident_commute(state)
			remaining -= duration
		if rolls_over:
			game_minutes = 0.0
			_advance_day()
			for state: Resident in residents.values():
				if state.in_room:
					_expire_negotiation(state)


func jump_to_hour(target_hour: float) -> void:
	if not is_finite(target_hour):
		return
	var target_minute: float = fposmod(target_hour, 24.0) * 60.0
	if township != null and absf(target_minute - roundf(target_minute)) < 0.00000001:
		target_minute = fposmod(roundf(target_minute), MINUTES_PER_DAY)
	if target_minute <= game_minutes:
		if township != null:
			township.pass_time(MINUTES_PER_DAY)
		else:
			valley.advance(MINUTES_PER_DAY - game_minutes, current_weather)
		game_minutes = 0.0
		_advance_day()
	if township != null:
		township.pass_time(target_minute)
	else:
		valley.advance(target_minute - game_minutes, current_weather)
	game_minutes = target_minute
	if world_mode_enabled:
		if daily_town_events.is_empty():
			_plan_town_events()
		_sync_town_events()
	for state: Resident in residents.values():
		_expire_negotiation(state)


func submit_user_message(agent_id: String, user_text: String, instant_mock: bool = false, use_jitter: bool = false) -> Dictionary:
	var state: Resident = get_resident(agent_id)
	if state == null or (world_mode_enabled and state.is_commuting):
		return {}
	_close_negotiation(state, "superseded")
	var affinity: float = rel_graph.get_affinity(PLAYER_ID, agent_id)
	var decision: Dictionary = evaluator.evaluate(user_text, affinity, state, profiles[agent_id], _jitter(use_jitter))
	_apply_decision_delta(agent_id, decision, true)
	state.record_event(_clock_text(), "玩家说「%s」" % user_text.left(80))
	_user_decisions[agent_id] = decision.duplicate(true)
	planner.request_user_response(agent_id, user_text, _make_context(state), decision, instant_mock)
	return decision


func submit_direct_action(agent_id: String, target_id: String, action_name: String, via: String = "furniture_popup",
		use_jitter: bool = false) -> Dictionary:
	var state: Resident = get_resident(agent_id)
	if state == null or (world_mode_enabled and state.is_commuting):
		return {}
	planner.invalidate_user_requests(agent_id)
	_user_decisions.erase(agent_id)
	_close_negotiation(state, "superseded")
	var affinity: float = rel_graph.get_affinity(PLAYER_ID, agent_id)
	var decision: Dictionary = evaluator.evaluate_direct_action(action_name, target_id, affinity, state, profiles[agent_id], _jitter(use_jitter))
	var whitelist: Dictionary = get_space_whitelist(state.current_space_id)
	if not Resident.is_allowed_action(action_name, target_id, whitelist):
		decision["verdict"] = "refuse"
		decision["reason"] = "该家具不支持此动作"
		decision["immediate_affinity_delta"] = 0.0
		_reject_action(state, target_id, action_name, "refuse", "这里做不了这件事。", "normal")
		return decision
	_apply_decision_delta(agent_id, decision, false)
	var verdict: String = decision["verdict"]
	match verdict:
		"accept":
			_replace_queue(state, [Resident.make_task(action_name, target_id, 10.0, "", via)])
		"negotiate":
			if via == "drag_drop":
				_speak(state, "先说好，我只做一小会儿。", "tired", verdict)
				_replace_queue(state, [Resident.make_task(action_name, target_id, 6.5, "", via)])
			else:
				_offer_negotiation(state, decision, "这件事能商量一下吗？", Planner.NEGOTIATION_OPTIONS)
		"refuse", "ignore_cold":
			if via == "drag_drop":
				_change_player_affinity(agent_id, -3.0, "被强行投放到家具")
			var bubble: String = "请放开我，我想一个人待着。" if verdict == "ignore_cold" else "这件事我现在不做。"
			_reject_action(state, target_id, action_name, verdict, bubble, "angry" if via == "drag_drop" else "normal")
	return decision


func resolve_negotiation_choice(agent_id: String, choice_id: String) -> Dictionary:
	var state: Resident = get_resident(agent_id)
	if state == null:
		return {}
	_expire_negotiation(state)
	if state.pending_negotiation.is_empty() or not choice_id in ["accept_rest", "compromise_short", "force_obey"]:
		return {}
	var request: Dictionary = state.pending_negotiation
	state.pending_negotiation = {}
	var action: String = str(request.get("requested_action", ""))
	var target: String = str(request.get("requested_target", ""))
	var old: float = rel_graph.get_affinity(PLAYER_ID, agent_id)
	var updated: float = old
	var verdict: String = "accept"
	var emotion: String = "normal"
	var tasks: Array[Dictionary] = []
	var rest: Dictionary = Resident.make_task("rest", "Sofa_01", 10.0, "", "negotiation")
	if state.energy < 20.0:
		rest = Resident.make_task("sleep", "Bed_01", 12.0, "", "negotiation")
	match choice_id:
		"accept_rest":
			updated = _change_player_affinity(agent_id, 4.5, "体贴地同意先休息")
			tasks.append(rest)
		"compromise_short":
			updated = _change_player_affinity(agent_id, 1.0, "商量后只短做一会儿")
			tasks.assign([Resident.make_task(action, target, 6.5, "", "negotiation"), rest])
		"force_obey":
			updated = _change_player_affinity(agent_id, -5.0, "商量时被强硬要求照做")
			emotion = "angry"
			if updated < 0.0 or state.energy < 12.0:
				verdict = "refuse"
				_reject_action(state, target, action, verdict, "我已经说过我做不了了。", emotion)
			else:
				tasks.append(Resident.make_task(action, target, 10.0, "", "negotiation"))
				_speak(state, "……我会去做，但请记住刚才的话。", emotion, verdict)
	if not tasks.is_empty():
		_replace_queue(state, tasks)
	resident_negotiation_closed.emit(agent_id, choice_id)
	return {"choice_id": choice_id, "verdict": verdict, "affinity_delta": updated - old, "new_affinity": updated, "emotion": emotion}


func notify_player_interaction(agent_id: String, kind: String, intensity: int = 1) -> Dictionary:
	var state: Resident = get_resident(agent_id)
	if state == null:
		return {}
	var profile: Profile = profiles[agent_id]
	var old: float = rel_graph.get_affinity(PLAYER_ID, agent_id)
	var delta: float = 0.0
	var emotion: String = "normal"
	var bubble: String = ""
	var rejected: bool = false
	match kind:
		"headpat":
			if old < -20.0:
				rejected = true
				emotion = "angry"
				bubble = "别碰我，请保持距离。"
				state.stress += 4.0
				if _take_cooldown(agent_id, "headpat_rejected", 4.0):
					delta = -2.5
			else:
				emotion = "happy"
				bubble = _reaction_line(profile.pat_lines, "这样轻轻摸一下还挺舒服。")
				state.mood += 4.0
				state.stress -= 3.0
				state.social += 5.0
				if _take_cooldown(agent_id, "headpat", 20.0):
					delta = 2.5 if old >= 20.0 else 1.0
		"poke":
			rejected = old < -20.0 or state.stress >= 68.0
			if rejected:
				delta = -2.0
				emotion = "panic" if state.stress >= 68.0 else "angry"
				bubble = "请停下，我不想被戳。"
			else:
				state.social += 3.0
				emotion = "surprised"
				bubble = _reaction_line(profile.poke_lines, "咦，怎么突然戳我？")
		"pickup":
			emotion = "panic" if old < -20.0 else "surprised"
			bubble = "先把我放下来。" if old < -20.0 else _reaction_line(profile.pickup_lines, "哇，慢一点！")
		"drop_gentle":
			state.mood += 2.0
			state.stress -= 2.0
			bubble = "终于到地面了。" if old < -20.0 else _reaction_line(profile.drop_lines, "呼，落地了。")
		"drop_rough":
			delta = -4.0
			state.mood -= 6.0
			state.stress += 8.0
			rejected = true
			emotion = "angry"
			bubble = "刚才太重了！下次轻一点。"
		"social_chat":
			state.social += 4.0
			state.mood += 1.0
			bubble = "嗯，我听到了。" if old < 20.0 else "再陪我聊一会儿吧。"
	if not bubble.is_empty():
		state.record_event(_clock_text(), bubble)
		_speak(state, bubble, emotion, "refuse" if rejected else "chat", 1.0 + float(clampi(intensity, 1, 3)))
	var updated: float = _change_player_affinity(agent_id, delta, kind)
	return {"affinity_delta": updated - old, "new_affinity": updated, "tier_id": Relations.get_tier_id(updated),
		"emotion": emotion, "bubble": bubble, "rejected": rejected}


func notify_task_moving(agent_id: String, task: Dictionary) -> void:
	var state: Resident = get_resident(agent_id)
	if state == null or (world_mode_enabled and state.is_commuting):
		return
	if state.active_task.is_empty():
		var whitelist: Dictionary = get_space_whitelist(state.current_space_id)
		if not Resident.is_allowed_action(str(task.get("action", "")), str(task.get("target", "")), whitelist):
			return
		_set_active_task(state, task)
	elif not _matches_task(state.active_task, task):
		return
	state.task_phase = "moving"
	state.task_elapsed = 0.0
	state.sleep_settle_accum = 0.0


func notify_resident_arrived(agent_id: String, target_id: String) -> void:
	var state: Resident = get_resident(agent_id)
	if state != null and state.task_phase == "moving" and state.active_task.get("target") == target_id:
		state.task_phase = "interacting"
		state.task_elapsed = 0.0


func notify_task_completed(agent_id: String, task: Dictionary) -> void:
	var state: Resident = get_resident(agent_id)
	if state == null or state.task_phase != "interacting" or not _matches_task(state.active_task, task):
		return
	var index: int = int(state.active_task.get("plan_index", -1))
	var revision: int = int(state.active_task.get("plan_revision", state.plan_revision))
	if revision == state.plan_revision and index >= 0 and index < state.day_plan.size():
		state.day_plan[index]["done"] = true
	var action: String = str(state.active_task.get("action", ""))
	var actions_cn: Dictionary = {
		"sleep": "睡了一会儿", "study": "完成了一段学习", "work": "完成了一段工作",
		"eat_snack": "吃了点零食", "rest": "坐下休息了一会儿", "play_phone": "玩了一会儿手机",
		"window_gaze": "在窗边看风景", "wander": "在房间里走了走",
		"play_arcade": "打了一局街机游戏", "brew_coffee": "冲泡了一杯香浓咖啡",
		"tea_party": "享用了精致下午茶", "read_book": "在书柜前翻阅了藏书",
	}
	state.record_event(_clock_text(), str(actions_cn.get(action, action)))
	var source: String = str(state.active_task.get("source", ""))
	var next_decision_delay: float = state.idle_decision_timer
	_reset_task(state)
	if source == "autonomous" or source == "plan":
		state.idle_decision_timer = maxf(state.idle_decision_timer, next_decision_delay)
	_dispatch_queued_task(state)


func notify_task_aborted(agent_id: String, reason: String) -> void:
	var state: Resident = get_resident(agent_id)
	if state == null:
		return
	_reset_task(state)
	state.task_queue.clear()
	if not reason.is_empty():
		sim_log_emitted.emit("task_aborted", "%s：%s" % [state.display_name, reason], "#A56A37")


func notify_sleep_entered(agent_id: String) -> void:
	var state: Resident = get_resident(agent_id)
	if state == null:
		return
	if world_mode_enabled and (state.is_commuting or not Resident.is_allowed_action("sleep", "Bed_01", get_space_whitelist(state.current_space_id))):
		return
	if state.active_task.get("action") != "sleep":
		state.task_queue.clear()
		_set_active_task(state, Resident.make_task("sleep", "Bed_01", 16.0, "", "external"))
	elif state.task_phase != "interacting":
		state.task_phase = "interacting"
		state.task_elapsed = 0.0
		state.sleep_settle_accum = 0.0


func set_resident_paused(agent_id: String, paused: bool, reason: String = "") -> void:
	var state: Resident = get_resident(agent_id)
	if state != null:
		state.is_paused = paused
		state.pause_reason = reason if paused else ""


func get_resident_snapshot(agent_id: String) -> Dictionary:
	var state: Resident = get_resident(agent_id)
	if state == null:
		return {}
	var affinity: float = rel_graph.get_affinity(PLAYER_ID, agent_id)
	var snapshot: Dictionary = state.to_dict()
	var latest: Dictionary = {} if state.diary_entries.is_empty() else state.diary_entries.back().duplicate(true)
	snapshot.merge({"affinity": affinity, "tier_id": Relations.get_tier_id(affinity), "tier_cn": Relations.get_tier_cn(affinity),
		"latest_diary": latest, "emotion": state.current_emotion})
	return snapshot


func save_to_file(path: String = "user://life_sim_save.json", snapshot_name := "") -> bool:
	var resident_data: Dictionary = {}
	var profile_data: Dictionary = {}
	for agent_id: String in residents:
		var state: Resident = residents[agent_id]
		resident_data[agent_id] = state.to_dict()
		profile_data[agent_id] = _profile_to_dict(profiles[agent_id])
	var data: Dictionary = {"version": 2, "town_journal": journal.to_dict(), "current_day": current_day, "game_minutes": game_minutes,
		"registered_spaces": registered_spaces, "space_whitelists": space_whitelists.duplicate(true),
		"valley": valley.to_dict(), "residents": resident_data, "profiles": profile_data, "rel_graph": rel_graph.to_dict(),
		"world_mode_enabled": world_mode_enabled, "active_view_space_id": active_view_space_id,
		"space_layouts": space_layouts.duplicate(true), "away_since_total_min": _away_since_total_min,
		"current_weather": current_weather, "daily_town_events": daily_town_events, "active_town_event": active_town_event}
	if township != null:
		data["version"] = 3
		data["seasons"] = township.save()
		if not snapshot_name.strip_edges().is_empty():
			data.seasons.name = snapshot_name.strip_edges().left(12)
		data.saved_msec = int(Time.get_unix_time_from_system() * 1000.0)
	return SaveArchive.write(path, data)


func load_from_file(path: String = "user://life_sim_save.json") -> bool:
	var data: Dictionary = SaveArchive.read(path)
	if data.is_empty():
		return false
	var saved_residents: Dictionary = data.residents
	var saved_profiles: Dictionary = data.profiles
	var saved_spaces: Dictionary = data.registered_spaces
	var saved_relations: Dictionary = data.rel_graph
	var saved_day := int(data.current_day)
	var saved_minute := float(data.game_minutes)
	var restored_residents: Dictionary = {}
	var restored_profiles: Dictionary = {}
	var restored_spaces: Dictionary = saved_spaces.duplicate(true)
	var highest_token: int = _next_task_token
	for id: String in saved_residents:
		if id.is_empty() or id == PLAYER_ID or not saved_residents[id] is Dictionary or not saved_profiles.get(id) is Dictionary:
			return false
		var profile: Profile = _profile_from_dict(saved_profiles[id])
		var state: Resident = Resident.new()
		state.init_from_profile(profile, int(saved_day))
		state.from_dict(saved_residents[id])
		state.agent_id = id
		# Requests belong to the previous runtime. A settled sleeper can request again.
		state.reflection_in_flight_day = 0
		highest_token = maxi(highest_token, int(state.active_task.get("task_token", 0)))
		restored_residents[id] = state
		restored_profiles[id] = profile
	var restored_relations: Relations = Relations.new()
	restored_relations.from_dict(saved_relations)
	var restored_whitelists: Dictionary = {}
	var saved_whitelists: Variant = data.get("space_whitelists", null)
	if saved_whitelists is Dictionary:
		for space_key: Variant in (saved_whitelists as Dictionary):
			var space_name: String = str(space_key).strip_edges()
			var raw_wl: Variant = (saved_whitelists as Dictionary)[space_key]
			if not space_name.is_empty() and raw_wl is Dictionary:
				restored_whitelists[space_name] = _normalize_whitelist(raw_wl as Dictionary)
	if not restored_whitelists.has("room_ako"):
		restored_whitelists["room_ako"] = Resident.DEFAULT_SPACE_WHITELIST.duplicate(true)
	var restored_layouts: Dictionary = {}
	var saved_layouts: Variant = data.get("space_layouts")
	if saved_layouts is Dictionary:
		for space_id: String in saved_layouts:
			if saved_layouts[space_id] is Dictionary:
				restored_layouts[space_id] = saved_layouts[space_id].duplicate(true)
	var saved_world_mode: Variant = data.get("world_mode_enabled", false)
	var saved_view: Variant = data.get("active_view_space_id", "room_ako")

	for id: String in residents:
		planner.invalidate_resident_requests(id, world_mode_enabled)
	_user_decisions.clear()
	current_day = int(saved_day)
	journal.restore(data.get("town_journal"), current_day)
	valley.restore(data.get("valley"))
	game_minutes = float(saved_minute)
	residents = restored_residents
	profiles = restored_profiles
	registered_spaces = restored_spaces
	space_whitelists = restored_whitelists
	world_mode_enabled = saved_world_mode is bool and saved_world_mode
	active_view_space_id = saved_view if saved_view is String else "room_ako"
	space_layouts = restored_layouts
	_world_furniture_slots.clear()
	_away_since_total_min.clear()
	_initial_stagger_ready.clear()
	_commute_arrival_holds.clear()
	active_buddy_groups.clear()
	var saved_weather: String = str(data.get("current_weather", "sunny"))
	current_weather = saved_weather if WorldEvents.is_valid_weather(saved_weather) else "sunny"
	_restore_town_events(data.get("daily_town_events"), data.get("active_town_event"))
	if world_mode_enabled:
		_initialize_world_spaces()
		var saved_away_times: Variant = data.get("away_since_total_min", {})
		for state: Resident in residents.values():
			var profile: Profile = profiles[state.agent_id]
			_initialize_outing_stagger(state, profile.character_id)
			if not state.is_commuting and state.current_space_id != state.home_space_id:
				var now: float = get_total_game_minutes()
				var saved_arrival: Variant = saved_away_times.get(state.agent_id) if saved_away_times is Dictionary else null
				var arrival: float = now
				if (saved_arrival is float or saved_arrival is int) and is_finite(float(saved_arrival)):
					arrival = clampf(float(saved_arrival), 0.0, now)
				_away_since_total_min[state.agent_id] = arrival
	rel_graph = restored_relations
	township = null
	if data.has("seasons"):
		township = FourSeasons.new()
		township.restore(self, data.seasons)
	_next_task_token = highest_token
	return true


func _plan_town_events() -> void:
	daily_town_events = WorldEvents.plan_daily_events(current_day, current_weather)
	for event: Dictionary in daily_town_events:
		event["status"] = "upcoming"


func _event_matches_weather(event: Dictionary) -> bool:
	var filter: PackedStringArray = event["weather_filter"]
	return filter.is_empty() or filter.has(current_weather)


func _refresh_upcoming_town_events() -> void:
	if daily_town_events.is_empty():
		_plan_town_events()
		_sync_town_events()
		return
	for event: Dictionary in daily_town_events.duplicate():
		if event["status"] == "upcoming" and not _event_matches_weather(event):
			daily_town_events.erase(event)
	var candidates: Array[Dictionary] = WorldEvents.plan_daily_events(current_day, current_weather)
	candidates.append_array(WorldEvents.get_all_events())
	for candidate: Dictionary in candidates:
		if daily_town_events.size() >= 2:
			break
		if float(candidate["start_hour"]) * 60.0 < game_minutes or not _event_matches_weather(candidate):
			continue
		var available: bool = true
		for scheduled: Dictionary in daily_town_events:
			if (scheduled["event_id"] == candidate["event_id"]
					or (scheduled["status"] != "ended" and candidate["start_hour"] < scheduled["end_hour"]
						and scheduled["start_hour"] < candidate["end_hour"])):
				available = false
				break
		if available:
			candidate["status"] = "upcoming"
			daily_town_events.append(candidate)
	daily_town_events.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["start_hour"] < b["start_hour"])


func _minutes_until_town_event_boundary() -> float:
	if not active_town_event.is_empty():
		return float(active_town_event["end_hour"]) * 60.0 - game_minutes
	for event: Dictionary in daily_town_events:
		if event["status"] == "upcoming":
			return float(event["start_hour"]) * 60.0 - game_minutes
	return INF


func _sync_town_events() -> void:
	if not active_town_event.is_empty() and game_minutes >= float(active_town_event["end_hour"]) * 60.0:
		_end_town_event()
	for event: Dictionary in daily_town_events:
		if event["status"] != "upcoming":
			continue
		if game_minutes >= float(event["end_hour"]) * 60.0:
			event["status"] = "ended"
		elif active_town_event.is_empty() and game_minutes >= float(event["start_hour"]) * 60.0:
			_start_town_event(event)
			break


func _start_town_event(event: Dictionary) -> void:
	event["status"] = "active"
	active_town_event = event
	var preferred: PackedStringArray = event["preferred_chars"]
	for agent_id: String in get_residents_in_space(event["venue_space_id"]):
		var profile: Profile = profiles[agent_id]
		if preferred.has(profile.character_id):
			_record_town_event_attendance(residents[agent_id])
	town_event_started.emit(get_active_town_event())


func _end_town_event(early: bool = false) -> void:
	if active_town_event.is_empty():
		return
	var ended: Dictionary = active_town_event
	if early:
		ended["end_hour"] = clampf(game_minutes / 60.0, float(ended["start_hour"]), float(ended["end_hour"]))
	ended["status"] = "ended"
	active_town_event = {}
	town_event_ended.emit(ended.duplicate(true))


func _restore_town_events(saved_daily: Variant, saved_active: Variant) -> void:
	daily_town_events.clear()
	active_town_event = {}
	if not saved_daily is Array:
		return
	var active_id: String = str(saved_active.get("event_id", "")) if saved_active is Dictionary else ""
	for raw: Variant in saved_daily:
		if not raw is Dictionary:
			continue
		var event: Dictionary = WorldEvents.get_event(str(raw.get("event_id", "")))
		if event.is_empty():
			continue
		# JSON loses Color and packed-array types. Use the catalog for static fields.
		var status: String = str(raw.get("status", "upcoming"))
		var raw_start: Variant = raw.get("start_hour")
		var raw_end: Variant = raw.get("end_hour")
		if (raw_start is float or raw_start is int) and (raw_end is float or raw_end is int):
			var start_hour: float = float(raw_start)
			var end_hour: float = float(raw_end)
			if start_hour >= 0.0 and end_hour <= 24.0 and (start_hour < end_hour or (status == "ended" and start_hour == end_hour)):
				event["start_hour"] = start_hour
				event["end_hour"] = end_hour
		if status == "active" and event["event_id"] == active_id:
			active_town_event = event
		elif status != "ended":
			status = "upcoming"
		event["status"] = status
		daily_town_events.append(event)


func _record_town_event_attendance(state: Resident) -> void:
	if active_town_event.is_empty() or state.current_space_id != active_town_event["venue_space_id"]:
		return
	var venue: Dictionary = World.get_space(state.current_space_id)
	var note: String = "参加了%s的%s" % [venue["display_name"], active_town_event["title"]]
	for entry: String in state.today_events:
		if entry.ends_with(note):
			return
	state.record_event(_clock_text(), note)


func _initialize_world_spaces() -> void:
	for space_id: String in World.get_all_space_ids():
		var space: Dictionary = World.get_space(space_id)
		if not space_layouts.has(space_id):
			space_layouts[space_id] = space["default_layout"]
		var layout: Dictionary = space_layouts[space_id]
		if not space_whitelists.has(space_id):
			space_whitelists[space_id] = World.build_whitelist_for_layout(layout, str(space["space_kind"]))
		registered_spaces[space_id] = true
		_update_world_furniture_slots(space_id, layout)


func _update_world_furniture_slots(space_id: String, layout: Dictionary) -> void:
	var capacities: Dictionary = {}
	for zone: String in Furniture.get_zone_ids():
		var item: Dictionary = Furniture.get_item_spec(zone, str(layout.get(zone, "none")))
		var furniture_id: String = str(item.get("furniture_id", ""))
		if furniture_id.is_empty() or item["item_id"] == "none":
			continue
		var extra_slots: Array = item["extra_slots"]
		capacities[furniture_id] = 1 + extra_slots.size()
	_world_furniture_slots[space_id] = capacities


func _set_world_home(state: Resident, home: String) -> void:
	var old_home: String = state.home_space_id
	if old_home == home:
		return
	state.home_space_id = home
	for plan: Array[Dictionary] in [state.day_plan, state.pending_tomorrow_plan]:
		for item: Dictionary in plan:
			if str(item.get("space", old_home)) == old_home:
				item["space"] = home


func _initialize_outing_stagger(state: Resident, character_id: String) -> void:
	if _initial_stagger_ready.has(state.agent_id):
		return
	_initial_stagger_ready[state.agent_id] = true
	if state.outing_cooldown_until_min <= 0.0:
		state.outing_cooldown_until_min = get_total_game_minutes() + 15.0 + float(character_id.hash() % 151)


func _finish_resident_commute(state: Resident) -> void:
	var from: String = state.commute_from_space
	var target: String = state.commute_target_space
	var space: Dictionary = World.get_space(target)
	var reason: String = state.commute_reason
	state.current_space_id = target
	state.in_room = true
	state.is_commuting = false
	state.commute_from_space = ""
	state.commute_target_space = ""
	state.commute_remaining_min = 0.0
	state.commute_total_min = 0.0
	state.commute_reason = ""
	_commute_arrival_holds.erase(state.agent_id)
	state.idle_decision_timer = 2.5
	var now: float = get_total_game_minutes()
	if target == state.home_space_id:
		_away_since_total_min.erase(state.agent_id)
		state.outing_cooldown_until_min = now + OUTING_COOLDOWN_MIN
	else:
		_away_since_total_min[state.agent_id] = now
	var arrival: String = "抵达%s" % str(space.get("display_name", target))
	if not reason.is_empty():
		arrival += "（%s）" % reason
	state.record_event(_clock_text(), arrival)
	_record_town_event_attendance(state)
	_prune_buddy_groups()
	resident_space_changed.emit(state.agent_id, from, target)


func _count_space_occupants_and_inbound(space_id: String, exclude_agent_id: String = "") -> int:
	var count: int = 0
	for state: Resident in residents.values():
		var destination: String = state.commute_target_space if state.is_commuting else state.current_space_id
		if state.agent_id != exclude_agent_id and destination == space_id:
			count += 1
	return count


func _count_away_from_home_residents(exclude_agent_id: String = "") -> int:
	var count: int = 0
	for state: Resident in residents.values():
		if state.agent_id == exclude_agent_id:
			continue
		if state.current_space_id != state.home_space_id or (state.is_commuting and state.commute_target_space != state.home_space_id):
			count += 1
	return count


func _space_can_restore(space_id: String, need_index: int) -> bool:
	var whitelist: Dictionary = get_space_whitelist(space_id)
	for actions: Array in whitelist.values():
		for action: String in actions:
			if action != "window_gaze" and Resident.ACTION_RATES.has(action) and float(Resident.ACTION_RATES[action][need_index]) > 0.0:
				return true
	return false


func _try_world_movement(state: Resident) -> bool:
	if _at_valley(state) or state.is_paused or state.task_phase != "idle":
		return false
	var profile: Profile = profiles[state.agent_id]
	var hour: float = game_minutes / 60.0
	var away: bool = state.current_space_id != state.home_space_id
	var curfew: bool = hour >= profile.sleep_hour - 1.0 or hour < profile.wake_hour
	if away and curfew:
		return start_resident_commute(state.agent_id, state.home_space_id, "夜深了，准备回家休息")
	if away and not World.is_space_open(state.current_space_id, hour):
		return start_resident_commute(state.agent_id, state.home_space_id, "这里打烊了，准备回家")
	if curfew or not state.pending_negotiation.is_empty() or not state.task_queue.is_empty():
		return false

	if current_weather == "rainy" and state.current_space_id == "outdoor_park":
		var shelters: Array[String] = []
		for shelter: String in ["shop_angel24", "shop_cafe"]:
			if World.is_space_open(shelter, hour) and _has_outing_capacity(state, shelter):
				shelters.append(shelter)
		if shelters.size() > 1:
			var count_a: int = _count_space_occupants_and_inbound(shelters[0], state.agent_id)
			var count_b: int = _count_space_occupants_and_inbound(shelters[1], state.agent_id)
			if count_b < count_a:
				shelters = [shelters[1], shelters[0]]
		if not shelters.is_empty():
			return start_resident_commute(state.agent_id, shelters[0], "下雨了，进店躲雨")
		return start_resident_commute(state.agent_id, state.home_space_id, "下雨了，准备回家")

	var plan_index: int = _get_due_world_plan_item(state, hour)
	if plan_index >= 0:
		var planned_space: String = str(state.day_plan[plan_index].get("space", state.home_space_id))
		if planned_space == state.current_space_id:
			return false
		if not SPACE_SOFT_CAPS.has(planned_space) or _has_outing_capacity(state, planned_space):
			return start_resident_commute(state.agent_id, planned_space, "按日程前往")
		return false
	var now: float = get_total_game_minutes()
	if away:
		if not _away_since_total_min.has(state.agent_id):
			_away_since_total_min[state.agent_id] = now
		var away_minutes: float = now - float(_away_since_total_min[state.agent_id])
		var needs_home: bool = (
			(state.energy < 42.0 and not _space_can_restore(state.current_space_id, 0))
			or (state.hunger < 30.0 and not _space_can_restore(state.current_space_id, 1))
		)
		if away_minutes >= 110.0 or needs_home:
			return start_resident_commute(state.agent_id, state.home_space_id, "逛得差不多了，准备回家休息")
	if not _can_take_outing(state, profile, hour, now):
		return false
	if _count_away_from_home_residents(state.agent_id) >= MAX_CONCURRENT_OUTSIDE_RESIDENTS:
		if not away:
			state.outing_cooldown_until_min = now + randf_range(25.0, 45.0)
		return false
	if not active_town_event.is_empty():
		var preferred: PackedStringArray = active_town_event["preferred_chars"]
		var venue: String = active_town_event["venue_space_id"]
		var arrival: float = game_minutes + World.get_travel_minutes(state.current_space_id, venue)
		if (preferred.has(profile.character_id) and venue != state.current_space_id
				and not (current_weather == "rainy" and venue == "outdoor_park")
				and arrival < float(active_town_event["end_hour"]) * 60.0
				and World.is_space_open(venue, hour) and _has_outing_capacity(state, venue)):
			return _start_outing(state, venue, "赴约：%s" % active_town_event["title"])
	if away:
		return false
	var preferred_spaces: Array[String] = World.get_preferred_outing_spaces(profile.character_id, hour)
	var eligible_spaces: Array[String] = []
	var checked_preferred_count: int = 0
	var all_preferred_occupied: bool = true
	for target: String in preferred_spaces:
		if target == state.current_space_id or (current_weather == "rainy" and target == "outdoor_park"):
			continue
		checked_preferred_count += 1
		if _count_space_occupants_and_inbound(target, state.agent_id) < 1:
			all_preferred_occupied = false
		if _has_outing_capacity(state, target):
			eligible_spaces.append(target)
	all_preferred_occupied = checked_preferred_count > 0 and all_preferred_occupied

	if residents.size() >= CROWD_DISPERSION_MIN_RESIDENTS:
		var friend_home: String = _pick_friend_home_visit_target(state, hour)
		if not friend_home.is_empty() and _has_outing_capacity(state, friend_home):
			var visit_key: String = "%s|visit|%d|%d" % [state.agent_id, current_day, int(floor(hour * 2.0))]
			var visit_roll: int = posmod(visit_key.hash(), 100)
			var visit_threshold: int = 55 if all_preferred_occupied else 35
			if visit_roll < visit_threshold or eligible_spaces.is_empty():
				var host: Resident = _find_friend_host_in_space(state, friend_home)
				var host_name: String = host.display_name if host != null else str(World.get_space(friend_home).get("display_name", "好友"))
				if start_resident_commute(state.agent_id, friend_home, "去%s家串门" % host_name):
					if host != null:
						var travel_min: float = World.get_travel_minutes(state.current_space_id, friend_home)
						host.outing_cooldown_until_min = maxf(host.outing_cooldown_until_min, now + travel_min + 30.0)
					return true

		var pref_order: Dictionary = {}
		var occ_map: Dictionary = {}
		for idx: int in eligible_spaces.size():
			var space_id: String = eligible_spaces[idx]
			pref_order[space_id] = idx
			occ_map[space_id] = _count_space_occupants_and_inbound(space_id, state.agent_id)
		eligible_spaces.sort_custom(func(a: String, b: String) -> bool:
			var ca: int = int(occ_map[a])
			var cb: int = int(occ_map[b])
			if ca != cb:
				return ca < cb
			return int(pref_order[a]) < int(pref_order[b])
		)

	for target: String in eligible_spaces:
		if _has_outing_capacity(state, target):
			return _start_outing(state, target, "白天外出")
	state.outing_cooldown_until_min = now + 25.0
	return false


func _get_effective_space_cap(space_id: String) -> int:
	if not active_town_event.is_empty() and str(active_town_event.get("venue_space_id", "")) == space_id:
		return int(SPACE_SOFT_CAPS.get(space_id, 3))
	if NORMAL_SPACE_CAPS.has(space_id):
		return int(NORMAL_SPACE_CAPS[space_id])
	return HOME_VISIT_SOFT_CAP


func _pick_friend_home_visit_target(state: Resident, hour: float) -> String:
	var best_space: String = ""
	var best_score: float = -1.0
	var ids: Array = residents.keys()
	ids.sort()
	for other_id_var: Variant in ids:
		var other_id: String = str(other_id_var)
		var friend: Resident = get_resident(other_id)
		if friend == null or friend == state or not friend.in_room or friend.is_commuting or friend.is_paused:
			continue
		if friend.current_space_id != friend.home_space_id or friend.home_space_id == state.home_space_id:
			continue
		if str(friend.active_task.get("action", "")) == "sleep":
			continue
		var friend_profile: Profile = profiles[other_id]
		if hour >= friend_profile.sleep_hour - 1.0 or hour < friend_profile.wake_hour:
			continue
		var affinity: float = rel_graph.get_affinity(state.agent_id, other_id)
		if affinity < FRIEND_VISIT_MIN_AFFINITY:
			continue
		if _count_space_occupants_and_inbound(friend.home_space_id, state.agent_id) >= HOME_VISIT_SOFT_CAP:
			continue
		var rot_key: String = "%s|%s|%d|%d" % [state.agent_id, other_id, current_day, int(floor(hour / 2.0))]
		var score: float = affinity + float(posmod(rot_key.hash(), 17))
		if score > best_score:
			best_score = score
			best_space = friend.home_space_id
	return best_space


func _find_friend_host_in_space(visitor: Resident, space_id: String) -> Resident:
	var best_host: Resident = null
	var best_affinity: float = -1.0
	var ids: Array = residents.keys()
	ids.sort()
	for other_id_var: Variant in ids:
		var other_id: String = str(other_id_var)
		var friend: Resident = get_resident(other_id)
		if friend == null or friend == visitor or not friend.in_room or friend.is_commuting:
			continue
		if friend.current_space_id == space_id and friend.home_space_id == space_id:
			var affinity: float = rel_graph.get_affinity(visitor.agent_id, other_id)
			if affinity > best_affinity:
				best_affinity = affinity
				best_host = friend
	return best_host


func _get_due_world_plan_item(state: Resident, hour: float) -> int:
	var eligible_spaces: Dictionary = {state.current_space_id: true}
	for item: Dictionary in state.day_plan:
		var target: String = str(item.get("space", state.home_space_id))
		if not bool(item.get("done", false)) and World.is_space_open(target, hour):
			eligible_spaces[target] = true
	return state.pick_next_due_plan_item(hour, eligible_spaces)


func _can_take_outing(state: Resident, profile: Profile, hour: float, now: float) -> bool:
	return (hour >= profile.wake_hour + 1.0 and hour < profile.sleep_hour - 2.0
		and state.energy >= 45.0 and state.hunger >= 35.0 and now >= state.outing_cooldown_until_min)


func _has_outing_capacity(state: Resident, target: String, seats: int = 1) -> bool:
	return (_count_space_occupants_and_inbound(target, state.agent_id) + seats <= _get_effective_space_cap(target)
		and _count_away_from_home_residents(state.agent_id) + seats <= MAX_CONCURRENT_OUTSIDE_RESIDENTS)


func _start_outing(leader: Resident, target: String, reason: String) -> bool:
	if _try_pair_buddy_for_outing(leader, target, reason):
		return true
	return start_resident_commute(leader.agent_id, target, reason)


func _try_pair_buddy_for_outing(leader: Resident, target: String, reason: String) -> bool:
	if not _has_outing_capacity(leader, target, 2):
		return false
	var district: String = World.get_district_for_space(leader.current_space_id)
	var building: String = str(World.get_space(leader.current_space_id).get("building_id", ""))
	var partner: Resident
	var best_proximity: int = -1
	var best_affinity: float = 45.0
	var hour: float = game_minutes / 60.0
	var now: float = get_total_game_minutes()
	for candidate: Resident in residents.values():
		if (_at_valley(candidate) or candidate == leader or not candidate.in_room or candidate.is_commuting or candidate.is_paused
				or candidate.task_phase != "idle" or not candidate.pending_negotiation.is_empty()
				or not candidate.task_queue.is_empty() or candidate.current_space_id == target
				or World.get_district_for_space(candidate.current_space_id) != district):
			continue
		var affinity: float = rel_graph.get_affinity(leader.agent_id, candidate.agent_id)
		var profile: Profile = profiles[candidate.agent_id]
		if affinity < 45.0 or not _can_take_outing(candidate, profile, hour, now) or _get_due_world_plan_item(candidate, hour) >= 0:
			continue
		var proximity: int = 0
		if candidate.current_space_id == leader.current_space_id:
			proximity = 2
		elif World.get_space(candidate.current_space_id).get("building_id") == building:
			proximity = 1
		if proximity > best_proximity or (proximity == best_proximity and affinity > best_affinity):
			partner = candidate
			best_proximity = proximity
			best_affinity = affinity
	if partner == null:
		return false

	_next_buddy_group += 1
	var group_id: String = "buddy_d%d_%d" % [current_day, _next_buddy_group]
	var members: Array[String] = [leader.agent_id, partner.agent_id]
	var venue: Dictionary = World.get_space(target)
	active_buddy_groups[group_id] = {"group_id": group_id, "members": members, "target_space": target, "reason": reason}
	# Reserve both destinations before either departure signal can be observed.
	_begin_resident_commute(leader, target, reason)
	_begin_resident_commute(partner, target, reason)
	leader.record_event(_clock_text(), "约了%s一起前往%s" % [partner.display_name, venue["display_name"]])
	partner.record_event(_clock_text(), "约了%s一起前往%s" % [leader.display_name, venue["display_name"]])
	_announce_resident_commute(leader)
	_announce_resident_commute(partner)
	buddy_outing_formed.emit(leader.agent_id, partner.agent_id, target, group_id, reason)
	return true


func _prune_buddy_groups() -> void:
	for group_id: String in active_buddy_groups.keys():
		var group: Dictionary = active_buddy_groups[group_id]
		var travelling: bool = false
		for agent_id: String in group["members"]:
			var state: Resident = get_resident(agent_id)
			if state != null and state.in_room and state.is_commuting and state.commute_target_space == group["target_space"]:
				travelling = true
				break
		if not travelling:
			active_buddy_groups.erase(group_id)


func _record_world_encounters(companions_by_space: Dictionary) -> void:
	var now: float = get_total_game_minutes()
	for space_id: String in companions_by_space:
		var ids: Array = companions_by_space[space_id]
		if ids.size() < 2:
			continue
		var space: Dictionary = World.get_space(space_id)
		if space.is_empty() or space["space_kind"] == "residence":
			continue
		var location: String = space["display_name"]
		for i: int in ids.size():
			var first: Resident = get_resident(ids[i])
			for j: int in range(i + 1, ids.size()):
				var second: Resident = get_resident(ids[j])
				if first == null or second == null or first.is_commuting or second.is_commuting:
					continue
				if not first.in_room or not second.in_room or first.current_space_id != space_id or second.current_space_id != space_id:
					continue
				var id_a: String = first.agent_id
				var id_b: String = second.agent_id
				var key: String = JSON.stringify(["world_encounter", id_a, id_b] if id_a < id_b else ["world_encounter", id_b, id_a])
				if not rel_graph.can_trigger_cooldown(key, ENCOUNTER_COOLDOWN_MIN, now):
					continue
				rel_graph.mark_cooldown(key, now)
				first.record_event(_clock_text(), "在%s偶遇%s" % [location, second.display_name])
				second.record_event(_clock_text(), "在%s偶遇%s" % [location, first.display_name])
				var reason: String = "在%s偶遇" % location
				var change: Dictionary = rel_graph.adjust_affinity(id_a, id_b, 1.0, reason, current_day)
				if float(change["delta"]) > 0.0:
					relationship_changed.emit(id_a, id_b, change["new"], change["new_tier"], reason)


func _advance_day() -> void:
	if world_mode_enabled:
		_end_town_event()
	current_day += 1
	journal.refresh(current_day)
	if township != null:
		township.new_day(current_day)
	else:
		valley.next_day(current_day)
	var changes: Array[Dictionary] = rel_graph.apply_overnight_decay(current_day)
	for state: Resident in residents.values():
		state.on_day_advanced(current_day)
	if world_mode_enabled:
		daily_town_events.clear()
		set_weather(township.street_weather() if township != null else WorldEvents.pick_daily_weather(current_day), "新一天的天气")
		if daily_town_events.is_empty():
			_plan_town_events()
	for change: Dictionary in changes:
		relationship_changed.emit(change["id_a"], change["id_b"], change["new"], change["new_tier"], change["reason"])
	day_changed.emit(current_day)


func _step_residents(duration: float, start_minute: float, snapshot: Dictionary, instant_mock_ai: bool) -> void:
	var companion_ids: Dictionary = _companions_by_space()
	var spaces: Dictionary = _make_space_snapshot(snapshot)
	var ready_to_plan: Array[String] = []
	var sharing: Dictionary = {}
	var mood_bonus: float = float(get_weather_spec()["mood_bonus_per_min"]) * duration * GAME_MINUTES_PER_SCALED_SEC if world_mode_enabled else 0.0
	for state: Resident in residents.values():
		if _at_valley(state) or not state.in_room or (world_mode_enabled and state.is_commuting):
			continue
		sharing[state.agent_id] = _sharing_sofa(state, spaces[state.current_space_id], companion_ids.get(state.current_space_id, []))
	for id: String in residents.keys():
		var state: Resident = get_resident(id)
		if state == null or _at_valley(state) or not state.in_room or (world_mode_enabled and state.is_commuting):
			continue
		if (mood_bonus > 0.0 and state.current_space_id != state.home_space_id
				or mood_bonus < 0.0 and state.current_space_id == "outdoor_park"):
			state.mood += mood_bonus
		_expire_negotiation(state)
		var companions: Array = companion_ids.get(state.current_space_id, [])
		var has_companion: bool = companions.size() > 1
		var friend_at_sofa: bool = sharing.get(id, false)
		if state.is_paused:
			state.step_needs(duration, has_companion, friend_at_sofa)
			continue
		if state.task_phase == "interacting":
			var seconds_left: float = float(state.active_task.get("duration", 10.0)) - state.task_elapsed
			var active_seconds: float = clampf(seconds_left, 0.0, duration)
			state.step_needs(active_seconds, has_companion, friend_at_sofa)
			_step_active_task(state, active_seconds, start_minute, instant_mock_ai)
			if state.task_phase == "idle":
				state.step_needs(duration - active_seconds, has_companion, false)
			continue
		state.step_needs(duration, has_companion, friend_at_sofa)
		if state.task_phase == "idle" and state.pending_negotiation.is_empty():
			if not state.task_queue.is_empty():
				ready_to_plan.append(id)
			else:
				state.idle_decision_timer -= duration
				var due_here: bool = world_mode_enabled and state.pick_next_due_plan_item(
					game_minutes / 60.0, {state.current_space_id: true}) >= 0
				if state.idle_decision_timer <= 0.0 or due_here:
					ready_to_plan.append(id)

	if ready_to_plan.is_empty():
		return
	spaces = _make_space_snapshot(snapshot)
	for id: String in ready_to_plan:
		var state: Resident = get_resident(id)
		if state == null or not state.in_room or state.is_paused or state.task_phase != "idle" or not state.pending_negotiation.is_empty():
			continue
		if world_mode_enabled and (state.is_commuting or _try_world_movement(state)):
			continue
		var available: Dictionary = spaces[state.current_space_id]
		if not _dispatch_queued_task(state):
			var other_ids: Array[String] = []
			other_ids.assign(companion_ids.get(state.current_space_id, []))
			other_ids.erase(id)
			var profile: Profile = profiles[id]
			var whitelist: Dictionary = get_space_whitelist(state.current_space_id)
			var task: Dictionary = state.pick_autonomous_task(game_minutes / 60.0, profile, available, other_ids, rel_graph, whitelist, world_mode_enabled)
			state.idle_decision_timer = randf_range(4.2, 6.8)
			if not task.is_empty():
				_assign_task(state, task)
		_reserve_target(available, state)


func _step_active_task(state: Resident, active_seconds: float, start_minute: float, instant_mock_ai: bool) -> void:
	var task: Dictionary = state.active_task
	var task_duration: float = float(task.get("duration", 10.0))
	state.task_elapsed += active_seconds
	if task.get("action") == "sleep":
		var active_end: float = start_minute + active_seconds * GAME_MINUTES_PER_SCALED_SEC
		var morning_minutes: float = maxf(0.0, minf(active_end, REFLECTION_MORNING_MIN) - start_minute)
		var evening_minutes: float = maxf(0.0, active_end - maxf(start_minute, REFLECTION_EVENING_MIN))
		if morning_minutes > 0.0 or evening_minutes > 0.0:
			state.sleep_settle_accum += (morning_minutes + evening_minutes) / GAME_MINUTES_PER_SCALED_SEC
			var target_day: int = current_day if evening_minutes > 0.0 else maxi(1, current_day - 1)
			_try_reflect(state, target_day, instant_mock_ai)
	if state.task_elapsed >= task_duration:
		notify_task_completed(state.agent_id, task)


func _try_reflect(state: Resident, reflected_day: int, instant_mock_ai: bool) -> void:
	if state.sleep_settle_accum < 4.0 or state.last_reflected_day >= reflected_day or state.reflection_in_flight_day > 0:
		return
	var context: Dictionary = _make_context(state)
	if reflected_day < current_day:
		context["today_events"] = state.last_day_events_backup.duplicate()
	context["reflected_day"] = reflected_day
	state.reflection_in_flight_day = reflected_day
	var use_instant_mock: bool = instant_mock_ai
	if world_mode_enabled:
		context["space_whitelists"] = space_whitelists
		use_instant_mock = use_instant_mock or state.current_space_id != active_view_space_id
	planner.request_sleep_reflection(state.agent_id, reflected_day, context, use_instant_mock)


func _on_sleep_reflection(_request_id: int, agent_id: String, reflected_day: int, reflection: Dictionary, _used_online: bool, note: String) -> void:
	var state: Resident = get_resident(agent_id)
	if state == null or state.reflection_in_flight_day != reflected_day or state.last_reflected_day >= reflected_day:
		return
	state.reflection_in_flight_day = 0
	state.last_reflected_day = reflected_day
	state.add_diary_entry(reflected_day, reflection["day_summary"], reflection["tomorrow_mood_note"])
	state.add_long_term_memory(reflection["key_memory"])
	if current_day <= reflected_day + 1:
		var before_midnight: bool = current_day == reflected_day and game_minutes >= REFLECTION_EVENING_MIN
		state.apply_reflected_plan(reflection["next_day_plan"], before_midnight)
	resident_reflection_ready.emit(agent_id, reflected_day, reflection)
	sim_log_emitted.emit("sleep_reflection", "%s · %s" % [state.display_name, note], "#63729A")


func _on_user_response(request_id: int, agent_id: String, result: Dictionary, _used_online: bool, _note: String) -> void:
	var state: Resident = get_resident(agent_id)
	if state == null or not _user_decisions.has(agent_id):
		return
	var decision: Dictionary = _user_decisions[agent_id]
	_user_decisions.erase(agent_id)
	var verdict: String = result["verdict"]
	var reply: String = result["reply"]
	_speak(state, reply, result["emotion"], verdict)
	if not planner.is_latest_user_request(agent_id, request_id):
		return
	match verdict:
		"negotiate":
			_offer_negotiation(state, decision, reply, result["negotiate_options"])
		"accept":
			var schedule: Array[Dictionary] = result["schedule"]
			if not schedule.is_empty():
				_replace_queue(state, schedule)
		"ignore_cold":
			var schedule: Array[Dictionary] = result["schedule"]
			if state.task_phase == "idle" and not schedule.is_empty() and not state.is_paused:
				_assign_task(state, schedule[0])


func _make_context(state: Resident) -> Dictionary:
	var affinity: float = rel_graph.get_affinity(PLAYER_ID, state.agent_id)
	var profile: Profile = profiles[state.agent_id]
	var weather: Dictionary = get_weather_spec()
	var event_space: String = str(active_town_event.get("venue_space_id", ""))
	var venue: Dictionary = World.get_space(event_space) if not event_space.is_empty() else {}
	return {"profile": profile, "display_name": state.display_name, "character_id": profile.character_id,
		"core_persona_trait": profile.core_persona_trait, "affinity": affinity, "tier_id": Relations.get_tier_id(affinity),
		"home_space_id": state.home_space_id, "current_space_id": state.current_space_id, "clock": _clock_text(),
		"whitelist": get_space_whitelist(state.current_space_id),
		"energy": state.energy, "hunger": state.hunger, "mood": state.mood, "stress": state.stress, "social": state.social,
		"today_events": state.today_events.duplicate(), "long_term_memories": state.long_term_memories.duplicate(),
		"weather_id": current_weather, "weather_name": weather["display_name"], "weather_hint": weather["summary_hint"],
		"active_event_title": str(active_town_event.get("title", "")), "active_event_venue": str(venue.get("display_name", ""))}


func _offer_negotiation(state: Resident, decision: Dictionary, prompt: String, options: Array[Dictionary]) -> void:
	state.pending_negotiation = {"created_total_min": get_total_game_minutes(), "prompt_text": prompt,
		"requested_action": decision["suggested_action"], "requested_target": decision["suggested_target"],
		"options": options.duplicate(true)}
	resident_negotiation_offered.emit(state.agent_id, prompt, options.duplicate(true))


func _close_negotiation(state: Resident, resolution: String) -> void:
	if not state.pending_negotiation.is_empty():
		state.pending_negotiation.clear()
		resident_negotiation_closed.emit(state.agent_id, resolution)


func _expire_negotiation(state: Resident) -> void:
	if not state.pending_negotiation.is_empty() and get_total_game_minutes() - float(state.pending_negotiation["created_total_min"]) > 60.0:
		_close_negotiation(state, "expired")


func _apply_decision_delta(agent_id: String, decision: Dictionary, verbal: bool) -> void:
	var delta: float = float(decision["immediate_affinity_delta"])
	if delta > 0.0 and verbal:
		var cooldown_key: String = JSON.stringify([agent_id, "verbal_kind"])
		var now: float = get_total_game_minutes()
		if not rel_graph.can_trigger_cooldown(cooldown_key, 45.0, now):
			return
		var room: float = 100.0 - rel_graph.get_affinity(PLAYER_ID, agent_id)
		delta = rel_graph.consume_daily_positive_quota(PLAYER_ID, agent_id, "verbal_kind", minf(delta, room), 10.0, current_day)
		if delta > 0.0:
			rel_graph.mark_cooldown(cooldown_key, now)
	_change_player_affinity(agent_id, delta, decision["reason"])


func _take_cooldown(agent_id: String, kind: String, minutes: float) -> bool:
	var key: String = JSON.stringify([agent_id, kind])
	var now: float = get_total_game_minutes()
	if not rel_graph.can_trigger_cooldown(key, minutes, now):
		return false
	rel_graph.mark_cooldown(key, now)
	return true


func _change_player_affinity(agent_id: String, delta: float, reason: String) -> float:
	if delta == 0.0:
		return rel_graph.get_affinity(PLAYER_ID, agent_id)
	var changed: Dictionary = rel_graph.adjust_affinity(PLAYER_ID, agent_id, delta, reason, current_day)
	if float(changed["delta"]) != 0.0:
		relationship_changed.emit(PLAYER_ID, agent_id, changed["new"], changed["new_tier"], reason)
	return changed["new"]


func _speak(state: Resident, bubble: String, emotion: String, verdict: String, seconds: float = 2.0) -> void:
	state.current_emotion = emotion
	state.special_emotion_timer = seconds
	resident_spoke.emit(state.agent_id, bubble, emotion, verdict)


func _reject_action(state: Resident, target: String, action: String, verdict: String, bubble: String, emotion: String) -> void:
	state.record_event(_clock_text(), bubble)
	_speak(state, bubble, emotion, verdict)
	resident_action_rejected.emit(state.agent_id, target, action, verdict, bubble)


func _replace_queue(state: Resident, tasks: Array[Dictionary]) -> void:
	_reset_task(state)
	state.task_queue = tasks.duplicate(true)
	_dispatch_queued_task(state)


func _dispatch_queued_task(state: Resident) -> bool:
	if state.is_paused or not state.pending_negotiation.is_empty() or state.task_queue.is_empty():
		return false
	if world_mode_enabled and state.is_commuting:
		return false
	var whitelist: Dictionary = get_space_whitelist(state.current_space_id) if world_mode_enabled else {}
	while not state.task_queue.is_empty():
		var task: Dictionary = state.task_queue.pop_front()
		if not world_mode_enabled or Resident.is_allowed_action(str(task.get("action", "")), str(task.get("target", "")), whitelist):
			_assign_task(state, task)
			return true
	return false


func _assign_task(state: Resident, task: Dictionary) -> void:
	_set_active_task(state, task)
	resident_task_assigned.emit(state.agent_id, state.active_task.duplicate(true), str(state.active_task.get("source", "autonomous")))


func _set_active_task(state: Resident, task: Dictionary) -> void:
	_next_task_token += 1
	state.active_task = task.duplicate(true)
	state.active_task["task_token"] = _next_task_token
	state.active_task["plan_revision"] = state.plan_revision
	# Headless tasks start in place. A movement handler may move them into transit.
	state.task_phase = "interacting"
	state.task_elapsed = 0.0
	state.sleep_settle_accum = 0.0


func _reset_task(state: Resident) -> void:
	state.active_task = {}
	state.task_phase = "idle"
	state.task_elapsed = 0.0
	state.sleep_settle_accum = 0.0
	state.idle_decision_timer = 3.0


func _companions_by_space() -> Dictionary:
	var companions: Dictionary = {}
	for state: Resident in residents.values():
		if _at_valley(state) or not state.in_room or (world_mode_enabled and state.is_commuting):
			continue
		var ids: Array = companions.get(state.current_space_id, [])
		ids.append(state.agent_id)
		companions[state.current_space_id] = ids
	return companions


func _make_space_snapshot(supplied: Dictionary) -> Dictionary:
	var spaces: Dictionary = {}
	var has_flat_targets: bool = false
	for target: String in Resident.DEFAULT_SPACE_WHITELIST:
		if supplied.has(target):
			has_flat_targets = true
			break
	if not has_flat_targets:
		for wl_variant: Variant in space_whitelists.values():
			if wl_variant is Dictionary:
				for target: String in (wl_variant as Dictionary):
					if supplied.has(target):
						has_flat_targets = true
						break
			if has_flat_targets:
				break
	for state: Resident in residents.values():
		if not state.in_room or (world_mode_enabled and state.is_commuting):
			continue
		var space: String = state.current_space_id
		if not spaces.has(space):
			var raw: Variant = supplied.get(space, supplied if has_flat_targets and space == "room_ako" else {})
			var targets: Dictionary = {"Room": {"free_slots": 1000000, "occupants": []}}
			if raw is Dictionary and not raw.is_empty():
				for target: String in raw:
					var record: Variant = raw[target]
					if not record is Dictionary:
						continue
					var occupants: Variant = record.get("occupants", [])
					targets[target] = {
						"free_slots": maxi(0, int(record.get("free_slots", 0))),
						"occupants": Array(occupants).duplicate() if occupants is Array or occupants is PackedStringArray else [],
					}
			else:
				var wl: Dictionary = get_space_whitelist(space)
				var capacities: Dictionary = _world_furniture_slots.get(space, {}) if world_mode_enabled else {}
				for target: String in wl:
					if target != "Room":
						targets[target] = {"free_slots": int(capacities.get(target, 2 if target == "Sofa_01" else 1)), "occupants": []}
			spaces[space] = targets
		_reserve_target(spaces[space], state)
	return spaces


static func _normalize_whitelist(whitelist: Dictionary) -> Dictionary:
	var normalized: Dictionary = {}
	for raw_target: Variant in whitelist:
		var target_name: String = str(raw_target).strip_edges()
		if target_name.is_empty():
			continue
		var raw_actions: Variant = whitelist[raw_target]
		var actions: Array = []
		if raw_actions is Array or raw_actions is PackedStringArray:
			for raw_action: Variant in raw_actions:
				var act_name: String = str(raw_action).strip_edges()
				if not act_name.is_empty() and not actions.has(act_name):
					actions.append(act_name)
		if not actions.is_empty():
			normalized[target_name] = actions
	return normalized


func _reserve_target(available: Dictionary, state: Resident) -> void:
	var target: String = str(state.active_task.get("target", ""))
	if state.is_paused or state.task_phase == "idle" or not available.has(target):
		return
	var slots: Dictionary = available[target]
	var occupants: Array = slots["occupants"]
	if not occupants.has(state.agent_id):
		occupants.append(state.agent_id)
		slots["free_slots"] = maxi(0, int(slots["free_slots"]) - 1)


func _sharing_sofa(state: Resident, available: Dictionary, companions: Array) -> bool:
	var sofa: Dictionary = available.get("Sofa_01", {})
	var occupants: Array = sofa.get("occupants", [])
	if not occupants.has(state.agent_id) or state.is_paused or state.task_phase == "moving":
		return false
	for agent_id: String in occupants:
		if agent_id != state.agent_id and companions.has(agent_id):
			var companion: Resident = get_resident(agent_id)
			if companion != null and not companion.is_paused and companion.task_phase != "moving":
				return true
	return false


func _clock_text() -> String:
	var minute: int = clampi(floori(game_minutes), 0, 1439)
	return "%02d:%02d" % [floori(float(minute) / 60.0), minute % 60]


static func _matches_task(active: Dictionary, task: Dictionary) -> bool:
	if active.is_empty() or task.is_empty():
		return false
	if task.has("task_token"):
		return int(active.get("task_token", -1)) == int(task["task_token"])
	return active.get("action") == task.get("action") and active.get("target") == task.get("target")


static func _jitter(enabled: bool) -> float:
	return randf_range(-0.03, 0.03) if enabled else 0.0


static func _reaction_line(lines: PackedStringArray, fallback: String) -> String:
	return fallback if lines.is_empty() else lines[0]


static func _profile_to_dict(profile: Profile) -> Dictionary:
	var data: Dictionary = {}
	for property: Dictionary in profile.get_property_list():
		if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var key: String = property["name"]
			var value: Variant = profile.get(key)
			if value is Color:
				value = [value.r, value.g, value.b, value.a]
			elif value is PackedStringArray:
				value = Array(value)
			data[key] = value
	return data


static func _profile_from_dict(data: Dictionary) -> Profile:
	var profile: Profile = Profile.new()
	for property: Dictionary in profile.get_property_list():
		var key: String = property["name"]
		if not int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE or not data.has(key):
			continue
		var value: Variant = data[key]
		var current: Variant = profile.get(key)
		if current is Color and value is Array and value.size() == 4:
			profile.set(key, Color(float(value[0]), float(value[1]), float(value[2]), float(value[3])))
		elif current is PackedStringArray and value is Array:
			var strings: PackedStringArray = []
			for item: Variant in value:
				if item is String:
					strings.append(item)
			profile.set(key, strings)
		elif typeof(current) == typeof(value):
			profile.set(key, value)
	return profile
