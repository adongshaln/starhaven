class_name ResidentLifeState
extends RefCounted

const Profile = preload("res://scripts/ChibiProfile.gd")
const Relations = preload("res://scripts/sim/RelationshipGraph.gd")

const DEFAULT_SPACE_WHITELIST: Dictionary = {
	"Bed_01": ["sleep"],
	"Desk_01": ["study", "work"],
	"Fridge_01": ["eat_snack"],
	"Sofa_01": ["rest", "play_phone"],
	"Window_01": ["window_gaze"],
	"Room": ["wander"],
}
const ACTION_TARGETS: Dictionary = {
	"sleep": "Bed_01", "study": "Desk_01", "work": "Desk_01", "eat_snack": "Fridge_01",
	"rest": "Sofa_01", "play_phone": "Sofa_01", "window_gaze": "Window_01", "wander": "Room",
}
const EXTENDED_ACTION_TARGETS: Dictionary = {
	"sleep": "Bed_01", "study": "Desk_01", "work": "Desk_01", "eat_snack": "Fridge_01",
	"rest": "Sofa_01", "play_phone": "Sofa_01", "window_gaze": "Window_01", "wander": "Room",
	"play_arcade": "Arcade_01", "brew_coffee": "CoffeeBar_01", "tea_party": "TeaSet_01", "read_book": "Bookcase_01",
	"play_piano": "Piano_01", "play_guitar": "Guitar_01", "paint_art": "Easel_01", "tune_bike": "BikeRack_01",
	"groom_vanity": "Vanity_01", "browse_shelf": "Shelf_01", "shop_checkout": "Checkout_01", "stretch_exercise": "Fitness_01",
}
const FALLBACK_ACTION_MAP: Dictionary = {
	"play_arcade": {"action": "play_phone", "target": "Sofa_01"},
	"brew_coffee": {"action": "eat_snack", "target": "Fridge_01"},
	"tea_party": {"action": "eat_snack", "target": "Fridge_01"},
	"read_book": {"action": "study", "target": "Desk_01"},
	"play_piano": {"action": "rest", "target": "Sofa_01"},
	"play_guitar": {"action": "play_phone", "target": "Sofa_01"},
	"paint_art": {"action": "study", "target": "Desk_01"},
	"tune_bike": {"action": "wander", "target": "Room"},
	"groom_vanity": {"action": "rest", "target": "Sofa_01"},
	"browse_shelf": {"action": "wander", "target": "Room"},
	"shop_checkout": {"action": "wander", "target": "Room"},
	"stretch_exercise": {"action": "rest", "target": "Sofa_01"},
}
const IDLE_RATES: Array[float] = [-0.22, -0.58, 0.0, -0.10]
const MOVING_RATES: Array[float] = [-0.45, -0.65, 0.0, -0.10]
const ACTION_RATES: Dictionary = {
	"sleep": [6.2, -0.35, 1.4, -4.2],
	"study": [-2.3, -0.95, -1.7, 2.6],
	"work": [-2.6, -1.05, -1.5, 2.9],
	"eat_snack": [0.9, 7.8, 3.2, -2.2],
	"rest": [2.2, -0.45, 2.4, -3.4],
	"play_phone": [0.8, -0.55, 3.4, -2.9],
	"window_gaze": [1.4, -0.38, 2.8, -3.6],
	"wander": MOVING_RATES,
	"play_arcade": [-1.1, -0.65, 4.6, -4.2],
	"brew_coffee": [3.4, 1.5, 2.8, -3.2],
	"tea_party": [1.6, 4.8, 4.0, -3.8],
	"read_book": [-0.8, -0.45, 2.6, -2.8],
	"play_piano": [-0.25, -0.15, 1.75, -1.95],
	"play_guitar": [-0.35, -0.18, 1.85, -1.55],
	"paint_art": [-0.22, -0.14, 1.45, -1.15],
	"tune_bike": [-0.32, -0.20, 1.35, -1.05],
	"groom_vanity": [-0.10, -0.08, 1.65, -0.95],
	"browse_shelf": [-0.14, -0.08, 1.05, -0.55],
	"shop_checkout": [-0.12, -0.06, 0.90, -0.40],
	"stretch_exercise": [-0.42, -0.25, 1.25, -1.45],
}

var agent_id: String = ""
var display_name: String = ""
var current_space_id: String = "room_ako"
var home_space_id: String = "room_ako"
var energy: float = 78.0:
	set(value): energy = clampf(value, 0.0, 100.0)
var hunger: float = 72.0:
	set(value): hunger = clampf(value, 0.0, 100.0)
var mood: float = 76.0:
	set(value): mood = clampf(value, 0.0, 100.0)
var stress: float = 24.0:
	set(value): stress = clampf(value, 0.0, 100.0)
var social: float = 70.0:
	set(value): social = clampf(value, 0.0, 100.0)
var current_emotion: String = "normal"
var special_emotion_timer: float = 0.0
var is_paused: bool = false
var pause_reason: String = ""
var in_room: bool = true

var is_commuting: bool = false
var commute_from_space: String = ""
var commute_target_space: String = ""
var commute_remaining_min: float = 0.0
var commute_total_min: float = 0.0
var commute_reason: String = ""
var outing_cooldown_until_min: float = 0.0

var task_queue: Array[Dictionary] = []
var active_task: Dictionary = {}
var task_phase: String = "idle"
var task_elapsed: float = 0.0
var idle_decision_timer: float = 3.0

# A task may finish after its plan was rolled over or replaced by a reflection.
var plan_revision: int = 0
var day_plan: Array[Dictionary] = []:
	set(value):
		day_plan = value
		plan_revision += 1
var pending_tomorrow_plan: Array[Dictionary] = []
var today_events: Array[String] = []
var last_day_events_backup: Array[String] = []
var long_term_memories: Array[String] = []
var diary_entries: Array[Dictionary] = []
var last_reflected_day: int = 0
var reflection_in_flight_day: int = 0
var sleep_settle_accum: float = 0.0
var pending_negotiation: Dictionary = {}

const SCALAR_FIELDS: Array[String] = [
	"agent_id", "display_name", "current_space_id", "home_space_id", "energy", "hunger",
	"mood", "stress", "social", "current_emotion", "special_emotion_timer", "is_paused",
	"pause_reason", "in_room", "task_phase", "task_elapsed", "idle_decision_timer", "plan_revision",
	"last_reflected_day", "reflection_in_flight_day", "sleep_settle_accum",
	"is_commuting", "commute_from_space", "commute_target_space", "commute_remaining_min",
	"commute_total_min", "commute_reason", "outing_cooldown_until_min",
]


func init_from_profile(profile: Profile, day_number: int, space_id: String = "room_ako") -> void:
	agent_id = profile.character_id
	display_name = profile.display_name
	home_space_id = profile.home_space_id
	current_space_id = space_id
	day_plan = make_daily_plan(home_space_id, profile.wake_hour, profile.sleep_hour,
		profile.study_affinity, profile.nap_affinity, profile.snack_affinity, profile.daily_intention_pool, day_number)


static func make_daily_plan(space: String, wake: float, bedtime: float, study: float, nap: float, snack: float,
		intentions: PackedStringArray, day_number: int) -> Array[Dictionary]:
	var morning: float = clampf(wake + 0.8, 0.0, 22.9)
	var night: float = clampf(bedtime, morning + 0.6, 23.8)
	var afternoon: float = clampf(13.5, morning + 0.2, night - 0.4)
	var evening: float = clampf(18.0, afternoon + 0.2, night - 0.2)
	var morning_action: String = "study" if study >= 0.85 else "window_gaze"
	var afternoon_action: String = "sleep" if nap >= 1.2 else "rest"
	var evening_action: String = "eat_snack" if snack >= 1.0 else "window_gaze"
	var notes: PackedStringArray = ["留一段专注时间", "午后喘口气", "傍晚照顾一下自己", "到点歇息"]
	if not intentions.is_empty():
		notes[1] = intentions[posmod(day_number - 1, intentions.size())]
	return [
		make_plan_item(morning, space, morning_action, String(ACTION_TARGETS[morning_action]), 10.0, notes[0]),
		make_plan_item(afternoon, space, afternoon_action, String(ACTION_TARGETS[afternoon_action]), 10.0, notes[1]),
		make_plan_item(evening, space, evening_action, String(ACTION_TARGETS[evening_action]), 8.0, notes[2]),
		make_plan_item(night, space, "sleep", "Bed_01", 16.0, notes[3]),
	]


static func make_plan_item(hour: float, space: String, action: String, target: String, duration: float, note: String) -> Dictionary:
	return {"hour": hour, "space": space, "action": action, "target": target, "duration": duration, "note": note, "done": false}


static func make_task(action: String, target: String, duration: float, bubble: String, source: String, plan_index: int = -1) -> Dictionary:
	return {"action": action, "target": target, "duration": duration, "bubble": bubble, "source": source, "plan_index": plan_index}


static func is_allowed_action(action: String, target: String, whitelist: Dictionary = DEFAULT_SPACE_WHITELIST) -> bool:
	var actions: Variant = whitelist.get(target)
	return (actions is Array or actions is PackedStringArray) and actions.has(action)


static func resolve_action_or_fallback(action: String, target: String, whitelist: Dictionary = DEFAULT_SPACE_WHITELIST) -> Dictionary:
	if action.is_empty():
		return {}
	if not target.is_empty() and is_allowed_action(action, target, whitelist):
		return {"action": action, "target": target}
	for candidate: String in whitelist:
		if is_allowed_action(action, candidate, whitelist):
			return {"action": action, "target": candidate}
	if FALLBACK_ACTION_MAP.has(action):
		var fb: Dictionary = FALLBACK_ACTION_MAP[action]
		var fb_action: String = str(fb.get("action", ""))
		var fb_target: String = str(fb.get("target", ""))
		if not fb_target.is_empty() and is_allowed_action(fb_action, fb_target, whitelist):
			return {"action": fb_action, "target": fb_target}
		for candidate: String in whitelist:
			if is_allowed_action(fb_action, candidate, whitelist):
				return {"action": fb_action, "target": candidate}
	return {}


func step_needs(scaled_dt: float, has_companion_in_space: bool, sharing_furniture: bool) -> void:
	if scaled_dt <= 0.0 or not is_finite(scaled_dt):
		return
	var rates: Array = IDLE_RATES
	var active_action: String = ""
	if is_commuting:
		rates = MOVING_RATES
	elif not is_paused:
		match task_phase:
			"moving": rates = MOVING_RATES
			"interacting":
				active_action = str(active_task.get("action", ""))
				rates = ACTION_RATES.get(active_action, IDLE_RATES)
	energy += float(rates[0]) * scaled_dt
	hunger += float(rates[1]) * scaled_dt
	var social_rate: float = 1.8 if sharing_furniture else (0.35 if has_companion_in_space else -0.28)
	if active_action == "tea_party":
		social_rate += 1.2
	social += social_rate * scaled_dt
	var mood_rate: float = float(rates[2])
	var stress_rate: float = float(rates[3])
	if social < 25.0:
		mood_rate -= 0.4
	if hunger < 20.0 or energy < 15.0:
		mood_rate -= 1.2
		stress_rate += 0.8
	mood += mood_rate * scaled_dt
	stress += stress_rate * scaled_dt
	if task_phase == "idle" and special_emotion_timer <= 0.0:
		if energy < 25.0:
			current_emotion = "tired"
		elif stress > 72.0:
			current_emotion = "angry"
		elif mood < 40.0:
			current_emotion = "lazy"
		elif mood >= 75.0 and stress < 45.0:
			current_emotion = "happy"
		else:
			current_emotion = "normal"


func on_day_advanced(_new_day: int) -> void:
	last_day_events_backup = today_events.duplicate()
	today_events.clear()
	if not pending_tomorrow_plan.is_empty():
		day_plan = pending_tomorrow_plan.duplicate(true)
		pending_tomorrow_plan.clear()
	else:
		plan_revision += 1
	for item: Dictionary in day_plan:
		item["done"] = false


func pick_next_due_plan_item(hour_float: float, eligible_spaces: Dictionary = {}) -> int:
	var best_index: int = -1
	var best_hour: float = INF
	for index: int in day_plan.size():
		var item: Dictionary = day_plan[index]
		if not eligible_spaces.is_empty() and not eligible_spaces.has(str(item.get("space", home_space_id))):
			continue
		var hour: float = float(item.get("hour", -10.0))
		if not bool(item.get("done", false)) and hour_float >= hour - 0.10 and hour_float <= hour + 2.0 and hour < best_hour:
			best_index = index
			best_hour = hour
	return best_index


func apply_reflected_plan(plan_items: Array[Dictionary], is_before_midnight: bool) -> void:
	var copied: Array[Dictionary] = plan_items.duplicate(true)
	for item: Dictionary in copied:
		item["done"] = false
	if is_before_midnight:
		pending_tomorrow_plan = copied
	else:
		day_plan = copied
		pending_tomorrow_plan.clear()


func pick_autonomous_task(hour_float: float, profile: Profile, available_targets: Dictionary,
		companion_ids: Array[String], rel_graph: Relations,
		whitelist: Dictionary = DEFAULT_SPACE_WHITELIST, respect_plan_space: bool = false) -> Dictionary:
	if hunger < 22.0:
		var snack_target: String = _find_free_target_for_action("eat_snack", available_targets, whitelist)
		if not snack_target.is_empty():
			return make_task("eat_snack", snack_target, 10.0, "先找点东西垫垫肚子。", "autonomous")
	if energy < 16.0:
		var bed_target: String = _find_free_target_for_action("sleep", available_targets, whitelist)
		if not bed_target.is_empty():
			return make_task("sleep", bed_target, 16.0, "眼睛快睁不开了。", "autonomous")
		var rest_target: String = _find_free_target_for_action("rest", available_targets, whitelist)
		if not rest_target.is_empty():
			return make_task("rest", rest_target, 10.0, "先坐一会儿缓缓。", "autonomous")

	var night: bool = hour_float >= profile.sleep_hour or hour_float < profile.wake_hour
	if night and energy < 95.0:
		for action: String in ["sleep", "rest", "window_gaze"]:
			var target: String = _find_free_target_for_action(action, available_targets, whitelist)
			if not target.is_empty():
				return make_task(action, target, 16.0 if action == "sleep" else 10.0, "夜深了，安静一会儿。", "autonomous")

	var plan_index: int = pick_next_due_plan_item(hour_float, {current_space_id: true} if respect_plan_space else {})
	if plan_index >= 0:
		var item: Dictionary = day_plan[plan_index]
		var action: String = item["action"]
		var target: String = item["target"]
		if respect_plan_space:
			var resolved: Dictionary = resolve_action_or_fallback(action, target, whitelist)
			action = str(resolved.get("action", ""))
			target = str(resolved.get("target", ""))
		if (not night or (action != "study" and action != "work" and action != "play_arcade" and action != "play_guitar" and action != "tune_bike" and action != "stretch_exercise")) and is_allowed_action(action, target, whitelist) and _is_free(available_targets, target, whitelist):
			return make_task(action, target, float(item["duration"]), String(item["note"]), "plan", plan_index)

	var sofa: Dictionary = available_targets.get("Sofa_01", {})
	var occupants: Variant = sofa.get("occupants", [])
	if is_allowed_action("rest", "Sofa_01", whitelist) and _is_free(available_targets, "Sofa_01", whitelist) and (occupants is Array or occupants is PackedStringArray):
		for companion_id: String in companion_ids:
			if occupants.has(companion_id) and rel_graph.get_affinity(agent_id, companion_id) >= 20.0:
				if social < 48.0 or randf() < clampf(profile.social_affinity * (100.0 - social) / 160.0, 0.0, 1.0):
					return make_task("rest", "Sofa_01", 10.0, "我可以也坐一会儿吗？", "autonomous")

	var weights: Dictionary = {
		"study": 0.0 if night else profile.study_affinity * energy * (100.0 - stress) / 80.0,
		"eat_snack": profile.snack_affinity * (100.0 - hunger) * 1.35,
		"sleep": profile.nap_affinity * maxf(0.0, 58.0 - energy) * 1.8,
		"rest": profile.nap_affinity * ((100.0 - energy) * 0.55 + stress * 0.65),
		"play_phone": 18.0 + (100.0 - mood) * 0.35,
		"window_gaze": 20.0 + stress * 0.55,
		"wander": 24.0,
	}
	if _whitelist_supports_action("play_arcade", whitelist):
		weights["play_arcade"] = 0.0 if night else profile.game_affinity * (38.0 + (100.0 - mood) * 0.55 + stress * 0.45) * clampf(energy / 55.0, 0.25, 1.25)
	if _whitelist_supports_action("brew_coffee", whitelist):
		weights["brew_coffee"] = profile.tea_coffee_affinity * (22.0 + (100.0 - energy) * 0.85 + stress * 0.45)
	if _whitelist_supports_action("tea_party", whitelist):
		weights["tea_party"] = profile.tea_coffee_affinity * (36.0 + (100.0 - hunger) * 0.75 + (100.0 - social) * 0.45 + stress * 0.35)
	if _whitelist_supports_action("read_book", whitelist):
		weights["read_book"] = lerpf(1.0, profile.study_affinity, 0.6) * (28.0 + energy * 0.35 + (100.0 - stress) * 0.25)

	var cid: String = profile.character_id.strip_edges().to_lower()
	var is_shop_space: bool = current_space_id.begins_with("shop_")
	if _whitelist_supports_action("play_piano", whitelist):
		var piano_aff: float = 1.90 if cid.begins_with("hina") else (1.40 if cid.begins_with("mari") else (1.25 if (cid.begins_with("noa") or cid.begins_with("kisaki")) else 0.95))
		weights["play_piano"] = 0.0 if night else piano_aff * (36.0 + stress * 0.95 + (100.0 - mood) * 0.45) * clampf(energy / 45.0, 0.30, 1.15)
	if _whitelist_supports_action("play_guitar", whitelist):
		var guitar_aff: float = 2.05 if cid.begins_with("kazusa") else (1.35 if cid.begins_with("mari") else (1.25 if cid.begins_with("momoi") else 0.92))
		weights["play_guitar"] = 0.0 if night else guitar_aff * (38.0 + (100.0 - mood) * 0.90 + stress * 0.55) * clampf(energy / 50.0, 0.25, 1.15)
	if _whitelist_supports_action("paint_art", whitelist):
		var art_aff: float = 1.95 if cid.begins_with("midori") else (1.35 if (cid.begins_with("momoi") or cid.begins_with("arisu")) else (1.25 if cid.begins_with("noa") else 0.90))
		weights["paint_art"] = 0.0 if night else art_aff * (38.0 + energy * 0.42 + (100.0 - mood) * 0.45 + stress * 0.30)
	if _whitelist_supports_action("tune_bike", whitelist):
		var bike_aff: float = 2.00 if cid.begins_with("shiroko") else (1.30 if cid.begins_with("hoshino") else 0.85)
		weights["tune_bike"] = 0.0 if (night or energy < 22.0) else bike_aff * (36.0 + energy * 0.55 + stress * 0.35) * clampf(energy / 45.0, 0.20, 1.15)
	if _whitelist_supports_action("groom_vanity", whitelist):
		var vanity_aff: float = 2.15 if (cid.begins_with("mika") or cid.begins_with("aru")) else (1.45 if cid.begins_with("mari") else (1.35 if (cid.begins_with("ako") or cid.begins_with("kisaki")) else 0.95))
		weights["groom_vanity"] = vanity_aff * (36.0 + (100.0 - mood) * 0.65 + social * 0.25 + stress * 0.35)
	if _whitelist_supports_action("browse_shelf", whitelist):
		var shop_boost: float = 1.30 if (is_shop_space or _whitelist_supports_action("shop_checkout", whitelist)) else 1.10
		var browse_aff: float = lerpf(1.0, maxf(profile.snack_affinity, profile.social_affinity), 0.45)
		weights["browse_shelf"] = browse_aff * shop_boost * (68.0 + (100.0 - hunger) * 0.65 + (100.0 - mood) * 0.45)
	if _whitelist_supports_action("shop_checkout", whitelist):
		var checkout_boost: float = 1.25 if (is_shop_space or _whitelist_supports_action("browse_shelf", whitelist)) else 1.0
		var checkout_aff: float = lerpf(1.0, profile.social_affinity, 0.50)
		weights["shop_checkout"] = checkout_aff * checkout_boost * (50.0 + (100.0 - hunger) * 0.35 + (100.0 - social) * 0.35)
	if _whitelist_supports_action("stretch_exercise", whitelist):
		var fitness_aff: float = 2.05 if cid.begins_with("yuuka") else (1.55 if cid.begins_with("shiroko") else (1.25 if cid.begins_with("ako") else 0.90))
		weights["stretch_exercise"] = 0.0 if (night or energy < 22.0) else fitness_aff * (42.0 + energy * 0.45 + stress * 0.70) * clampf(energy / 50.0, 0.25, 1.15)

	var best: String = ""
	var best_target: String = ""
	var best_weight: float = 0.0
	for action: String in weights:
		var weight: float = float(weights[action])
		if weight <= best_weight:
			continue
		var candidate_target: String = _find_free_target_for_action(action, available_targets, whitelist)
		if not candidate_target.is_empty():
			best = action
			best_target = candidate_target
			best_weight = weight
	if best.is_empty():
		return {}
	return make_task(best, best_target, 10.0, "", "autonomous")


func record_event(clock_str: String, text: String) -> void:
	if text.strip_edges().is_empty():
		return
	today_events.append("%s %s" % [clock_str, text] if not clock_str.is_empty() else text)
	if today_events.size() > 16:
		today_events.pop_front()


func add_long_term_memory(text: String) -> void:
	var clean: String = text.strip_edges()
	if clean.is_empty() or long_term_memories.has(clean):
		return
	long_term_memories.append(clean)
	if long_term_memories.size() > 12:
		long_term_memories.pop_front()


func add_diary_entry(day_num: int, summary: String, mood_note: String) -> void:
	var entry: Dictionary = {"day": day_num, "summary": summary, "mood_note": mood_note}
	for index: int in diary_entries.size():
		if int(diary_entries[index]["day"]) == day_num:
			diary_entries[index] = entry
			return
	diary_entries.append(entry)
	diary_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["day"]) < int(b["day"]))
	if diary_entries.size() > 14:
		diary_entries.pop_front()


func to_dict() -> Dictionary:
	var data: Dictionary = {}
	for field: String in SCALAR_FIELDS:
		data[field] = get(field)
	data.merge({
		"task_queue": task_queue.duplicate(true), "active_task": active_task.duplicate(true),
		"day_plan": day_plan.duplicate(true), "pending_tomorrow_plan": pending_tomorrow_plan.duplicate(true),
		"today_events": today_events.duplicate(), "last_day_events_backup": last_day_events_backup.duplicate(),
		"long_term_memories": long_term_memories.duplicate(), "diary_entries": diary_entries.duplicate(true),
		"pending_negotiation": pending_negotiation.duplicate(true),
	})
	return data


func from_dict(data: Dictionary) -> void:
	task_queue = _dictionary_array(data.get("task_queue"), true)
	active_task = _copy_dictionary(data.get("active_task"))
	_restore_task_types(active_task)
	day_plan = _dictionary_array(data.get("day_plan"))
	pending_tomorrow_plan = _dictionary_array(data.get("pending_tomorrow_plan"))
	today_events = _string_array(data.get("today_events"), 16)
	last_day_events_backup = _string_array(data.get("last_day_events_backup"), 16)
	long_term_memories = _string_array(data.get("long_term_memories"), 12)
	diary_entries.clear()
	for entry: Dictionary in _dictionary_array(data.get("diary_entries")):
		add_diary_entry(int(entry.get("day", 1)), str(entry.get("summary", "")), str(entry.get("mood_note", "")))
	pending_negotiation = _copy_dictionary(data.get("pending_negotiation"))
	if pending_negotiation.has("options"):
		pending_negotiation["options"] = _dictionary_array(pending_negotiation["options"])
	for field: String in SCALAR_FIELDS:
		if data.has(field):
			var value: Variant = data[field]
			var previous: Variant = get(field)
			if typeof(value) == typeof(previous):
				set(field, value)
			elif (value is int or value is float) and previous is int:
				set(field, int(value))
			elif (value is int or value is float) and previous is float:
				set(field, float(value))


static func _is_free(available: Dictionary, target: String, whitelist: Dictionary = DEFAULT_SPACE_WHITELIST) -> bool:
	if available.is_empty():
		return whitelist.has(target)
	var entry: Variant = available.get(target)
	return entry is Dictionary and int(entry.get("free_slots", 0)) > 0


static func _whitelist_supports_action(action: String, whitelist: Dictionary) -> bool:
	for target: String in whitelist:
		if is_allowed_action(action, target, whitelist):
			return true
	return false


static func _find_free_target_for_action(action: String, available_targets: Dictionary, whitelist: Dictionary) -> String:
	var preferred: String = str(EXTENDED_ACTION_TARGETS.get(action, ""))
	if not preferred.is_empty() and is_allowed_action(action, preferred, whitelist) and _is_free(available_targets, preferred, whitelist):
		return preferred
	for target: String in whitelist:
		if is_allowed_action(action, target, whitelist) and _is_free(available_targets, target, whitelist):
			return target
	return ""


static func _copy_dictionary(value: Variant) -> Dictionary:
	return value.duplicate(true) if value is Dictionary else {}


static func _dictionary_array(value: Variant, tasks: bool = false) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if value is Array:
		for item: Variant in value:
			if item is Dictionary:
				var copied: Dictionary = item.duplicate(true)
				if tasks:
					_restore_task_types(copied)
				result.append(copied)
	return result


static func _restore_task_types(task: Dictionary) -> void:
	for key: String in ["plan_index", "plan_revision", "task_token"]:
		if task.has(key):
			task[key] = int(task[key])


static func _string_array(value: Variant, limit: int) -> Array[String]:
	var result: Array[String] = []
	if value is Array or value is PackedStringArray:
		for index: int in range(maxi(0, value.size() - limit), value.size()):
			if value[index] is String:
				result.append(value[index])
	return result
